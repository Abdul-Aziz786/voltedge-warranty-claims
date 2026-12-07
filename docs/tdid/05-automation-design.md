# 5. Automation design

## 5.1 Trigger framework

- One trigger per object; each trigger is one line: `new XTriggerHandler().run();`.
- `TriggerHandler` (virtual, `inherited sharing`) dispatches on `Trigger.operationType` to `beforeInsert`,
  `afterUpdate` and so on. Handlers override only what they need.
- **Re-entry guard**: while a handler runs, DML it causes on the same object doesn't re-run it. Per handler, not per
  record (accepted trade-off).
- **Bypass**: `TriggerHandler.bypass('Name')` in code, or every handler via the `Bypass_Triggers` custom permission
  (Data Load permission set).

| Trigger                    | Object                   | Events                                                                                                |
| -------------------------- | ------------------------ | ----------------------------------------------------------------------------------------------------- |
| `AccountTrigger`           | `Account`                | before insert, before update, before delete, after insert, after update, after delete, after undelete |
| `AssetTrigger`             | `Asset`                  | before insert, before update, before delete, after insert, after update, after delete, after undelete |
| `ClaimShareRequestTrigger` | `Claim_Share_Request__e` | after insert                                                                                          |
| `ClaimTrigger`             | `Claim__c`               | before insert, before update, before delete, after insert, after update, after delete, after undelete |
| `LogEventTrigger`          | `Log_Event__e`           | after insert                                                                                          |
| `PartOrderTrigger`         | `Part_Order__c`          | before insert, before update, before delete, after insert, after update, after delete, after undelete |
| `WorkOrderPartTrigger`     | `Work_Order_Part__c`     | before insert, before update, before delete, after insert, after update, after delete, after undelete |
| `WorkOrderTrigger`         | `Work_Order__c`          | before insert, before update, before delete, after insert, after update, after delete, after undelete |

Account, Asset, Claim, Part Order, Work Order Part and Work Order triggers subscribe to all events, so a handler can
add an event without a trigger change. Only the events in the table below do work.

## 5.2 Automation inventory by object

| Object / event                | Automation                                                                                                                                                               |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Asset before insert / update  | `AssetWarrantyService.apply`: copy serial to `Serial_Key__c`; compute `Warranty_End_Date__c`                                                                             |
| Claim before insert           | 1. portal claims → owner `Claim_Intake` queue; 2. `ClaimEligibilityService.evaluate`; 3. newly Approved → `ClaimSlaService.setDueDates`, `ClaimAssignmentService.assign` |
| Claim before update           | Newly Approved (reviewer approval, accepted quote, reassignment) → SLA due date (only if blank) + assignment                                                             |
| Claim after insert / update   | 1. `WorkOrderService.syncWithClaims`; 2. `ClaimSharingService.syncShares`; 3. `ClaimNotificationService.notify`                                                          |
| Account after update          | `Active_Partner__c` true → false: enqueue `ClaimReassignmentQueueable`                                                                                                   |
| Work Order (insert / update)  | Publish `Work_Order_Update__e` (after commit) for live consoles                                                                                                          |
| Work Order Part before insert | Copy `Part__c.Unit_Cost__c` onto the line if blank (frozen price for the roll-up)                                                                                        |
| Part Order before insert      | `Order_Ref__c` (idempotency key), status Pending, warehouse from the center's region                                                                                     |
| Part Order after insert       | Enqueue `PartOrderSubmitQueueable` for Pending orders                                                                                                                    |
| `Claim_Share_Request__e`      | `ClaimShareRequestTrigger`: share the listed claims with their current center (Automated Process user)                                                                   |
| `Log_Event__e`                | `LogEventTrigger`: `ErrorLogger.persist` → `Error_Log__c`                                                                                                                |
| Reimbursement before save     | Flow `Reimbursement_Auto_Approve`                                                                                                                                        |
| Reimbursement after save      | Flow `Reimbursement_Submit_For_Approval` → approval process `Reimbursement_Approval`                                                                                     |

## 5.3 Claim lifecycle

```mermaid
stateDiagram-v2
  [*] --> Approved: eligibility passes
  [*] --> NeedsReview: no rule / no dates / fault Other
  [*] --> Rejected: invalid serial / duplicate / out of warranty / excluded fault
  NeedsReview --> Approved: agent approves
  NeedsReview --> Rejected: agent rejects
  Rejected --> Approved: customer accepts paid repair quote
  Approved --> Assigned: center found (same save)
  Approved --> Approved: no center with capacity (waits)
  Assigned --> Approved: center deactivated (queueable puts it back, then reassigned)
  Assigned --> InRepair: manual
  InRepair --> Resolved: manual
  Resolved --> Closed: manual
  Closed --> [*]
```

Status values: New, Eligibility Check, Approved, Needs Review, Rejected, Assigned, In Repair, Resolved, Closed.

### Eligibility rules (`ClaimEligibilityService`, before insert)

Evaluated in this fixed order; the first match decides.

