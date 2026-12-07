# 6. Claim assignment and SLA due date

**What it does.** Sends each approved claim to a service center that covers the customer's postal code and has
capacity, and sets a repair deadline based on priority.

**How it's built.**

- `ClaimAssignmentService`:
  - `Service_Area__c` maps postal codes to centers. One postal code can have several centers.
  - Among candidates, it picks the **lowest load ratio** (open claims ÷ `Max_Open_Work_Orders__c`). On a tie, the
    larger center wins.
  - Load comes from one aggregate query, then is counted in memory, so a 200-claim insert spreads correctly across
    centers.
  - No center available → the claim stays Approved and unassigned. The save doesn't fail.
- `ClaimSlaService`:
  - `SLA_Due__c` = approval time + hours from `SLA_Setting__mdt` for the priority (calendar hours).
  - Never moved once set, so reassignment doesn't reset the promise to the customer.

**Other options.**

- Omni-Channel routing.
- Assignment rules (Case only) or queues per region.
- Round-robin.
- Entitlement milestones for the SLA.
- `BusinessHours.add()` for working-hours SLAs.

**Why this one.**

- Assignment rules don't exist for custom objects.
- Omni-Channel routes work to _agents_ by availability. Here the target is a _partner company_ chosen by geography
  and capacity, which is a data rule.
- Load-ratio balancing is fairer than round-robin when centers differ in size.
- In-memory counting is what makes bulk inserts correct. Counting per record would overfill the first center.
- **Shortcut documented**: calendar hours. `BusinessHours.add()` is a one-line change if the business defines working
  hours.

---

[← Warranty eligibility engine](05-warranty-eligibility-engine.md) · [All features](README.md) · [Reassignment when a center leaves →](07-reassignment-when-a-center-leaves.md)
