# Why this application

## The business problem

VoltEdge Appliances (fictional) sells air conditioners, refrigerators and washing machines with a warranty. Repairs
are done by independent service centers, which VoltEdge pays. Before this app, claims came in by phone and email and
were tracked in spreadsheets. That caused four expensive problems:

| Problem                                                                 | What it cost                                           |
| ----------------------------------------------------------------------- | ------------------------------------------------------ |
| Invalid repairs were paid: expired warranties, duplicates, fake serials | About 8% of the warranty budget leaked                 |
| Repair deadlines were missed, and nobody knew until the customer called | Churn and bad reviews                                  |
| Technicians arrived without the parts they needed                       | A second visit and double labour cost for every repair |
| Defective manufacturing batches were spotted months late                | Recalls that grew with every unit sold                 |

Each problem has a clear owner and a measurable cost: finance (leakage), service operations (SLA), service centers
(parts), and quality (defects). One system that all of them share fixes the root cause: today, each team only sees
its own part of a claim.

## What the application changes

| Before                                       | After                                                                                                                                                                                                                                                                                   |
| -------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| An agent checks warranty by hand, if at all  | Every claim is checked the moment it's raised, with the same rules for everyone ([§5](05-warranty-eligibility-engine.md))                                                                                                                                                               |
| A coordinator picks a center by phone        | Routed by postal code and free capacity, with a deadline set at approval ([§6](06-claim-assignment-and-sla-due-date.md))                                                                                                                                                                |
| Breaches discovered from complaints          | Escalated hourly, before the customer has to chase ([§8](08-sla-escalation.md))                                                                                                                                                                                                         |
| Parts availability unknown until the visit   | Live ERP stock in the dispatch screen, orders placed and tracked automatically ([[§9](09-work-orders-and-the-dispatch-console.md)](09-work-orders-and-the-dispatch-console.md)–[[§11](11-erp-integration-shipment-updates-inbound.md)](11-erp-integration-shipment-updates-inbound.md)) |
| Customers phone for status                   | Self-service portal: register, claim, track, accept quotes ([§12](12-customer-portal.md), [§15](15-paid-repair-quotes.md))                                                                                                                                                              |
| Centers email invoices; finance re-keys them | Partners bill in their portal; small amounts auto-approve, the rest go to approval ([§14](14-reimbursements-and-approvals.md))                                                                                                                                                          |
| Defects found from recall-sized patterns     | Failure rate per batch checked every night, alerts raised early ([§17](17-defect-detection.md))                                                                                                                                                                                         |
| No shared numbers                            | One dashboard for SLA compliance, center performance, failing models and cost ([§18](18-reports-and-dashboard.md))                                                                                                                                                                      |

## Why build it on Salesforce

**Other options.**

- **Keep spreadsheets and email**, and add staff.
- **A custom web app** (for example React + Node + Postgres).
- **Off-the-shelf warranty software** (a dedicated claims product).
- **Salesforce Field Service** with Case and Entitlements, mostly configured.

**Why this one.**

- **Three audiences in one system**: internal staff, customers and partner companies. Salesforce gives internal users,
  Experience Cloud portals and record-level sharing on the same data. A custom app would have to build login, roles,
  row-level security and two portals from scratch.
- **The hard parts are platform features**: approval processes, sharing, reports and dashboards, mobile
  notifications, email templates, audit history. Building them by hand is most of the cost of a custom app.
- **Spreadsheets** don't scale and can't enforce rules. The leakage happens precisely because checks depend on
  someone remembering to do them.
- **Off-the-shelf warranty software** would be one more silo, alongside the CRM, the partner channel and the ERP.
  VoltEdge's rules (duplicate window, excluded faults, capacity routing) would be bent to fit the product.
- **Field Service** is the right answer at large scale. It needs extra licences, though, and its scheduling is more
  than a network of independent repair shops needs. Building on core Salesforce keeps the rules visible and testable,
  and it's the right size for this business.
- **The ERP stays the system of record** for stock and orders. Salesforce integrates with it rather than duplicating
  it ([§10](10-erp-integration-stock-and-part-orders-outbound.md), [§11](11-erp-integration-shipment-updates-inbound.md)).

## Why it's a good portfolio project

The same business case exercises almost every skill a Salesforce developer is asked about:

- **Data modelling**: standard objects versus custom, master-detail versus lookup, Person Accounts.
- **Apex**: a trigger framework, bulk-safe services with fixed query counts, Queueables, Batch Apex, Schedulable,
  and Apex REST.
- **Security**: Private sharing defaults, Apex managed sharing, sharing sets, user mode versus system mode, and
  least-privilege integration users.
- **Integration**: Named and External Credentials, retries with idempotency, an inbound endpoint, and the outbox
  pattern.
- **LWC**: Lightning Message Service, the streaming API, and Jest tests.
- **Declarative**: Flows, an approval process, validation rules, reports and dashboards, Experience Cloud.
- **Delivery**: tests that prove bulk behaviour, static analysis, and CI on a fresh scratch org.

Every choice in the feature pages is made for the business above, not for the technology. Where the platform
already solves something, it's used. Code is written where the business rule needs it.

---

[All features](README.md) · [Data model →](01-data-model.md)
