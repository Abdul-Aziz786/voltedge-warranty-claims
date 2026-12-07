# 14. Reimbursements and approvals

**What it does.** A service center bills VoltEdge for a finished repair. Small amounts are approved automatically.
Larger ones go to the Regional Manager, then Finance.

**How it's built.**

- **Before-save flow** `Reimbursement_Auto_Approve`: Auto-Approved when labour + parts ≤ the limit in
  `App_Setting__mdt` (5,000).
- **After-save flow** `Reimbursement_Submit_For_Approval`: submits the rest. The partner just sets Status to
  Submitted.
- **Approval process** `Reimbursement_Approval`: Regional Service Managers queue → Finance Approvers queue. Each
  queue is built from a role.
  - Approved → locked.
  - Rejected → unlocked, so the partner can fix and resubmit.
- **Validation rules**: partners can only save Draft or Submitted; amounts are locked after submit; the work order
  must be completed; the center must match the claim.
- Criteria-based sharing gives Regional Managers read access and Finance edit access to every non-draft
  reimbursement.

**Other options.**

- Apex for the threshold and the routing.
- A custom approval UI.
- Flow Orchestration.
- A "Submit for Approval" button for partners.

**Why this one.**

- **The rule of thumb used throughout**: Flow for a single-record decision that a non-developer may want to change,
  or for a screen. Apex for logic across many records, guarded system-mode writes, or deep testing.
- The threshold is one record, one comparison, one field update. A before-save flow costs no DML, and Finance can
  change the limit without a deploy.
- The approval process brings history, recall, record locking, and email and mobile approval for free. Queues built
  from roles mean a new manager needs no change.
- Auto-submit removes the "forgot to click Submit" failure.
- **Validation rules apply on every path** (UI, API, portal). Approval field updates skip them, which is why only the
  approval process can set Approved or Rejected.

---

[← Partner portal and claim sharing](13-partner-portal-and-claim-sharing.md) · [All features](README.md) · [Paid repair quotes →](15-paid-repair-quotes.md)
