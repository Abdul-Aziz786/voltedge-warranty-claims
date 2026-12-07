# 6. Apex design

## 6.1 Class catalogue

| Class                         | Sharing                           | Type                                  | Responsibility                                                                                          | Called by                                          |
| ----------------------------- | --------------------------------- | ------------------------------------- | ------------------------------------------------------------------------------------------------------- | -------------------------------------------------- |
| `TriggerHandler`              | inherited                         | Virtual base                          | Event dispatch, re-entry guard, bypass                                                                  | Every handler                                      |
| `AccountTriggerHandler`       | inherited                         | Handler                               | Detect deactivated centers, enqueue reassignment                                                        | `AccountTrigger`                                   |
| `AssetTriggerHandler`         | inherited                         | Handler                               | Delegates to `AssetWarrantyService`                                                                     | `AssetTrigger`                                     |
| `ClaimTriggerHandler`         | inherited                         | Handler                               | Orchestrates claim services in order ([5.2](05-automation-design.md#52-automation-inventory-by-object)) | `ClaimTrigger`                                     |
| `PartOrderTriggerHandler`     | inherited                         | Handler                               | Order reference, status, warehouse; enqueue submission                                                  | `PartOrderTrigger`                                 |
| `WorkOrderPartTriggerHandler` | inherited                         | Handler                               | Freeze unit cost on the line                                                                            | `WorkOrderPartTrigger`                             |
| `WorkOrderTriggerHandler`     | inherited                         | Handler                               | Publish `Work_Order_Update__e`                                                                          | `WorkOrderTrigger`                                 |
| `AssetWarrantyService`        | inherited                         | Service                               | Serial key and warranty end date                                                                        | Asset handler                                      |
| `WarrantyRules`               | inherited                         | Helper                                | `Warranty_Rule__mdt` by family, excluded faults                                                         | Warranty and eligibility services                  |
| `ClaimEligibilityService`     | inherited (+ system-mode queries) | Service                               | Eligibility engine                                                                                      | Claim handler                                      |
| `ClaimSlaService`             | inherited                         | Service                               | SLA due date from priority                                                                              | Claim handler                                      |
| `ClaimAssignmentService`      | inherited                         | Service                               | Center selection by postal code and load                                                                | Claim handler                                      |
| `WorkOrderService`            | inherited (system-mode DML)       | Service                               | Create / reset work orders                                                                              | Claim handler                                      |
| `ClaimSharingService`         | **without**                       | Service                               | Apex managed sharing: sync, share requests, recalculate                                                 | Claim handler, share request trigger, recalc batch |
| `ClaimNotificationService`    | inherited                         | Service                               | Bulk emails and partner notifications                                                                   | Claim handler                                      |
| `PaidRepairQuoteService`      | **without**                       | Invocable service                     | Accept / decline a quote with ownership check                                                           | Flow `Accept_Paid_Repair_Quote`                    |
| `ClaimReassignmentQueueable`  | inherited                         | Queueable (chained, max depth 50)     | Put a deactivated center's Assigned claims back to Approved                                             | Account handler                                    |
| `PartOrderSubmitQueueable`    | inherited                         | Queueable + `AllowsCallouts`          | Send Pending orders (50 per run), retries with delay                                                    | Part order handler, itself                         |
| `AsyncFailureFinalizer`       | inherited                         | `Finalizer`                           | Log uncaught exceptions of queueables                                                                   | Both queueables                                    |
| `ClaimSlaEscalationBatch`     | inherited                         | Batch + Schedulable (hourly)          | Escalate breached claims, notify, email digest                                                          | Schedule                                           |
| `ProductDefectBatch`          | inherited                         | Batch + Stateful + Schedulable (2:00) | Failure rate per model + batch → Quality Alerts                                                         | Schedule                                           |
| `ClaimShareRecalcBatch`       | inherited                         | Batch + Schedulable (3:00)            | Nightly sharing repair                                                                                  | Schedule, `recalc-claim-shares.apex`               |
| `ErpClient`                   | inherited                         | Integration client                    | Callouts through `callout:Supabase_ERP`; in-memory logs; retryable errors                               | Queueable, Dispatch controller                     |
| `ErpShipmentResource`         | with                              | `@RestResource('/erp/shipment')`      | Inbound shipment updates                                                                                | ERP Edge Function                                  |
| `DispatchConsoleController`   | with                              | `@AuraEnabled` controller             | Centers, work order queue, technicians, assignment, parts, stock                                        | Dispatch LWCs                                      |
| `CustomerPortalController`    | with                              | `@AuraEnabled` controller             | Claims list for both portals (user mode)                                                                | `myClaims`                                         |
| `ErrorLogger`                 | inherited                         | Utility                               | Publish `Log_Event__e`; persist logs; limit guard                                                       | Everything                                         |
| `ErpCalloutMock`              | —                                 | `HttpCalloutMock` (tests)             | Configurable fake ERP                                                                                   | Tests                                              |

Plus `TestDataFactory` and 19 test classes ([Testing strategy](13-testing-strategy.md)).

## 6.2 Patterns and conventions

| Pattern                          | Applied as                                                                                                                       |
| -------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| Thin trigger, handler, service   | Triggers call handlers; handlers orchestrate; services hold logic and are unit-tested directly                                   |
| Bulkification                    | Collect Ids → one query per kind → maps → in-memory decisions → one DML per kind                                                 |
| Before-save decisions            | Eligibility, SLA and assignment write onto `Trigger.new`: no extra DML, no recursion                                             |
| User mode by default             | `WITH USER_MODE`, `insert as user`, `update as user`; exceptions listed in [4.8](04-security-model.md#48-system-mode-exceptions) |
| Partial success for side effects | `Database.insert(list, false)`, `sendEmail(emails, false)`; failures aggregated and logged                                       |
| Configuration                    | Custom Metadata via `getAll()` (no SOQL)                                                                                         |
| Callouts before DML              | `ErpClient` buffers logs; callers insert them after the last callout                                                             |
| Idempotency                      | `Order_Ref__c` generated once in before insert; reused on every retry                                                            |
| Errors to users                  | `AuraHandledException` with readable messages in controllers                                                                     |
| Concurrency                      | `SELECT … FOR UPDATE` before assigning a technician                                                                              |
| Suppressions                     | `@SuppressWarnings('PMD.…')` with a reason, only where code is intentionally that way                                            |

## 6.3 Governor-limit budgets

| Path                      | Budget (asserted or designed)                                                  |
| ------------------------- | ------------------------------------------------------------------------------ |
| Claim insert, 200 records | 11 SOQL total, fixed regardless of volume (asserted)                           |
| Eligibility               | 2 SOQL                                                                         |
| Assignment                | 2 SOQL                                                                         |
| Notifications             | 4 SOQL, 1 `sendEmail` call (asserted)                                          |
| Part order queueable      | ≤ 50 callouts per run (limit 100); remainder chained                           |
| Reassignment queueable    | Chunked, chain depth ≤ 50                                                      |
| Share recalculation batch | 3 SOQL per chunk of 200                                                        |
| Logging                   | ≤ 150 Publish Immediately events per transaction; beyond that, debug log       |
| Defect batch              | Nothing written per chunk; one query, update, insert and publish in `finish()` |

## 6.4 Coding standards

Follow the project skills in `.claude/skills/` (`apex-standards`, `apex-test-standards`, `lwc-standards`,
`erp-integration`, `sf-deploy`). Code Analyzer's Recommended rules must report zero violations
([Testing strategy](13-testing-strategy.md)).

---

[← Automation design](05-automation-design.md) · [All sections](README.md) · [User interface design →](07-ui-design.md)
