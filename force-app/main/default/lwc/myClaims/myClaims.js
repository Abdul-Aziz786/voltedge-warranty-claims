import { LightningElement, api, wire } from "lwc";
import { refreshApex } from "@salesforce/apex";
import getMyClaims from "@salesforce/apex/CustomerPortalController.getMyClaims";
import TITLE from "@salesforce/label/c.CP_My_Claims";
import EMPTY from "@salesforce/label/c.CP_No_Claims";
import ERROR from "@salesforce/label/c.CP_Error";

const COLUMNS = [
  { label: "Claim", fieldName: "name" },
  { label: "Appliance", fieldName: "product" },
  { label: "Serial", fieldName: "serial" },
  { label: "Fault", fieldName: "fault" },
  { label: "Status", fieldName: "status" },
  { label: "Raised", fieldName: "raised", type: "date" }
];

export default class MyClaims extends LightningElement {
  /** Set in Experience Builder; the partner site uses "Claims assigned to your center". */
  @api title = TITLE;
  labels = { TITLE, EMPTY, ERROR };
  columns = COLUMNS;
  rows = [];
  error;
  isLoading = true;
  wiredResult;

  @wire(getMyClaims)
  wiredClaims(result) {
    this.wiredResult = result;
    if (result.data) {
      this.rows = result.data.map((c) => ({
        id: c.Id,
        name: c.Name,
        product: c.Product_Name__c,
        serial: c.Asset_Serial__c,
        fault: c.Fault_Category__c,
        status: c.Status__c,
        raised: c.CreatedDate
      }));
      this.error = undefined;
      this.isLoading = false;
    } else if (result.error) {
      this.error = result.error.body?.message ?? this.labels.ERROR;
      this.isLoading = false;
    }
  }

  connectedCallback() {
    // raiseClaim announces new claims with a bubbling, composed event.
    this.refreshHandler = () => refreshApex(this.wiredResult);
    window.addEventListener("claimsubmitted", this.refreshHandler);
  }

  disconnectedCallback() {
    window.removeEventListener("claimsubmitted", this.refreshHandler);
  }

  get isEmpty() {
    return !this.isLoading && !this.error && this.rows.length === 0;
  }

  get hasRows() {
    return this.rows.length > 0;
  }
}
