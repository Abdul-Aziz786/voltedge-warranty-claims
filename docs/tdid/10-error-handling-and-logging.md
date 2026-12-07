# 10. Error handling and logging

## 10.1 Strategy

| Rule                                            | Implementation                                                                                         |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| Logs survive the failing transaction's rollback | `ErrorLogger` publishes `Log_Event__e` (Publish Immediately); `LogEventTrigger` inserts `Error_Log__c` |
| Logging never throws                            | Past the Publish Immediately limit (150), the entry goes to the debug log instead                      |
| Mass failures don't flood the log               | Callers aggregate: one entry per kind of failure, with a count and up to 5 examples                    |
| Side effects never fail the main save           | Partial-success DML, `sendEmail(…, false)`, try/catch around notifications and publishes               |
| Async jobs never fail silently                  | `AsyncFailureFinalizer` on queueables                                                                  |
| Every integration call is traceable             | `Integration_Log__c` for each outbound and inbound call                                                |
| Users get readable errors                       | `AuraHandledException` in controllers; validation rule messages; flow screen messages                  |

## 10.2 Log objects

| Object               | Written by                                              | Content                                                                                                                      |
| -------------------- | ------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| `Error_Log__c`       | `ErrorLogger.persist` (from `Log_Event__e`)             | `Class__c`, `Method__c`, `Message__c` (counts, examples, job id), `Severity__c`, `Stack_Trace__c`, `Record_Id__c`, `User__c` |
| `Integration_Log__c` | `ErpClient` (outbound), `ErpShipmentResource` (inbound) | Direction, endpoint, request, response, status code, attempt, part order                                                     |

## 10.3 Where each component reports errors

| Component                    | Failure                                            | Handling                                           |
| ---------------------------- | -------------------------------------------------- | -------------------------------------------------- |
| `ClaimNotificationService`   | Email send / notification failures, daily limit    | Logged once per kind; claim save succeeds          |
| `ClaimSharingService`        | Share insert fails; event publish returns an error | Logged; nightly batch repairs                      |
| `ClaimSlaEscalationBatch`    | Flag update or notification fails                  | Partial success; flag kept; logged once per kind   |
| `PartOrderSubmitQueueable`   | ERP errors                                         | Retry or Failed status; Integration Log; finalizer |
| `ErpShipmentResource`        | Bad, unknown or out-of-order requests              | 400 / 404 / 409 with a message; logged             |
| `DispatchConsoleController`  | Rule violations, ERP errors                        | `AuraHandledException`; stock calls logged         |
| `ProductDefectBatch`         | Alert DML or publish fails                         | Logged                                             |
| `ClaimReassignmentQueueable` | Chain depth reached                                | Logged and stopped                                 |

## 10.4 Monitoring

Admins check the Error Log and Integration Log tabs, Part Orders in Failed or Pending status, and Setup → Apex Jobs
for batch results. See the [operations runbook](15-operations-runbook.md).

---

[← Asynchronous processing](09-async-and-scheduling.md) · [All sections](README.md) ·
[Reporting and analytics →](11-reporting.md)
