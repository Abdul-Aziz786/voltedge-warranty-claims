import { createElement } from "lwc";
import RaiseClaim from "c/raiseClaim";
import { getRecord } from "lightning/uiRecordApi";

const flush = () => Promise.resolve().then().then();

describe("c-raise-claim", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  function render() {
    const el = createElement("c-raise-claim", { is: RaiseClaim });
    document.body.appendChild(el);
    return el;
  }

  it("always submits the logged-in customer, whatever the form holds", async () => {
    const el = render();
    getRecord.emit({ fields: { AccountId: { value: "001CUST" } } });
    await flush();

    const form = el.shadowRoot.querySelector("lightning-record-edit-form");
    form.submit = jest.fn();
    form.dispatchEvent(
      new CustomEvent("submit", {
        detail: { fields: { Asset__c: "02iX", Customer__c: "001OTHER" } }
      })
    );

    expect(form.submit).toHaveBeenCalledWith({
      Asset__c: "02iX",
      Customer__c: "001CUST"
    });
  });

  it("after saving, offers file upload on the new claim and announces it", async () => {
    const el = render();
    const announced = jest.fn();
    document.body.addEventListener("claimsubmitted", announced);

    el.shadowRoot
      .querySelector("lightning-record-edit-form")
      .dispatchEvent(
        new CustomEvent("success", {
          detail: { id: "a0CX", fields: { Name: { value: "CLM-000042" } } }
        })
      );
    await flush();

    const upload = el.shadowRoot.querySelector("lightning-file-upload");
    expect(upload.recordId).toBe("a0CX");
    expect(
      el.shadowRoot.querySelector('[role="status"]').textContent
    ).toContain("CLM-000042");
    expect(announced).toHaveBeenCalled();
    document.body.removeEventListener("claimsubmitted", announced);
  });

  it("goes back to an empty form for another claim", async () => {
    const el = render();
    el.shadowRoot
      .querySelector("lightning-record-edit-form")
      .dispatchEvent(
        new CustomEvent("success", { detail: { id: "a0CX", fields: {} } })
      );
    await flush();
    el.shadowRoot.querySelector("lightning-button").click();
    await flush();

    expect(el.shadowRoot.querySelector("lightning-file-upload")).toBeNull();
    expect(
      el.shadowRoot.querySelector("lightning-record-edit-form")
    ).not.toBeNull();
  });
});
