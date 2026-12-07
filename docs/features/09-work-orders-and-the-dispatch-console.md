# 9. Work orders and the dispatch console

**What it does.** Each assigned claim gets a work order. Service managers use one screen to see the queue, pick a
skilled technician with free capacity, and check part stock. The screen updates live when someone else makes a
change.

**How it's built.**

- `WorkOrderService` runs from the claim trigger after save. A claim that becomes Assigned gets one Unassigned work
  order.
  - It runs in system mode, because the person editing the claim may not own work orders.
  - If the claim moves to another center, its open work orders lose the technician.
- **Dispatch console**: a container LWC (`dispatchConsole`) with three panels: `dispatchWorkOrderList`,
  `dispatchTechnicianPanel`, `dispatchPartsPanel`.
  - The panels communicate through **Lightning Message Service** (`DispatchSelection` channel), so none of them
    knows about the others.
  - Live updates: `WorkOrderTrigger` publishes `Work_Order_Update__e` with **Publish After Commit**. The console
    subscribes with `lightning/empApi`. If streaming fails, a banner says live updates are off.
- `DispatchConsoleController.assignTechnician` enforces the rules on the server:
  - `SELECT … FOR UPDATE` on the work order, so two dispatchers can't both win.
  - The work order must still be Unassigned. The technician must be active, from the claim's center, skilled for
    the product family, and below `Max_Daily_Jobs__c`.
  - Readable errors come back as `AuraHandledException`.
- User mode everywhere (`WITH USER_MODE`, `update as user`), except the technician load count, which must include
  work orders the manager can't see.
- `Work_Order_Part__c` copies the part's price when a line is added. The work order's parts cost is a roll-up of
  those lines.

**Other options.**

- Salesforce Field Service: Dispatcher Console, scheduling optimisation.
- Standard list views and record pages.
- A single large LWC.
- Polling instead of streaming.
- A cross-object formula for the line cost.

**Why this one.**

- Field Service is the real-world answer at scale, but it needs extra licences, and it hides the logic this project
  wants to show.
- List views can't enforce "skilled, same center, under daily capacity" or prevent double assignment.
- Separate panels with LMS can be tested and reused on their own. One big component would be harder to change.
- Platform events with Publish After Commit mean no event for a rolled-back save. Polling would waste API calls and
  still lag.
- **Server-side checks with a row lock**: the UI can be bypassed, and two people can click at the same moment.
- **Copied price**: roll-ups can't sum cross-object formulas, and a copy freezes the price at the time of repair,
  which is what accounting needs.

---

[← SLA escalation](08-sla-escalation.md) · [All features](README.md) · [ERP integration: stock and part orders (outbound) →](10-erp-integration-stock-and-part-orders-outbound.md)
