# 12. Non-functional design

## 12.1 Performance and governor limits

- Every trigger path is bulk-safe and tested with 200 records. The claim insert path uses a fixed 11 SOQL queries
  for 200 claims, asserted in tests ([6.3](06-apex-design.md#63-governor-limit-budgets)).
- Eligibility, SLA and assignment run before save and write onto the records: no extra DML or recursion.
- Callouts never run in the user's save: part orders go through a Queueable. The only synchronous callout is the
  stock check, started by the user on purpose (20-second timeout).
- Emails: one `sendEmail` call per transaction (limit 10). Custom Metadata is read with `getAll()`, no SOQL.

## 12.2 Scalability and large data volumes

| Concern                     | Design                                                                                                                                                                           |
| --------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Large tables (Asset, Claim) | Trigger queries filter on Ids and lookups (indexed). Batches use QueryLocators (up to 50M rows)                                                                                  |
| SLA batch filter            | `SLA_Due__c` + status. A custom index on `SLA_Due__c` is worth requesting at real volume                                                                                         |
| Defect batch                | Reads every asset with a batch number by design, once a night; state kept in memory, written in `finish()`                                                                       |
| Sharing                     | One share row per claim to a role group (not per user), so share tables grow with claims, not staff                                                                              |
| Ownership skew              | Person Accounts (no single "customers" account). Portal claims owned by the `Claim_Intake` queue: a very large queue-owned volume would need distributing across queues or users |
| Portal users                | High-volume Customer Community licences scale to large customer numbers (sharing sets, no roles)                                                                                 |
| Async limits                | Part orders 50 per run, chained; reassignment chunked with a depth cap                                                                                                           |

Not load-tested beyond the 200-record tests.

## 12.3 Security

Summarised in the [security model](04-security-model.md): private sharing defaults, permission sets per persona,
user mode by default with documented exceptions, guest lockdown enforced by a test, secrets only in credentials,
least-privilege integration user, JWT for CI.

## 12.4 Availability and resilience

| Scenario                          | Behaviour                                                                                |
| --------------------------------- | ---------------------------------------------------------------------------------------- |
| ERP unavailable                   | Orders retried (2/4/8 min); stock check shows an error; claims and dispatch keep working |
| Salesforce unavailable to the ERP | Shipment updates wait in the outbox; retried every 5 minutes                             |
| Duplicate or reordered messages   | Idempotent order reference; forward-only shipment status                                 |
| Notification failures             | Claim save unaffected; logged                                                            |
| Sharing gaps                      | Repaired nightly                                                                         |

## 12.5 Maintainability

- Business values in Custom Metadata, changeable without a deploy.
- One handler per object, small services with focused tests, 93% coverage.
- Code Analyzer (Recommended rules) at zero violations, enforced in CI.
- Design decisions recorded with dates in `docs/decisions.md`.

## 12.6 Accessibility and localisation

- LWCs use base Lightning components (keyboard and screen-reader support built in) and custom labels for all text.
- Single language (English) and currency; dates and times follow the user's locale.

---

[← Reporting](11-reporting.md) · [All sections](README.md) · [Testing strategy →](13-testing-strategy.md)
