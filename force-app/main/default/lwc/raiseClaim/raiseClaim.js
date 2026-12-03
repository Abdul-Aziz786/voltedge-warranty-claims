import { LightningElement, wire } from "lwc";
import { getRecord, getFieldValue } from "lightning/uiRecordApi";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import USER_ID from "@salesforce/user/Id";
import USER_ACCOUNT from "@salesforce/schema/User.AccountId";
import TITLE from "@salesforce/label/c.CP_Claim_Title";
import SUBMITTED from "@salesforce/label/c.CP_Claim_Submitted";
import UPLOAD_LABEL from "@salesforce/label/c.CP_Upload_Label";
import UPLOADED from "@salesforce/label/c.CP_Uploaded";
import NEW_CLAIM from "@salesforce/label/c.CP_New_Claim";

export default class RaiseClaim extends LightningElement {
  labels = { TITLE, SUBMITTED, UPLOAD_LABEL, UPLOADED, NEW_CLAIM };
  acceptedFormats = [".pdf", ".jpg", ".jpeg", ".png"];
  claimId;
  claimName;
  isSaving = false;

  @wire(getRecord, { recordId: USER_ID, fields: [USER_ACCOUNT] }) user;

  get accountId() {
    return getFieldValue(this.user.data, USER_ACCOUNT);
  }

  handleSubmit(event) {
    event.preventDefault();
    this.isSaving = true;
    // Customer is always the logged-in customer; never taken from the form.
    this.template
      .querySelector("lightning-record-edit-form")
      .submit({ ...event.detail.fields, Customer__c: this.accountId });
  }

  handleSuccess(event) {
    this.isSaving = false;
    this.claimId = event.detail.id;
    this.claimName = event.detail.fields?.Name?.value;
    this.dispatchEvent(
      new ShowToastEvent({
        title: this.labels.SUBMITTED,
        message: this.claimName,
        variant: "success"
      })
    );
    this.dispatchEvent(
      new CustomEvent("claimsubmitted", { bubbles: true, composed: true })
    );
  }

  handleError() {
    this.isSaving = false;
  }

  handleUploadFinished(event) {
    this.dispatchEvent(
      new ShowToastEvent({
        title: this.labels.UPLOADED,
        message: `${event.detail.files.length}`,
        variant: "success"
      })
    );
  }

  handleNewClaim() {
    this.claimId = undefined;
    this.claimName = undefined;
  }
}
