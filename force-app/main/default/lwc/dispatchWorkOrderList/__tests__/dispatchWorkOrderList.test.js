import { createElement } from "lwc";
import DispatchWorkOrderList from "c/dispatchWorkOrderList";
import { publish } from "lightning/messageService";
import getUnassignedWorkOrders from "@salesforce/apex/DispatchConsoleController.getUnassignedWorkOrders";

jest.mock(
  "@salesforce/apex/DispatchConsoleController.getUnassignedWorkOrders",
  () => {
    const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
    return { default: createApexTestWireAdapter(jest.fn()) };
  },
  { virtual: true }
);

const ORDERS = [
  {
    Id: "wo1",
    Name: "WO-000001",
    Claim__r: {
      Name: "CLM-000001",
      Priority__c: "High",
      SLA_Due__c: "2026-12-04T10:00:00.000Z",
      Escalated__c: false,
      Postal_Code__c: "600001",
      Asset__r: { Product2: { Name: "VoltCool 1.5T", Family: "AC" } }
    }
  }
];

const flush = () => Promise.resolve();

describe("c-dispatch-work-order-list", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  function render() {
    const el = createElement("c-dispatch-work-order-list", {
      is: DispatchWorkOrderList
    });
    el.serviceCenterId = "a01";
    document.body.appendChild(el);
    return el;
  }

  it("flattens work orders into table rows", async () => {
    const el = render();
    getUnassignedWorkOrders.emit(ORDERS);
    await flush();

    const table = el.shadowRoot.querySelector("lightning-datatable");
    expect(table.data[0]).toMatchObject({
      id: "wo1",
      claimName: "CLM-000001",
      product: "VoltCool 1.5T",
      family: "AC",
      priority: "High"
    });
    expect(getUnassignedWorkOrders.getLastConfig()).toEqual({
      serviceCenterId: "a01"
    });
  });

  it("publishes the selected work order and its product family", async () => {
    const el = render();
    getUnassignedWorkOrders.emit(ORDERS);
    await flush();

    const table = el.shadowRoot.querySelector("lightning-datatable");
    table.dispatchEvent(
      new CustomEvent("rowselection", {
        detail: { selectedRows: [table.data[0]] }
      })
    );
    expect(publish).toHaveBeenCalledWith(undefined, expect.anything(), {
      workOrderId: "wo1",
      productFamily: "AC"
    });
  });

  it("clears the selection when the selected order leaves the queue", async () => {
    const el = render();
    getUnassignedWorkOrders.emit(ORDERS);
    await flush();
    const table = el.shadowRoot.querySelector("lightning-datatable");
    table.dispatchEvent(
      new CustomEvent("rowselection", {
        detail: { selectedRows: [table.data[0]] }
      })
    );

    getUnassignedWorkOrders.emit([]);
    await flush();
    expect(publish).toHaveBeenLastCalledWith(undefined, expect.anything(), {
      workOrderId: null,
      productFamily: null
    });
    expect(el.shadowRoot.querySelector("p").textContent).toBe(
      "c.DC_Queue_Empty"
    );
  });

  it("shows the Apex error message", async () => {
    const el = render();
    getUnassignedWorkOrders.error({ message: "Boom" });
    await flush();
    expect(el.shadowRoot.querySelector('[role="alert"]').textContent).toBe(
      "Boom"
    );
  });
});
