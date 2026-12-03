import { LightningElement, wire } from "lwc";
import {
  subscribe,
  unsubscribe,
  MessageContext
} from "lightning/messageService";
import DISPATCH_SELECTION from "@salesforce/messageChannel/DispatchSelection__c";
import getCompatibleParts from "@salesforce/apex/DispatchConsoleController.getCompatibleParts";
import getPartStock from "@salesforce/apex/DispatchConsoleController.getPartStock";
import PARTS from "@salesforce/label/c.DC_Parts";
import PARTS_EMPTY from "@salesforce/label/c.DC_Parts_Empty";
import CHECK_STOCK from "@salesforce/label/c.DC_Check_Stock";
import ERROR from "@salesforce/label/c.DC_Error";

export default class DispatchPartsPanel extends LightningElement {
  labels = { PARTS, PARTS_EMPTY, CHECK_STOCK, ERROR };
  family;
  parts = [];
  stockByCode = {}; // part code -> { loading, text, error }
  error;
  subscription;

  @wire(MessageContext) messageContext;

  @wire(getCompatibleParts, { family: "$family" })
  wiredParts({ data, error }) {
    if (data) {
      this.parts = data;
      this.error = undefined;
    } else if (error) {
      this.error = error.body?.message ?? this.labels.ERROR;
    }
  }

  connectedCallback() {
    this.subscription = subscribe(
      this.messageContext,
      DISPATCH_SELECTION,
      (message) => {
        this.family = message.productFamily;
        this.stockByCode = {};
      }
    );
  }

  disconnectedCallback() {
    unsubscribe(this.subscription);
    this.subscription = null;
  }

  get hasFamily() {
    return !!this.family;
  }

  get rows() {
    return this.parts.map((p) => {
      const stock = this.stockByCode[p.ERP_Part_Code__c] ?? {};
      return {
        id: p.Id,
        name: p.Name,
        code: p.ERP_Part_Code__c,
        cost: p.Unit_Cost__c,
        checkLabel: `${this.labels.CHECK_STOCK}: ${p.Name}`,
        ...stock
      };
    });
  }

  async handleCheckStock(event) {
    const code = event.currentTarget.dataset.code;
    this.stockByCode = { ...this.stockByCode, [code]: { loading: true } };
    try {
      const levels = await getPartStock({ partCode: code });
      const text = levels.length
        ? levels.map((l) => `${l.warehouse}: ${l.available}`).join(" · ")
        : "Not stocked";
      this.stockByCode = { ...this.stockByCode, [code]: { text } };
    } catch (error) {
      this.stockByCode = {
        ...this.stockByCode,
        [code]: { stockError: error.body?.message ?? this.labels.ERROR }
      };
    }
  }
}
