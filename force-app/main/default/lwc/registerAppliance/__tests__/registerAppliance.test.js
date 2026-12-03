import { createElement } from "lwc";
import RegisterAppliance from "c/registerAppliance";
import { getRecord } from "lightning/uiRecordApi";

const flush = () => Promise.resolve().then().then();

describe("c-register-appliance", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  it("submits with the customer account and a derived name", async () => {
    const el = createElement("c-register-appliance", { is: RegisterAppliance });
    document.body.appendChild(el);
    getRecord.emit({ fields: { AccountId: { value: "001CUST" } } });
    await flush();

    const form = el.shadowRoot.querySelector("lightning-record-edit-form");
    form.submit = jest.fn();
    form.dispatchEvent(
      new CustomEvent("submit", {
        detail: { fields: { SerialNumber: "SN-9", Product2Id: "01tX" } },
        cancelable: true
      })
    );

    expect(form.submit).toHaveBeenCalledWith({
      SerialNumber: "SN-9",
      Product2Id: "01tX",
      AccountId: "001CUST",
      Name: "Appliance SN-9"
    });
  });

  it("toasts and clears the form on success", async () => {
    const el = createElement("c-register-appliance", { is: RegisterAppliance });
    document.body.appendChild(el);
    const toast = jest.fn();
    el.addEventListener("lightning__showtoast", toast);
    const fields = [...el.shadowRoot.querySelectorAll("lightning-input-field")];
    fields.forEach((f) => {
      f.reset = jest.fn();
    });

    el.shadowRoot
      .querySelector("lightning-record-edit-form")
      .dispatchEvent(new CustomEvent("success", { detail: { id: "02iX" } }));
    await flush();

    expect(toast.mock.calls[0][0].detail.variant).toBe("success");
    expect(fields.every((f) => f.reset.mock.calls.length === 1)).toBe(true);
  });
});
