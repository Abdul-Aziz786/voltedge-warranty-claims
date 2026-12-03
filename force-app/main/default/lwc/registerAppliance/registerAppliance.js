import { LightningElement, wire } from "lwc";
import { getRecord, getFieldValue } from "lightning/uiRecordApi";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import USER_ID from "@salesforce/user/Id";
import USER_ACCOUNT from "@salesforce/schema/User.AccountId";
import TITLE from "@salesforce/label/c.CP_Register_Title";
import REGISTERED from "@salesforce/label/c.CP_Registered";
import ERROR from "@salesforce/label/c.CP_Error";

export default class RegisterAppliance extends LightningElement {
  labels = { TITLE, REGISTERED, ERROR };
  isSaving = false;

  @wire(getRecord, { recordId: USER_ID, fields: [USER_ACCOUNT] }) user;

  get accountId() {
    return getFieldValue(this.user.data, USER_ACCOUNT);
  }

  handleSubmit(event) {
    event.preventDefault();
    const fields = { ...event.detail.fields, AccountId: this.accountId };
    // Asset Name is required; customers think in serial numbers, so derive it.
    fields.Name = `Appliance ${fields.SerialNumber ?? ""}`.trim();
    this.isSaving = true;
    this.template.querySelector("lightning-record-edit-form").submit(fields);
  }

  handleSuccess() {
    this.isSaving = false;
    this.dispatchEvent(
      new ShowToastEvent({ title: this.labels.REGISTERED, variant: "success" })
    );
    this.template
      .querySelectorAll("lightning-input-field")
      .forEach((f) => f.reset());
  }

  handleError() {
    // lightning-messages inside the form shows the server message.
    this.isSaving = false;
  }
}
