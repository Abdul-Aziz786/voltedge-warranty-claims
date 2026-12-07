# 17. Defect detection

**What it does.** Every night, finds product models whose manufacturing batch fails more often than normal, and
raises a Quality Alert before the problem grows into a recall.

**How it's built.**

- `ProductDefectBatch`, nightly at 2:00:
  - The scope is assets with a product and a batch number. A `LIMIT 1` subquery tells whether the unit has a real
    failure claim.
  - `Database.Stateful` maps count units and failing units per product + batch. Nothing is written per chunk.
  - In `finish()`, it compares the failure rate with `Defect_Rate_Threshold__c` (5%), ignoring batches below
    `Defect_Min_Units__c` (20 units). It inserts or refreshes `Quality_Alert__c` and publishes
    `Quality_Alert_Raised__e` for new alerts.
- What counts as a failure: a claim not rejected as Duplicate, Invalid Serial or Excluded Fault. Out of Warranty
  still counts, because the unit did fail.
- An open alert for the same product + batch is refreshed, not duplicated.

**Other options.**

- A report with a threshold-based subscription.
- CRM Analytics / Tableau anomaly detection.
- A real-time check in the claim trigger.
- Roll-up fields on Product2.

**Why this one.**

- A report can show rates but can't create a trackable alert record with an owner and status, or fire an event
  other systems can react to.
- CRM Analytics needs extra licences.
- A per-claim real-time check would rescan all of a batch's assets on every claim. A nightly batch reads everything
  once through a QueryLocator, which scales to millions of assets.
- The minimum-units rule avoids false alarms (1 failure out of 1 unit isn't a 100% failure rate).

---

[← Notifications](16-notifications.md) · [All features](README.md) · [Reports and dashboard →](18-reports-and-dashboard.md)
