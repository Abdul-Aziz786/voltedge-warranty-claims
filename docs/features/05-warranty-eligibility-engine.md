# 5. Warranty eligibility engine

**What it does.** Decides every new claim instantly: **Approved**, **Needs Review** or **Rejected** (with a reason).
This stops paying for out-of-warranty, duplicate and fake-serial repairs.

**How it's built.**

- `ClaimEligibilityService`, called by `ClaimTriggerHandler` in **before insert**. The decision is written onto the
  records being inserted, so no extra DML.
- Fixed rule order:
  1. Invalid Serial (no serial, or the asset isn't the customer's) → Rejected
  2. No warranty rule for the product family → Needs Review
  3. Duplicate (a non-rejected claim on the same asset within the rule's window, including another claim in the same
     insert) → Rejected
  4. Warranty end unknown → Needs Review
  5. Out of Warranty → Rejected (paid repair possible)
  6. Excluded Fault → Rejected
  7. Fault "Other" → Needs Review
- The asset and duplicate queries use **`WITH SYSTEM_MODE`**.
- 2 SOQL queries regardless of batch size, asserted in a 200-record test.

**Other options.**

- A record-triggered Flow with decision elements.
- Validation rules.
- An after-insert process that updates the claims.
- Einstein / Business Rules Engine (decision tables).

**Why this one.**

- **Before insert** is the cheapest point: no second DML, no recursion, and the claim is born with its outcome.
- **System mode is a security decision.** Claims are Private. A customer or agent running in user mode can't see
  someone else's earlier claim on the same unit, so a user-mode duplicate check would pass, and the same repair would
  be paid twice. Proven by `evaluate_agentCannotSeeExistingClaim_stillDetectsDuplicate`.
- **Order matters**: a fraudulent or duplicate claim must be labelled as such even if it's also expired. That's easy
  to guarantee and test in Apex, harder to keep readable in a large Flow.
- Validation rules can only block a save. They can't set a status, and they can't look at other claims.
- Decision tables would suit a much larger rule set. Here the _data_ that changes (warranty months, excluded faults,
  duplicate window) is in Custom Metadata, and the _logic_ is code with tests.

---

[← Appliance registration and warranty dates](04-appliance-registration-and-warranty-dates.md) · [All features](README.md) · [Claim assignment and SLA due date →](06-claim-assignment-and-sla-due-date.md)
