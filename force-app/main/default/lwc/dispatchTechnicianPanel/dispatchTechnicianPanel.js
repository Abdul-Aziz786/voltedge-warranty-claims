import { LightningElement, api, wire } from "lwc";
import { refreshApex } from "@salesforce/apex";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import {
  subscribe,
  unsubscribe,
  MessageContext
} from "lightning/messageService";
import DISPATCH_SELECTION from "@salesforce/messageChannel/DispatchSelection__c";
import getTechnicians from "@salesforce/apex/DispatchConsoleController.getTechnicians";
import assignTechnician from "@salesforce/apex/DispatchConsoleController.assignTechnician";
import TECHNICIANS from "@salesforce/label/c.DC_Technicians";
import SELECT_WORK_ORDER from "@salesforce/label/c.DC_Select_Work_Order";
import SCHEDULED_START from "@salesforce/label/c.DC_Scheduled_Start";
import ASSIGN from "@salesforce/label/c.DC_Assign";
import ASSIGNED from "@salesforce/label/c.DC_Assigned";
import ERROR from "@salesforce/label/c.DC_Error";

export default class DispatchTechnicianPanel extends LightningElement {
  @api serviceCenterId;
  labels = {
    TECHNICIANS,
    SELECT_WORK_ORDER,
    SCHEDULED_START,
    ASSIGN,
    ASSIGNED,
    ERROR
  };
  technicians = [];
  workOrderId;
  productFamily;
  scheduledStart;
  error;
  isLoading = true;
  isSaving = false;
  wiredResult;
  subscription;

  @wire(MessageContext) messageContext;

  @wire(getTechnicians, { serviceCenterId: "$serviceCenterId" })
  wiredTechnicians(result) {
    this.wiredResult = result;
    if (result.data) {
      this.technicians = result.data;
      this.error = undefined;
      this.isLoading = false;
    } else if (result.error) {
      this.error = result.error.body?.message ?? this.labels.ERROR;
      this.isLoading = false;
    }
  }

  connectedCallback() {
    this.subscription = subscribe(
      this.messageContext,
      DISPATCH_SELECTION,
      (message) => {
        this.workOrderId = message.workOrderId;
        this.productFamily = message.productFamily;
      }
    );
  }

  disconnectedCallback() {
    unsubscribe(this.subscription);
    this.subscription = null;
  }

  /** View model: the reason a technician can't take the selected job is shown, not hidden. */
  get rows() {
    return this.technicians.map((t) => {
      const skills = t.skills ? t.skills.split(";") : [];
      const full = t.openJobs >= t.maxJobs;
      const skilled =
        !this.productFamily || skills.includes(this.productFamily);
      let blocker;
      if (full) {
        blocker = "Fully booked";
      } else if (!skilled) {
        blocker = `No ${this.productFamily} skill`;
      }
      return {
        ...t,
        skillsText: skills.join(", "),
        load: `${t.openJobs} / ${t.maxJobs}`,
        percent: t.maxJobs
          ? Math.min(100, Math.round((t.openJobs / t.maxJobs) * 100))
          : 100,
        blocker,
        disabled: !this.workOrderId || !!blocker || this.isSaving,
        assignLabel: `${this.labels.ASSIGN} ${t.name}`
      };
    });
  }

  get hasSelection() {
    return !!this.workOrderId;
  }

  @api
  refresh() {
    return this.wiredResult ? refreshApex(this.wiredResult) : Promise.resolve();
  }

  handleStartChange(event) {
    this.scheduledStart = event.detail.value;
  }

  async handleAssign(event) {
    const technicianId = event.currentTarget.dataset.id;
    this.isSaving = true;
    try {
      await assignTechnician({
        workOrderId: this.workOrderId,
        technicianId,
        scheduledStart: this.scheduledStart || null
      });
      this.dispatchEvent(
        new ShowToastEvent({ title: this.labels.ASSIGNED, variant: "success" })
      );
      this.dispatchEvent(new CustomEvent("assigned"));
    } catch (error) {
      this.dispatchEvent(
        new ShowToastEvent({
          title: this.labels.ERROR,
          message: error.body?.message,
          variant: "error"
        })
      );
      // Stale data is the usual cause (someone else dispatched first): reload.
      this.dispatchEvent(new CustomEvent("assigned"));
    } finally {
      this.isSaving = false;
    }
  }
}
