# 15. Paid repair quotes

**What it does.** When a claim is rejected (for example out of warranty), an agent can offer a paid repair. The
customer accepts or declines it in the portal.

**How it's built.**

- Claim fields `Quote_Amount__c` and `Quote_Status__c` (Offered / Accepted / Declined). Validation rule
  `Quote_Needs_Rejected_Claim`.
- **Screen flow** `Accept_Paid_Repair_Quote` on the portal home shows the oldest open quote.
- The write goes through `PaidRepairQuoteService` (`without sharing`, with its own ownership check).
  - Accept → Paid Repair, Approved → routed and given a work order like any approved claim.
  - Decline → stays Rejected.
  - "Not yours" and "already answered" give the same message, so other customers' claims aren't revealed.

**Other options.**

- An LWC for the screen.
- A system-mode autolaunched flow for the write.
- Give customers Edit access on claims.

**Why this one.**

- Two simple screens don't need an LWC. Flow is quicker to build and change.
- Customers only have Read access on claims, by design. The write has to run with elevated rights, and an elevated
  write is easier to guard and unit-test in Apex than in a system-mode flow.
- Reusing the normal claim trigger means an accepted quote is routed, shared and notified with no special code.

---

[← Reimbursements and approvals](14-reimbursements-and-approvals.md) · [All features](README.md) · [Notifications →](16-notifications.md)
