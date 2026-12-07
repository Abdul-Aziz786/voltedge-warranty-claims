# 8. SLA escalation

**What it does.** Every hour, finds claims past their deadline, flags them, and alerts the right people before the
customer complains.

**How it's built.**

- `ClaimSlaEscalationBatch` (Batch Apex plus Schedulable), hourly.
- Flags `Escalated__c` using partial-success DML.
- Sends a **custom notification** (bell and mobile) to the owner and the Service Escalations group.
- Sends one **email digest per escalation inbox per chunk**. The inbox comes from
  `SLA_Setting__mdt.Escalation_Email__c` for the priority.
- A failed notification is logged and never undoes the flag.

**Other options.**

- A scheduled-path record-triggered Flow ("X hours after SLA due").
- Entitlement milestone actions.
- Time-based workflow (retired).

**Why this one.**

- Scheduled paths queue one interview per record. If the due date changes, they have to be re-evaluated, and at
  volume they're hard to monitor.
- A batch reads all breached claims in one pass, groups emails into digests instead of one per claim, and is easy
  to test and re-run.
- **Trade-off**: up to an hour's delay. That's acceptable for SLA windows measured in hours or days.

---

[← Reassignment when a center leaves](07-reassignment-when-a-center-leaves.md) · [All features](README.md) · [Work orders and the dispatch console →](09-work-orders-and-the-dispatch-console.md)