| #   | Check                                                                                              | Result                     |
| --- | -------------------------------------------------------------------------------------------------- | -------------------------- |
| 1   | Asset has no serial, or belongs to another customer                                                | Rejected — Invalid Serial  |
| 2   | No `Warranty_Rule__mdt` for the product family                                                     | Needs Review               |
| 3   | Non-rejected claim on the same asset within `Duplicate_Window_Days__c` (including the same insert) | Rejected — Duplicate       |
| 4   | Warranty end date can't be determined                                                              | Needs Review               |
| 5   | Warranty ended before today                                                                        | Rejected — Out of Warranty |
| 6   | Fault in `Excluded_Faults__c`                                                                      | Rejected — Excluded Fault  |
| 7   | Fault "Other"                                                                                      | Needs Review               |
| —   | Otherwise                                                                                          | Approved (Auto-Approved)   |

### Assignment (`ClaimAssignmentService`, before save)

1. Candidates: active Service Center accounts with a `Service_Area__c` for the claim's postal code.
2. Load: one aggregate query of open claims (Assigned, In Repair) per candidate, then counted in memory as claims in
   the same batch are placed.
3. Choose the lowest load ratio (open ÷ `Max_Open_Work_Orders__c`); tie → larger capacity.
4. Found: `Service_Center__c` set, status Assigned. Not found: stays Approved, unassigned.

### Work orders (`WorkOrderService`, after save)

- Claim becomes Assigned with no open work order → create one, Unassigned.
- Claim moves to another center → its open work orders lose the technician and return to Unassigned.

### Notifications (`ClaimNotificationService`, after save)

| Change                        | Email template                                              | Bell notification                                     |
| ----------------------------- | ----------------------------------------------------------- | ----------------------------------------------------- |
| Service center set or changed | `Claim_Assigned`                                            | `Claim_Assigned` to the center's active partner users |
| Status becomes Rejected       | `Claim_Rejected`                                            | —                                                     |
| Quote status becomes Offered  | `Paid_Repair_Quote` (wins over the others in the same save) | —                                                     |

## 5.4 Flows

| Flow                                | Type                          | Object / entry                                                                   | Logic                                                                                                                                                                                              |
| ----------------------------------- | ----------------------------- | -------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Reimbursement_Auto_Approve`        | Record-triggered, before save | `Reimbursement__c` create/update; acts when status is Submitted or Auto-Approved | Labour + parts ≤ `App_Setting__mdt.Reimbursement_Auto_Approve_Limit__c` → Auto-Approved; else stays Submitted. Computes the total itself because the formula isn't evaluated before save on insert |
| `Reimbursement_Submit_For_Approval` | Record-triggered, after save  | `Reimbursement__c` create/update; acts when status is Submitted                  | Submit for approval (needs a saved record)                                                                                                                                                         |
| `Accept_Paid_Repair_Quote`          | Screen flow                   | Customer portal home                                                             | Shows the oldest open quote; Accept / Decline (decision uses "Was Selected" on the choice) → `PaidRepairQuoteService`                                                                              |

## 5.5 Approval process `Reimbursement_Approval`

| Step               | Approver                          | On approve                             | On reject                 |
| ------------------ | --------------------------------- | -------------------------------------- | ------------------------- |
| Initial submission | —                                 | Status Pending Approval, record locked | —                         |
| 1                  | Queue `Regional_Service_Managers` | Go to step 2                           | Status Rejected, unlocked |
| 2                  | Queue `Finance_Approvers`         | Status Approved, locked                | Status Rejected, unlocked |
| Recall             | Submitter                         | —                                      | Status Draft              |

Paid is set by Finance after payment. Reimbursement statuses: Draft, Submitted, Auto-Approved, Pending Approval,
Approved, Rejected, Paid.

## 5.6 Validation rules

| Object             | Rule                           | Active | Error message                                                                                         |
| ------------------ | ------------------------------ | ------ | ----------------------------------------------------------------------------------------------------- |
| `Claim__c`         | `Quote_Needs_Rejected_Claim`   | true   | Offer a quote only on a rejected claim, with an amount above zero.                                    |
| `Reimbursement__c` | `Amounts_Locked_After_Submit`  | true   | Amounts can only be changed while the reimbursement is Draft or Rejected.                             |
| `Reimbursement__c` | `Center_Must_Match_Claim`      | true   | The service center must be the one assigned to the work order's claim.                                |
| `Reimbursement__c` | `Partner_Status_Changes`       | true   | Partners can only save a reimbursement as Draft or submit it, and only while it is Draft or Rejected. |
| `Reimbursement__c` | `Work_Order_Must_Be_Completed` | true   | Submit a reimbursement only after the work order is completed.                                        |

Approval field updates skip validation rules, which is why only the approval process can set Approved or Rejected,
while `Partner_Status_Changes` blocks partners from doing it.

## 5.7 Order of execution for a portal claim (one save)

1. Before insert: owner → `Claim_Intake`; eligibility; SLA due date; assignment.
2. Record saved.
3. After insert: work order created; share requested via `Claim_Share_Request__e` (portal user); emails and bell
   notifications sent.
4. Commit → `Claim_Share_Request__e` and `Work_Order_Update__e` delivered → the share is inserted by the Automated
   Process user; open Dispatch Consoles refresh.

Query budget for this path at 200 claims: 11 SOQL (eligibility 2, assignment 2, work orders 1, sharing 2,
notifications 4), asserted in `ClaimAssignmentServiceTest`.

---

[← Security model](04-security-model.md) · [All sections](README.md) · [Apex design →](06-apex-design.md)
