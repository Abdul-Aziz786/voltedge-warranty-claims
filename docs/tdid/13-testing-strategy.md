# 13. Testing strategy

## 13.1 Test levels

| Level                   | Tooling                                                    | Scope                                                                            |
| ----------------------- | ---------------------------------------------------------- | -------------------------------------------------------------------------------- |
| Apex unit / integration | Apex tests, `TestDataFactory`, `ErpCalloutMock`            | Every service, handler, controller, batch, queueable and REST resource           |
| LWC unit                | Jest (`sfdx-lwc-jest`)                                     | 23 tests over the Dispatch and portal components                                 |
| Static analysis         | Salesforce Code Analyzer v5 (Recommended rules) and ESLint | Zero violations required                                                         |
| Deployment              | Fresh scratch org per CI run                               | Proves the project deploys from source alone                                     |
| Live checks             | Scratch / demo org, logged in as each persona              | Screen flows, portals, ERP round trip, reports (recorded in `docs/decisions.md`) |

## 13.2 Apex test standards

- **Every service has**: a positive case, negative cases, a bulk case with 200 records, and `System.runAs` cases
  where permissions or sharing are the subject.
- **Query budgets are asserted**: the 200-claim insert must use exactly the planned number of queries (11).
- **Test data**: `TestDataFactory` returns unsaved records (tests control DML) with a random per-transaction prefix
  for unique values.
- **Callouts**: `ErpCalloutMock` returns a fixed status/body or simulates a timeout.
- **Async**: queueable chains are guarded by `Test.isRunningTest()`; chunk logic is tested with chunk size 1. Batches
  are tested both with `executeBatch` and chunk by chunk through `start().iterator()`.
- **Contracts first** for code written on request (sharing service, defect batch, share recalculation): the test
  class was written before the implementation.

## 13.3 Coverage

148 Apex tests, 93% org-wide coverage (the lowest own class is `ClaimReassignmentQueueable`). 19 test classes.

| Area               | Test classes (examples)                                                                                             |
| ------------------ | ------------------------------------------------------------------------------------------------------------------- |
| Framework, logging | `TriggerHandlerTest`, `ErrorLoggerTest`, `AsyncFailureFinalizerTest`                                                |
| Claim pipeline     | `ClaimEligibilityServiceTest`, `ClaimAssignmentServiceTest`, `WorkOrderServiceTest`, `ClaimNotificationServiceTest` |
| Sharing, security  | `ClaimSharingServiceTest`, `GuestAccessTest`                                                                        |
| Integration        | `PartOrderSubmitQueueableTest`, `ErpShipmentResourceTest`                                                           |
| Approvals, quotes  | `ReimbursementApprovalTest`, `PaidRepairQuoteServiceTest`                                                           |
| Batches            | `ProductDefectBatchTest`, SLA and recalculation tests                                                               |

## 13.4 Known test gaps

- Screen flows can't run in Apex tests: `Accept_Paid_Repair_Quote` was verified live.
- Criteria-based sharing rules aren't applied in Apex tests: tests insert the equivalent share rows.
- Apex tests don't check class access from permission sets: verified live.
- No load testing beyond 200-record tests.

## 13.5 User acceptance scenarios

The [usage scenarios](../usage/README.md) double as UAT scripts: each one lists the persona, the steps and the
expected system behaviour.

---

[← Non-functional design](12-non-functional.md) · [All sections](README.md) ·
[Deployment and environments →](14-deployment-and-environments.md)
