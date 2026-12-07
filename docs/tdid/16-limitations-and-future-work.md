# 16. Known limitations, risks and future work

## 16.1 Known limitations

| Limitation                                                                       | Impact                                                  | Possible change                                               |
| -------------------------------------------------------------------------------- | ------------------------------------------------------- | ------------------------------------------------------------- |
| SLA deadlines in calendar hours                                                  | Weekends and nights count                               | `BusinessHours.add()` in `ClaimSlaService` (one line)         |
| Region → warehouse map fixed in code (`PartOrderTriggerHandler`)                 | A new warehouse needs a deploy                          | Move to Custom Metadata                                       |
| Claim status after Assigned (In Repair, Resolved, Closed) is manual              | Status can lag the work order                           | Drive claim status from work order status                     |
| A Failed part order can't be re-sent; orders are sent only on insert             | A new order must be created after an outage             | "Retry" action that resets status to Pending and re-enqueues  |
| A center leaving only moves Assigned claims                                      | In Repair claims stay with the departing center         | Manual handling, or a policy for in-flight repairs            |
| One work order at a time per claim; one reimbursement per work order (reporting) | Multi-visit repairs need manual handling                | Allow multiple, roll costs up to the claim                    |
| No purge of `Error_Log__c` / `Integration_Log__c`                                | Storage grows                                           | Scheduled purge batch with a retention setting                |
| `Quality_Alert_Raised__e` has no subscriber in the org                           | Alerts are only seen on the dashboard                   | Notification or Flow subscriber                               |
| No permission set gives the quality team object access                           | Quality users rely on the sharing rule plus admin setup | Add a `VoltEdge_Quality` permission set                       |
| Experience bundles need template routes in Developer Edition orgs                | Demo deploy uses a non-source copy                      | Keep the extra routes in source if more DE orgs are needed    |
| Not load-tested beyond 200-record tests                                          | Unknown behaviour at very high volume                   | Load test in a full sandbox; request an index on `SLA_Due__c` |

## 16.2 Risks

| Risk                                   | Likelihood      | Mitigation in place                                                          |
| -------------------------------------- | --------------- | ---------------------------------------------------------------------------- |
| ERP outage                             | Medium          | Retries with backoff; outbox for inbound; errors logged                      |
| Credential leak                        | Low             | Secrets only in credentials and Vault; least-privilege integration user; RLS |
| Over-sharing to partners or customers  | Low             | Private defaults; tests for each sharing path; guest lockdown test           |
| Governor limits at volume              | Low             | Fixed query budgets asserted; async processing; aggregate logging            |
| Queue ownership skew on `Claim_Intake` | Medium at scale | Distribute portal claims across several queues or users if volume grows      |
| Paying for duplicate repairs           | Low             | System-mode duplicate check, proven by test                                  |

## 16.3 Future work

1. Automate claim status from work order progress.
2. Business-hours SLAs and a configurable warehouse map.
3. Retry action for failed part orders.
4. Log retention batch.
5. Quality team permission set and an automatic response to `Quality_Alert_Raised__e`.
6. Consider Salesforce Field Service if dispatch volume and scheduling needs grow.

---

[← Operations runbook](15-operations-runbook.md) · [All sections](README.md)
