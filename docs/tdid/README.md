# VoltEdge Warranty Claims — Technical Design & Implementation Document (TDID)

## Document control

| Item              | Value                                                           |
| ----------------- | --------------------------------------------------------------- |
| System            | VoltEdge Warranty Claims & Service Operations (Salesforce)      |
| Version           | 1.0                                                             |
| Date              | 2026-12-07                                                      |
| Status            | Reflects the code on `main` (all roadmap phases 0–11 delivered) |
| Salesforce API    | 67.0 (`sfdx-project.json`)                                      |
| Source repository | https://github.com/Abdul-Aziz786/voltedge-warranty-claims       |
| Owner             | Abdul Aziz                                                      |

The data dictionary, permission matrix, sharing defaults, validation rules and settings tables are generated from
the metadata in `force-app/main/default`, so they match the deployed system.

## Sections

1. [Introduction](01-introduction.md): purpose, scope, audience, assumptions, references
2. [Solution architecture](02-solution-architecture.md): components, orgs, licences, design principles
3. [Data model](03-data-model.md): ERD, objects, relationships, data dictionary, custom metadata, platform events
4. [Security model](04-security-model.md): sharing, roles, queues, Apex sharing, permission sets, system-mode exceptions
5. [Automation design](05-automation-design.md): triggers and order of execution, claim lifecycle, flows, approvals, validation
6. [Apex design](06-apex-design.md): class catalogue, patterns, governor-limit budgets
7. [User interface design](07-ui-design.md): Lightning app, Dispatch Console, Experience Cloud portals, LWCs
8. [Integration design](08-integration-design.md): ERP interfaces, contracts, authentication, retries, idempotency
9. [Asynchronous processing and scheduling](09-async-and-scheduling.md): batches, queueables, schedules
10. [Error handling and logging](10-error-handling-and-logging.md)
11. [Reporting and analytics](11-reporting.md)
12. [Non-functional design](12-non-functional.md): performance, scalability, security, availability
13. [Testing strategy](13-testing-strategy.md)
14. [Deployment and environments](14-deployment-and-environments.md): orgs, CI/CD, deployment steps, post-deploy setup
15. [Operations runbook](15-operations-runbook.md)
16. [Known limitations, risks and future work](16-limitations-and-future-work.md)

## Glossary

| Term                    | Meaning                                                                                 |
| ----------------------- | --------------------------------------------------------------------------------------- |
| Claim                   | A customer's warranty or paid repair request for one appliance (`Claim__c`)             |
| Service center          | An independent repair company, a business Account with record type Service Center       |
| Partner user            | A service center employee logged in to the partner portal (Partner Community licence)   |
| Work order              | One repair visit for a claim (`Work_Order__c`)                                          |
| SLA                     | The repair deadline, `SLA_Due__c`, set at approval from the claim's priority            |
| ERP                     | VoltEdge's stock and order system, mocked with Supabase (Postgres + Edge Functions)     |
| Order reference         | `Order_Ref__c`, the idempotency key shared by Salesforce and the ERP for one part order |
| Row cause               | The reason stored on an Apex managed share row (`Service_Center__c`)                    |
| CMDT                    | Custom Metadata Type (`Warranty_Rule__mdt`, `SLA_Setting__mdt`, `App_Setting__mdt`)     |
| User mode / system mode | Whether Apex enforces the running user's object, field and record access                |
| High-volume portal user | Customer Community licence user: no role, record access through sharing sets            |

## Related documents

- [Feature guide](../features/README.md): each feature, its alternatives and why it was chosen
- [Day-to-day usage](../usage/README.md): real scenarios, step by step
- [User stories](../user-stories.md), [data model notes](../data-model.md), [decision log](../decisions.md)
