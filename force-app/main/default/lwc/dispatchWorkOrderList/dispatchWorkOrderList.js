import { LightningElement, api, wire } from "lwc";
import { refreshApex } from "@salesforce/apex";
import { publish, MessageContext } from "lightning/messageService";
import DISPATCH_SELECTION from "@salesforce/messageChannel/DispatchSelection__c";
import getUnassignedWorkOrders from "@salesforce/apex/DispatchConsoleController.getUnassignedWorkOrders";
import QUEUE from "@salesforce/label/c.DC_Queue";
import QUEUE_EMPTY from "@salesforce/label/c.DC_Queue_Empty";
import ERROR from "@salesforce/label/c.DC_Error";

const COLUMNS = [
  { label: "Work Order", fieldName: "name" },
  { label: "Claim", fieldName: "claimName" },
  { label: "Product", fieldName: "product" },
  { label: "Priority", fieldName: "priority" },
  {
    label: "SLA Due",
    fieldName: "slaDue",
    type: "date",
    typeAttributes: {
      day: "2-digit",
      month: "short",
      hour: "2-digit",
      minute: "2-digit"
    }
  },
  { label: "Escalated", fieldName: "escalated", type: "boolean" },
  { label: "Postal Code", fieldName: "postalCode" }
];

export default class DispatchWorkOrderList extends LightningElement {
  @api serviceCenterId;
  labels = { QUEUE, QUEUE_EMPTY, ERROR };
  columns = COLUMNS;
  rows = [];
  selectedRows = [];
  error;
  isLoading = true;
  wiredResult;

  @wire(MessageContext) messageContext;

  @wire(getUnassignedWorkOrders, { serviceCenterId: "$serviceCenterId" })
  wiredOrders(result) {
    this.wiredResult = result;
    const { data, error } = result;
    if (data) {
      this.rows = data.map((wo) => ({
        id: wo.Id,
        name: wo.Name,
        claimName: wo.Claim__r?.Name,
        product: wo.Claim__r?.Asset__r?.Product2?.Name,
        family: wo.Claim__r?.Asset__r?.Product2?.Family,
        priority: wo.Claim__r?.Priority__c,
        slaDue: wo.Claim__r?.SLA_Due__c,
        escalated: wo.Claim__r?.Escalated__c,
        postalCode: wo.Claim__r?.Postal_Code__c
      }));
      this.error = undefined;
      this.isLoading = false;
      // The selected order was dispatched (here or elsewhere): clear the selection for the other panels.
      if (
        this.selectedRows.length &&
        !this.rows.some((r) => r.id === this.selectedRows[0])
      ) {
        this.select(undefined);
      }
    } else if (error) {
      this.error = error.body?.message ?? this.labels.ERROR;
      this.isLoading = false;
    }
  }

  get isEmpty() {
    return !this.isLoading && !this.error && this.rows.length === 0;
  }

  get hasRows() {
    return this.rows.length > 0;
  }

  @api
  refresh() {
    return this.wiredResult ? refreshApex(this.wiredResult) : Promise.resolve();
  }

  handleRowSelection(event) {
    this.select(event.detail.selectedRows[0]);
  }

  select(row) {
    this.selectedRows = row ? [row.id] : [];
    publish(this.messageContext, DISPATCH_SELECTION, {
      workOrderId: row?.id ?? null,
      productFamily: row?.family ?? null
    });
  }
}
