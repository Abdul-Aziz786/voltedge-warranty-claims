import { createElement } from "lwc";
import DispatchConsole from "c/dispatchConsole";
import { subscribe, unsubscribe } from "lightning/empApi";
import getServiceCenters from "@salesforce/apex/DispatchConsoleController.getServiceCenters";

jest.mock(
  "@salesforce/apex/DispatchConsoleController.getServiceCenters",
  () => {
    const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
    return { default: createApexTestWireAdapter(jest.fn()) };
  },
  { virtual: true }
);

const CENTERS = [
  { Id: "a01", Name: "Chennai Cool Repairs", Region__c: "South" },
  { Id: "a02", Name: "Delhi Appliance Care", Region__c: "North" }
];

const flush = () => Promise.resolve();

describe("c-dispatch-console", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  function render() {
    const el = createElement("c-dispatch-console", { is: DispatchConsole });
    document.body.appendChild(el);
    return el;
  }

  it("lists active centers and waits for a choice before showing panels", async () => {
    const el = render();
    getServiceCenters.emit(CENTERS);
    await flush();

    const picker = el.shadowRoot.querySelector("lightning-combobox");
    expect(picker.options).toEqual([
      { label: "Chennai Cool Repairs (South)", value: "a01" },
      { label: "Delhi Appliance Care (North)", value: "a02" }
    ]);
    expect(
      el.shadowRoot.querySelector("c-dispatch-work-order-list")
    ).toBeNull();

    picker.dispatchEvent(
      new CustomEvent("change", { detail: { value: "a01" } })
    );
    await flush();
    expect(
      el.shadowRoot.querySelector("c-dispatch-work-order-list").serviceCenterId
    ).toBe("a01");
    expect(
      el.shadowRoot.querySelector("c-dispatch-technician-panel").serviceCenterId
    ).toBe("a01");
  });

  it("subscribes to work order events and unsubscribes when removed", async () => {
    const el = render();
    await flush();
    expect(subscribe).toHaveBeenCalledWith(
      "/event/Work_Order_Update__e",
      -1,
      expect.any(Function)
    );

    document.body.removeChild(el);
    expect(unsubscribe).toHaveBeenCalled();
  });

  it("shows the Apex error message", async () => {
    const el = render();
    getServiceCenters.error({ message: "No access" });
    await flush();
    expect(el.shadowRoot.querySelector('[role="alert"]').textContent).toBe(
      "No access"
    );
  });
});
