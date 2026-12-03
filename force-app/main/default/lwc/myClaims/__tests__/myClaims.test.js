import { createElement } from "lwc";
import MyClaims from "c/myClaims";
import getMyClaims from "@salesforce/apex/CustomerPortalController.getMyClaims";

jest.mock(
  "@salesforce/apex/CustomerPortalController.getMyClaims",
  () => {
    const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
    return { default: createApexTestWireAdapter(jest.fn()) };
  },
  { virtual: true }
);

const flush = () => Promise.resolve();

describe("c-my-claims", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
  });

  function render() {
    const el = createElement("c-my-claims", { is: MyClaims });
    document.body.appendChild(el);
    return el;
  }

  it("shows claims with appliance and status", async () => {
    const el = render();
    getMyClaims.emit([
      {
        Id: "a0C1",
        Name: "CLM-1",
        Status__c: "Assigned",
        Fault_Category__c: "Leakage",
        CreatedDate: "2026-12-03T10:00:00Z",
        Product_Name__c: "Inverter AC",
        Asset_Serial__c: "SN-1"
      }
    ]);
    await flush();
    expect(
      el.shadowRoot.querySelector("lightning-datatable").data[0]
    ).toMatchObject({
      name: "CLM-1",
      product: "Inverter AC",
      serial: "SN-1",
      status: "Assigned"
    });
  });

  it("says so when there are no claims", async () => {
    const el = render();
    getMyClaims.emit([]);
    await flush();
    expect(el.shadowRoot.querySelector("p").textContent).toBe("c.CP_No_Claims");
  });

  it("shows the error message", async () => {
    const el = render();
    getMyClaims.error({ message: "No access" });
    await flush();
    expect(el.shadowRoot.querySelector('[role="alert"]').textContent).toBe(
      "No access"
    );
  });
});
