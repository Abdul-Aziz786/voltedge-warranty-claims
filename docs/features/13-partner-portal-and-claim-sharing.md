# 13. Partner portal and claim sharing

**What it does.** Each service center's staff log in and see only their center's claims and work orders, and get
access the moment a claim is assigned to them.

**How it's built.**

- Experience Cloud Aura site "VoltEdge Partners" (Partner Central template), Partner Community licence (with roles).
- `ClaimSharingService` (Apex managed sharing):
  - Row cause `Service_Center__c`, Edit access.
  - **One share per claim** to the `RoleAndSubordinates` group of the center's top partner role, so partner users
    added later are covered with no code.
  - On a center change, only rows with this row cause are replaced. Owner and Manual shares are never touched.
- **Portal transactions**: a share row can't be inserted inside a portal user's transaction. Those saves publish
  `Claim_Share_Request__e` after commit, and `ClaimShareRequestTrigger` shares the claims as the Automated Process
  user.
- **Nightly repair**: `ClaimShareRecalcBatch` at 3:00 compares the shares each claim has with the one it should have.
  It adds missing shares, removes wrong or stale ones, and leaves correct ones alone, so there's no churn.
- Partners see the appliance and serial through **formula fields** on the claim, without being given the customer's
  account or asset.
- Account Role Optimization is turned off, so every partner account has stable roles to share with.

**Other options.**

- Criteria-based sharing rules per center.
- Share to each partner user individually.
- Make the center the record owner.
- Territory management.
- Implicit partner sharing via account ownership only.

**Why this one.**

- **Sharing rules** need one rule per center, maintained by hand as centers join. They can't follow a lookup to a
  role group dynamically.
- **Per-user shares** multiply rows and must be rebuilt whenever staff change. One share to a role group covers the
  whole team, present and future.
- **Changing the owner** would break internal ownership, queues and reporting.
- Custom row cause shares survive owner changes, and they are easy to find and recalculate.
- **Self-healing**: the event path can fail quietly (a failed publish returns an error, it doesn't throw), and
  centers join the portal after claims exist. The nightly diff batch fixes both.

---

[← Customer portal](12-customer-portal.md) · [All features](README.md) · [Reimbursements and approvals →](14-reimbursements-and-approvals.md)
