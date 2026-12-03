import { LightningElement, wire } from "lwc";
import { subscribe, unsubscribe, onError } from "lightning/empApi";
import getServiceCenters from "@salesforce/apex/DispatchConsoleController.getServiceCenters";
import TITLE from "@salesforce/label/c.DC_Title";
import SERVICE_CENTER from "@salesforce/label/c.DC_Service_Center";
import CHOOSE_CENTER from "@salesforce/label/c.DC_Choose_Center";
import ERROR from "@salesforce/label/c.DC_Error";
import LIVE_OFF from "@salesforce/label/c.DC_Live_Off";

export const CHANNEL = "/event/Work_Order_Update__e";

export default class DispatchConsole extends LightningElement {
  labels = { TITLE, SERVICE_CENTER, CHOOSE_CENTER, ERROR, LIVE_OFF };
  serviceCenterId;
  centerOptions = [];
  error;
  liveOff = false;
  subscription;

  @wire(getServiceCenters)
  wiredCenters({ data, error }) {
    if (data) {
      this.centerOptions = data.map((c) => ({
        label: c.Region__c ? `${c.Name} (${c.Region__c})` : c.Name,
        value: c.Id
      }));
      this.error = undefined;
    } else if (error) {
      this.error = error.body?.message ?? this.labels.ERROR;
    }
  }

  get isLoading() {
    return !this.error && this.centerOptions.length === 0;
  }

  connectedCallback() {
    onError(() => {
      this.liveOff = true;
    });
    // Any work order change (this or another dispatcher, or a claim moving center) refreshes the panels.
    subscribe(CHANNEL, -1, () => this.refreshAll())
      .then((sub) => {
        this.subscription = sub;
      })
      .catch(() => {
        this.liveOff = true;
      });
  }

  disconnectedCallback() {
    if (this.subscription) {
      unsubscribe(this.subscription);
    }
  }

  handleCenterChange(event) {
    this.serviceCenterId = event.detail.value;
  }

  refreshAll() {
    this.template
      .querySelectorAll(
        "c-dispatch-work-order-list, c-dispatch-technician-panel"
      )
      .forEach((panel) => panel.refresh());
  }
}
