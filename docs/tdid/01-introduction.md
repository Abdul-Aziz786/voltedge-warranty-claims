# 1. Introduction

## 1.1 Purpose

This document describes how the VoltEdge Warranty Claims system is designed and built on Salesforce: the data model,
security, automation, code, user interfaces, integrations, operations and deployment. A developer or administrator
can use it to understand, run, change or extend the system without reading all the source first.

## 1.2 Business context

VoltEdge Appliances (fictional) sells washers, air conditioners and refrigerators with a warranty, and pays
independent service centers to repair them. Before this system, the business had four problems:

| Problem                                                            | Impact                            |
| ------------------------------------------------------------------ | --------------------------------- |
| Invalid repairs paid: expired warranties, duplicates, fake serials | ~8% of the warranty budget leaked |
| Repair deadlines missed, unnoticed until the customer complained   | Churn, bad reviews                |
| Technicians sent without the right parts                           | Second visits, double labour      |
| Defective manufacturing batches spotted months late                | Larger recalls                    |

Business case and the choice of Salesforce: [Why this application](../features/00-why-this-application.md).

## 1.3 Scope

**In scope**

| Area            | Capability                                                                            |
| --------------- | ------------------------------------------------------------------------------------- |
| Claim intake    | Customer portal and internal entry; automatic warranty eligibility                    |
| Routing and SLA | Assignment by postal code and capacity; deadline by priority; hourly escalation       |
| Dispatch        | Work orders; Dispatch Console with technician matching and live ERP stock             |
| Parts           | Part orders sent to the ERP with retries; shipment updates pushed back                |
| Partner portal  | Service centers see their claims and work orders, record parts, submit reimbursements |
| Reimbursement   | Auto-approval under a limit; two-step approval above it                               |
| Paid repair     | Quotes on rejected claims, accepted or declined by the customer in the portal         |
| Notifications   | Customer emails; partner and escalation bell notifications; escalation email digest   |
| Quality         | Nightly failure-rate check per model and batch; quality alerts and events             |
| Analytics       | Operations reports and dashboard                                                      |
| Platform        | Logging, CI on fresh scratch orgs, demo org with a read-only user                     |

**Out of scope**

- Real ERP (a Supabase mock stands in), payment processing (Paid is set by hand), field scheduling optimisation,
  customer self-registration, multi-currency, multiple languages, mobile app customisation.

## 1.4 Audience

| Reader                 | Most relevant sections                       |
| ---------------------- | -------------------------------------------- |
| Developers             | 3, 5, 6, 7, 8, 9, 10, 13                     |
| Administrators         | 3, 4, 5, 11, 14, 15                          |
| Architects / reviewers | 2, 3, 4, 8, 12, 16                           |
| Testers                | 5, 13, [usage scenarios](../usage/README.md) |

## 1.5 Assumptions

1. Customers are individuals (Person Accounts). Business customers are out of scope.
2. One postal code can be covered by several service centers, and a center's capacity is a number of open claims.
3. SLA deadlines are in calendar hours.
4. Each claim needs one repair visit at a time. A new work order is created only when the claim has no open one.
5. The ERP is the system of record for stock and orders. Salesforce never stores stock levels.
6. One reimbursement per work order, and one work order per claim, for cost reporting.
7. Salesforce Field Service is not licensed. Dispatch is custom.

## 1.6 References

| Document                              | Content                                                  |
| ------------------------------------- | -------------------------------------------------------- |
| [ROADMAP.md](../../ROADMAP.md)        | Phases and delivery status                               |
| [decisions.md](../decisions.md)       | Dated design decisions, gotchas and live checks          |
| [data-model.md](../data-model.md)     | Original data model draft and its key decisions          |
| [features/](../features/README.md)    | Feature-by-feature implementation, alternatives, reasons |
| [usage/](../usage/README.md)          | End-to-end scenarios                                     |
| [user-stories.md](../user-stories.md) | Personas, stories, acceptance criteria                   |
| [stories.md](../stories.md)           | Interview write-ups of the hardest bugs                  |

---

[All sections](README.md) · [Solution architecture →](02-solution-architecture.md)
