# User stories

Stories grouped by persona, each with its acceptance criteria and where it is built.
ERD: [README](../README.md#data-model) and [data-model.md](data-model.md). Interview stories: [stories.md](stories.md).

| Persona                | Who                                   | Access                                      |
| ---------------------- | ------------------------------------- | ------------------------------------------- |
| Customer               | Owns VoltEdge appliances              | Customer portal, `VoltEdge_Customer_Portal` |
| Support agent          | Handles claims that need review       | `VoltEdge_Support_Agent`                    |
| Service manager        | Runs dispatch for a region            | `VoltEdge_Service_Manager`                  |
| Service center partner | Staff of an independent repair center | Partner portal, `VoltEdge_Technician`       |
| Finance                | Pays service centers                  | `VoltEdge_Finance`                          |
| Quality team           | Watches product failure rates         | Quality Alerts, operations dashboard        |
| Demo visitor / auditor | Looks, never changes                  | Read Only profile + `VoltEdge_Read_Only`    |

## Customer

**C1. Register an appliance.** As a customer, I want to register my appliance by serial number, so that I can claim
warranty on it later.

- The asset is owned by me and only I (and VoltEdge staff) can see it.
- Its warranty end date is calculated from the purchase date and the product's warranty rule.
- Built: `registerAppliance` LWC, `AssetWarrantyService`.

**C2. Raise a claim.** As a customer, I want to raise a claim on one of my appliances, so that it gets repaired.

- I can only pick my own appliances.
- I see the outcome straight away: approved, needs review or rejected.
- Built: `raiseClaim` LWC, eligibility engine on claim insert.

**C3. Follow my claims.** As a customer, I want to see the status of my claims, so that I don't have to phone support.

- Built: `myClaims` LWC; emails on assignment, rejection and quote (`ClaimNotificationService`).

**C4. Answer a paid repair quote.** As a customer whose claim was rejected, I want to accept or decline a paid repair
quote, so that I can still get the appliance fixed.

- Accepting approves and routes the claim like any other, with a work order.
- I can't answer someone else's quote, or one already answered.
- Built: flow `Accept_Paid_Repair_Quote`, `PaidRepairQuoteService`.

## Support agent

**A1. Only valid claims get paid.** As a support agent, I want invalid claims caught automatically, so that we stop
paying for out-of-warranty, duplicate and fake-serial repairs.

- A claim is rejected if the serial isn't the customer's, there's already an open claim on the unit within the rule's
  window, the unit is out of warranty (offered a paid repair) or the fault is excluded.
- Anything the rules can't decide (no rule for the product, unknown dates, fault "Other") goes to Needs Review.
- Rules live in `Warranty_Rule__mdt`, changeable without a deploy.
- Built: `ClaimEligibilityService`.

**A2. Quote a rejected claim.** As a support agent, I want to offer a paid repair on a rejected claim, so that we keep
the customer.

- A quote is only allowed on a rejected claim (validation rule `Quote_Needs_Rejected_Claim`).

## Service manager

**M1. Claims routed automatically.** As a service manager, I want approved claims assigned to a nearby center with
capacity, so that nobody routes them by hand.

- Assigned to the least-loaded center covering the customer's postal code; an SLA due date is set per priority.
- Built: `ClaimAssignmentService`, `Service_Area__c`, `SLA_Setting__mdt`.

**M2. Know about SLA breaches before the customer does.** As a service manager, I want breached claims escalated, so that
I can act in time.

- An hourly batch flags breaches and sends a bell notification.
- Built: `ClaimSlaEscalationBatch`.

**M3. Dispatch with parts in stock.** As a service manager, I want to assign a technician and check live part stock in
one screen, so that technicians don't arrive without the parts.

- Only an active technician from the claim's center with the right skill can be assigned; two managers can't both
  assign the same work order.
- Stock comes live from the ERP; part orders are sent with retries and shipments come back from the ERP.
- The screen updates when someone else changes a work order.
- Built: `dispatchConsole` LWC, `DispatchConsoleController`, `ErpClient`, `PartOrderSubmitQueueable`,
  `ErpShipmentResource`.

## Service center partner

**P1. See only our own work.** As a service center, I want to see the claims and work orders assigned to us, and nobody
else's.

- Built: Apex sharing (`ClaimSharingService`) to the center's partner group, rebuilt nightly by `ClaimShareRecalcBatch`.

**P2. Get paid for repairs.** As a service center, I want to submit a reimbursement for a finished work order, so that
VoltEdge pays us.

- Built: `Reimbursement__c` from the partner portal.

## Finance

**F1. Approve payments.** As finance, I want small reimbursements approved automatically and large ones routed through
the regional manager to me, so that I only review what matters.

- The limit lives in `App_Setting__mdt`.
- Built: flow `Reimbursement_Auto_Approve`, approval process `Reimbursement_Approval`.

## Quality team

**Q1. Spot defective batches early.** As the quality team, I want to be alerted when a product model's manufacturing
batch fails more than normal, so that we can stop it before it grows into a recall.

- A nightly batch computes the failure rate per model and batch and raises a Quality Alert plus a platform event above
  the threshold.
- Built: `ProductDefectBatch`, `Quality_Alert__c`.

## Demo visitor / auditor

**D1. Look without changing anything.** As a visitor to the demo org, I want to browse every record, so that I can see
how the system works without breaking it.

- Read access to every VoltEdge record, customers and appliances; no create, edit or delete anywhere.
- Built: `VoltEdge_Read_Only` permission set on the Read Only profile.
