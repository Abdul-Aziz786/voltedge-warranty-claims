# 9. Asynchronous processing and scheduling

## 9.1 Scheduled jobs

Scheduled by `scripts/apex/schedule-jobs.apex` (safe to re-run; skips jobs already scheduled). Paused by
`scripts/apex/unschedule-jobs.apex` before deployments that recompile Apex.

| Job name (CronTrigger)              | Class                     | Cron          | Scope (QueryLocator)                                                                              | Batch size |
| ----------------------------------- | ------------------------- | ------------- | ------------------------------------------------------------------------------------------------- | ---------- |
| Claim SLA Escalation (hourly)       | `ClaimSlaEscalationBatch` | `0 0 * * * ?` | Claims with `SLA_Due__c` < now, not escalated, status not Resolved/Closed/Rejected                | 200        |
| Product Defect Detection (nightly)  | `ProductDefectBatch`      | `0 0 2 * * ?` | Assets with a product and manufacturing batch, plus a `LIMIT 1` subquery for a real failure claim | 200        |
| Claim Share Recalculation (nightly) | `ClaimShareRecalcBatch`   | `0 0 3 * * ?` | Every claim (center-less included, so stale shares are removed)                                   | 200        |

Each class has a static `schedule…()` method with a fixed job name, so scheduling twice is detected.

## 9.2 Queueables

| Class                        | Enqueued by                               | Chaining                                                   | Limits / safety                                             |
| ---------------------------- | ----------------------------------------- | ---------------------------------------------------------- | ----------------------------------------------------------- |
| `PartOrderSubmitQueueable`   | Part order after insert; itself           | Next 50 orders; delayed re-enqueue (2/4/8 min) for retries | `Database.AllowsCallouts`; ≤ 50 callouts per run; finalizer |
| `ClaimReassignmentQueueable` | Account after update (center deactivated) | Next chunk                                                 | Max depth 50, then logs and stops; finalizer                |

Chained enqueues are skipped in tests (`Test.isRunningTest()`), and chunk logic is tested with a chunk size of 1.

## 9.3 Event-driven asynchronous work

| Event                     | Runs as              | Work                                                |
| ------------------------- | -------------------- | --------------------------------------------------- |
| `Log_Event__e`            | Automated Process    | Insert `Error_Log__c`                               |
| `Claim_Share_Request__e`  | Automated Process    | Insert `Claim__Share` rows for portal-raised claims |
| `Work_Order_Update__e`    | Browser (empApi)     | Refresh Dispatch Console panels                     |
| `Quality_Alert_Raised__e` | External subscribers | (Hook for downstream systems)                       |

## 9.4 ERP-side scheduling

| Mechanism        | Frequency          | Work                                         |
| ---------------- | ------------------ | -------------------------------------------- |
| Postgres trigger | On shipment change | Calls `sync-shipments` immediately           |
| pg_cron          | Every 5 minutes    | Calls `sync-shipments` for anything unsynced |

## 9.5 Failure handling

- Batches use partial-success DML and log failures once per kind per chunk.
- Queueables attach `AsyncFailureFinalizer`, which logs `UNHANDLED_EXCEPTION` results with the job id.
- A failed nightly sharing run is harmless: the next night repairs everything.

---

[← Integration design](08-integration-design.md) · [All sections](README.md) ·
[Error handling and logging →](10-error-handling-and-logging.md)
