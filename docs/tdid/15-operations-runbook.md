# 15. Operations runbook

## 15.1 Daily checks

| Check                      | Where                                              | Healthy                                                                      |
| -------------------------- | -------------------------------------------------- | ---------------------------------------------------------------------------- |
| New errors                 | Error Log tab, sorted by Created Date              | None, or understood                                                          |
| Integration failures       | Integration Log, status code ≥ 400                 | None, or ERP outage known                                                    |
| Stuck part orders          | Part Orders with status Failed or Pending > 1 hour | None                                                                         |
| Batch results              | Setup → Apex Jobs                                  | SLA hourly, defect 2:00, sharing 3:00 completed with 0 errors                |
| Scheduled jobs present     | Setup → Scheduled Jobs                             | The three jobs listed in [9.1](09-async-and-scheduling.md#91-scheduled-jobs) |
| Unassigned approved claims | Claims: Status = Approved, Service Center blank    | None (else no center covers the postal code or all are full)                 |

## 15.2 Common tasks

| Task                                                        | How                                                                                                                                                                                                        |
| ----------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Add a service center                                        | Business Account, record type Service Center, set capacity and region, Active Partner ticked; add `Service_Area__c` rows for its postal codes                                                              |
| Put a center on the partner portal                          | Enable as partner account; create partner users (Partner Community User profile + `VoltEdge_Technician`); existing claims are shared by the next 3:00 run (or run `scripts/apex/recalc-claim-shares.apex`) |
| Remove a center                                             | Untick Active Partner: its Assigned claims are reassigned automatically                                                                                                                                    |
| Add a technician                                            | Contact, record type Technician, on the center; skills; daily job limit; Active                                                                                                                            |
| Change warranty length / excluded faults / duplicate window | Setup → Custom Metadata → Warranty Rule                                                                                                                                                                    |
| Change SLA hours or escalation inbox                        | Setup → Custom Metadata → SLA Setting                                                                                                                                                                      |
| Change auto-approve limit, defect threshold, retries        | Setup → Custom Metadata → App Setting                                                                                                                                                                      |
| Bulk data load                                              | Assign `VoltEdge_Data_Load` (bypasses triggers), load, then remove it                                                                                                                                      |
| Deploy Apex                                                 | `unschedule-jobs.apex` → deploy → `schedule-jobs.apex`                                                                                                                                                     |

## 15.3 Troubleshooting

| Symptom                                     | Likely cause                                                                                                 | Fix                                                                                                                                                             |
| ------------------------------------------- | ------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Stock check: "ERP stock check failed", 401  | Wrong key on the External Credential (publishable instead of secret), or "Allow Formulas in HTTP Header" off | Re-enter the `sb_secret_` key; tick the setting                                                                                                                 |
| Stock check returns nothing (200, empty)    | Publishable key saved: RLS hides every row                                                                   | Use the secret key                                                                                                                                              |
| Part orders stay Pending                    | Queueable not running or failed                                                                              | Apex Jobs; Error Log (finalizer entry)                                                                                                                          |
| Part order Failed                           | ERP down after all retries, or a 4xx request error                                                           | Read Integration Log; create a new part order once fixed                                                                                                        |
| Shipments not reaching Salesforce           | Integration user locked, connected app secret rotated, endpoint down                                         | Check the Supabase outbox (`sf_last_error`); fix credentials; it retries every 5 minutes                                                                        |
| Partner can't see a claim                   | Share missing (center joined the portal later, event failed)                                                 | Wait for 3:00, or run `recalc-claim-shares.apex`                                                                                                                |
| Customer emails not sent                    | Daily email limit, customer without email, deliverability setting                                            | Error Log; Setup → Deliverability                                                                                                                               |
| Deploy fails "scheduled job" / class in use | Batches scheduled                                                                                            | Unschedule, deploy, reschedule                                                                                                                                  |
| Claims stay Approved, no center             | No `Service_Area__c` for the postal code, or every center at capacity                                        | Add a service area or raise capacity; then set the claim's status to Needs Review and back to Approved to re-route (routing runs when a claim becomes Approved) |

---

[← Deployment and environments](14-deployment-and-environments.md) · [All sections](README.md) ·
[Known limitations →](16-limitations-and-future-work.md)
