# 7. Reassignment when a center leaves

**What it does.** When a center is marked inactive (`Active_Partner__c` false), its not-yet-started claims are moved
to other centers.

**How it's built.**

- `AccountTriggerHandler` detects the change and enqueues `ClaimReassignmentQueueable`.
- The queueable works in chunks and chains itself, up to a maximum depth of 50, then logs and stops.
- Only "Assigned" claims move. "In Repair" stays put.
- The queueable only puts claims back to Approved. The claim trigger then routes them with the normal assignment
  logic.

**Other options.**

- Reassign synchronously in the Account trigger.
- A Batch Apex job.
- A scheduled cleanup.

**Why this one.**

- A center can hold hundreds of claims. That's too much work for the admin's single save, and it risks governor
  limits.
- A Queueable starts immediately and can chain, which is lighter than a batch for a one-off burst.
- **Bug found by tests**: the queueable first routed claims itself, then the trigger routed them again in the same
  update, using stale capacity. The center got overfilled. The fix: one routing path only, in the trigger.

---

[← Claim assignment and SLA due date](06-claim-assignment-and-sla-due-date.md) · [All features](README.md) · [SLA escalation →](08-sla-escalation.md)
