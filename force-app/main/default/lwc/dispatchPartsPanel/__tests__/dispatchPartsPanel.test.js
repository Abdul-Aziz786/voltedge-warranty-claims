import { createElement } from "lwc";
import DispatchPartsPanel from "c/dispatchPartsPanel";
import { subscribe } from "lightning/messageService";
import getCompatibleParts from "@salesforce/apex/DispatchConsoleController.getCompatibleParts";
import getPartStock from "@salesforce/apex/DispatchConsoleController.getPartStock";

jest.mock(
  "@salesforce/apex/DispatchConsoleController.getCompatibleParts",
  () => {
    const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
    return { default: createApexTestWireAdapter(jest.fn()) };
  },
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/DispatchConsoleController.getPartStock",
  () => ({ default: jest.fn() }),
  { virtual: true }
);

const PARTS = [
  {
    Id: "p1",
    Name: "Compressor",
    ERP_Part_Code__c: "AC-COMP-01",
    Unit_Cost__c: 4200
  }
];

// A few microtask ticks: enough for the awaited Apex mock and the re-render.
const flush = () => Promise.resolve().then().then().then().then();

describe("c-dispatch-parts-panel", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  async function renderForFamily(family) {
    const el = createElement("c-dispatch-parts-panel", {
      is: DispatchPartsPanel
    });
    document.body.appendChild(el);
    subscribe.mock.calls[0][2]({ workOrderId: "wo1", productFamily: family });
    await flush();
    getCompatibleParts.emit(PARTS);
    await flush();
    return el;
  }

  it("asks for a selection before showing parts", async () => {
    const el = createElement("c-dispatch-parts-panel", {
      is: DispatchPartsPanel
    });
    document.body.appendChild(el);
    await flush();
    expect(el.shadowRoot.querySelector("p").textContent).toBe(
      "c.DC_Parts_Empty"
    );
  });

  it("loads parts for the selected product family", async () => {
    const el = await renderForFamily("AC");
    expect(getCompatibleParts.getLastConfig()).toEqual({ family: "AC" });
    expect(
      el.shadowRoot.querySelector(".slds-text-title_bold").textContent
    ).toBe("Compressor");
  });

  it("shows live stock per warehouse on demand", async () => {
    getPartStock.mockResolvedValue([
      { warehouse: "CHN", available: 3 },
      { warehouse: "DEL", available: 0 }
    ]);
    const el = await renderForFamily("AC");
    el.shadowRoot.querySelector("lightning-button-icon").click();
    await flush();

    expect(getPartStock).toHaveBeenCalledWith({ partCode: "AC-COMP-01" });
    expect(el.shadowRoot.querySelector(".stock").textContent).toBe(
      "CHN: 3 · DEL: 0"
    );
  });

  it("shows the ERP error when the stock check fails", async () => {
    getPartStock.mockRejectedValue({
      body: { message: "ERP stock check failed: 503" }
    });
    const el = await renderForFamily("AC");
    el.shadowRoot.querySelector("lightning-button-icon").click();
    await flush();

    expect(el.shadowRoot.querySelector('[role="alert"]').textContent).toBe(
      "ERP stock check failed: 503"
    );
  });
});
