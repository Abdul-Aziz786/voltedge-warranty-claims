import { createElement } from "lwc";
import DispatchTechnicianPanel from "c/dispatchTechnicianPanel";
import { subscribe } from "lightning/messageService";
import getTechnicians from "@salesforce/apex/DispatchConsoleController.getTechnicians";
import assignTechnician from "@salesforce/apex/DispatchConsoleController.assignTechnician";

jest.mock(
  "@salesforce/apex/DispatchConsoleController.getTechnicians",
  () => {
    const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
    return { default: createApexTestWireAdapter(jest.fn()) };
  },
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/DispatchConsoleController.assignTechnician",
  () => ({ default: jest.fn() }),
  { virtual: true }
);

const TOAST = "lightning__showtoast";

const TECHS = [
  { id: "t1", name: "Arun", skills: "AC;Washer", openJobs: 1, maxJobs: 4 },
  { id: "t2", name: "Bala", skills: "Washer", openJobs: 0, maxJobs: 4 },
  { id: "t3", name: "Chitra", skills: "AC", openJobs: 4, maxJobs: 4 }
];

// A few microtask ticks: enough for the awaited Apex mock and the re-render.
const flush = () => Promise.resolve().then().then().then().then();

describe("c-dispatch-technician-panel", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  async function renderWithSelection(family) {
    const el = createElement("c-dispatch-technician-panel", {
      is: DispatchTechnicianPanel
    });
    el.serviceCenterId = "a01";
    document.body.appendChild(el);
    getTechnicians.emit(TECHS);
    if (family) {
      const onMessage = subscribe.mock.calls[0][2];
      onMessage({ workOrderId: "wo1", productFamily: family });
    }
    await flush();
    return el;
  }

  const buttons = (el) => [
    ...el.shadowRoot.querySelectorAll("lightning-button")
  ];
  const badges = (el) =>
    [...el.shadowRoot.querySelectorAll("lightning-badge")].map((b) => b.label);

  it("disables every Assign button until a work order is selected", async () => {
    const el = await renderWithSelection(null);
    expect(buttons(el).every((b) => b.disabled)).toBe(true);
  });

  it("enables only skilled technicians with capacity and says why the others are blocked", async () => {
    const el = await renderWithSelection("AC");
    expect(buttons(el).map((b) => b.disabled)).toEqual([false, true, true]);
    expect(badges(el)).toEqual(["No AC skill", "Fully booked"]);
  });

  it("assigns, toasts success and tells the console to refresh", async () => {
    assignTechnician.mockResolvedValue();
    const el = await renderWithSelection("AC");
    const toast = jest.fn();
    const assigned = jest.fn();
    el.addEventListener(TOAST, toast);
    el.addEventListener("assigned", assigned);

    buttons(el)[0].click();
    await flush();

    expect(assignTechnician).toHaveBeenCalledWith({
      workOrderId: "wo1",
      technicianId: "t1",
      scheduledStart: null
    });
    expect(toast.mock.calls[0][0].detail.variant).toBe("success");
    expect(assigned).toHaveBeenCalled();
  });

  it("shows the server message when assignment is rejected", async () => {
    assignTechnician.mockRejectedValue({
      body: { message: "Someone already dispatched this work order." }
    });
    const el = await renderWithSelection("AC");
    const toast = jest.fn();
    el.addEventListener(TOAST, toast);

    buttons(el)[0].click();
    await flush();

    expect(toast.mock.calls[0][0].detail).toMatchObject({
      variant: "error",
      message: "Someone already dispatched this work order."
    });
  });
});
