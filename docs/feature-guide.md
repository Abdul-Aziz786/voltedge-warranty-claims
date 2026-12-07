# VoltEdge Warranty Claims — feature guide

The whole app, one feature at a time. For each feature:

- **What it does**: the business behaviour.
- **How it's built**: the components and the important implementation details.
- **Other options**: realistic alternatives on the Salesforce platform.
- **Why this one**: the reason for the choice, and the trade-off accepted.

Related docs: [user stories](user-stories.md), [data model](data-model.md), [decision log](decisions.md) (with dates
and live checks), [interview stories](stories.md).

## Why this application

### The business problem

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

### What the application changes

| Before                                       | After                                                                                    |
| -------------------------------------------- | ---------------------------------------------------------------------------------------- |
| An agent checks warranty by hand, if at all  | Every claim is checked the moment it's raised, with the same rules for everyone (§5)     |
| A coordinator picks a center by phone        | Routed by postal code and free capacity, with a deadline set at approval (§6)            |
| Breaches discovered from complaints          | Escalated hourly, before the customer has to chase (§8)                                  |
| Parts availability unknown until the visit   | Live ERP stock in the dispatch screen, orders placed and tracked automatically (§9–§11)  |
| Customers phone for status                   | Self-service portal: register, claim, track, accept quotes (§12, §15)                    |
| Centers email invoices; finance re-keys them | Partners bill in their portal; small amounts auto-approve, the rest go to approval (§14) |
| Defects found from recall-sized patterns     | Failure rate per batch checked every night, alerts raised early (§17)                    |
| No shared numbers                            | One dashboard for SLA compliance, center performance, failing models and cost (§18)      |

### Why build it on Salesforce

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
  it (§10, §11).

### Why it's a good portfolio project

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

Every choice in the sections below is made for the business above, not for the technology. Where the platform
already solves something, it's used. Code is written where the business rule needs it.

## Contents

0. [Why this application](#why-this-application)
1. [Data model](#1-data-model)
2. [Trigger framework](#2-trigger-framework)
3. [Error logging](#3-error-logging)
4. [Appliance registration and warranty dates](#4-appliance-registration-and-warranty-dates)
5. [Warranty eligibility engine](#5-warranty-eligibility-engine)
6. [Claim assignment and SLA due date](#6-claim-assignment-and-sla-due-date)
7. [Reassignment when a center leaves](#7-reassignment-when-a-center-leaves)
8. [SLA escalation](#8-sla-escalation)
9. [Work orders and the dispatch console](#9-work-orders-and-the-dispatch-console)
10. [ERP integration: stock and part orders (outbound)](#10-erp-integration-stock-and-part-orders-outbound)
11. [ERP integration: shipment updates (inbound)](#11-erp-integration-shipment-updates-inbound)
12. [Customer portal](#12-customer-portal)
13. [Partner portal and claim sharing](#13-partner-portal-and-claim-sharing)
14. [Reimbursements and approvals](#14-reimbursements-and-approvals)
15. [Paid repair quotes](#15-paid-repair-quotes)
16. [Notifications](#16-notifications)
17. [Defect detection](#17-defect-detection)
18. [Reports and dashboard](#18-reports-and-dashboard)
19. [Security and access model](#19-security-and-access-model)
20. [Quality: tests, static analysis, CI](#20-quality-tests-static-analysis-ci)

---

## 1. Data model

**What it does.** Stores customers, appliances, claims, repair visits, parts, part orders, reimbursements, service
areas and quality alerts.

**How it's built.**

- Standard objects:
  - Person Account for customers.
  - Business Account (record type Service Center) for repair centers.
  - Contact (record type Technician) for technicians.
  - Product2 for appliance models.
  - Asset for one physical unit.
- Custom objects: `Claim__c`, `Work_Order__c`, `Part__c`, `Work_Order_Part__c` (junction), `Part_Order__c`,
  `Reimbursement__c`, `Service_Area__c`, `Quality_Alert__c`, `Error_Log__c`, `Integration_Log__c`.
- `Work_Order__c` is master-detail to the claim. `Reimbursement__c` is a lookup.
- `Serial_Key__c` and `Order_Ref__c` are unique External Ids.
- Rules live in Custom Metadata: `Warranty_Rule__mdt`, `SLA_Setting__mdt`, `App_Setting__mdt`.

**Other options.**

- Use **Case** for claims, with **Entitlements and Milestones** for warranty and SLA.
- Use one shared "customers" Account with a Contact per customer.
- Use a custom `Registered_Product__c` object instead of Asset.
- Keep rules in custom settings or hard-coded constants.

**Why this one.**

- **Custom Claim over Case**: Apex managed sharing with a custom row cause only exists on custom objects. On Case,
  only Manual shares are available, and Salesforce deletes those when the owner changes. That is fragile for partner
  access, which is central here.
- **Person Accounts**: one bucket account holding thousands of contacts causes ownership and data skew, and makes
  per-customer sharing awkward.
- **Asset**: it's the platform's own "installed product". Reports, portals and related lists already understand it.
- **Master-detail for work orders**: cascade delete, roll-ups and inherited sharing.
  **Lookup for reimbursements**: the record must be owned by the partner who submits it, which approval routing needs.
- **Custom Metadata**: deployable with the code, readable without SOQL (`getAll()`), and editable by an admin
  without a deploy.
- **Trade-off**: Entitlements would give SLA timers with no code. The project builds SLA logic in Apex on purpose,
  as a skills showcase. For a real client, Entitlements are worth reconsidering.

## 2. Trigger framework

**What it does.** Gives every object one trigger and one handler class, with a loop guard and a way to switch
automation off for data loads.

**How it's built.**

- `TriggerHandler` is a virtual base class. Each trigger is one line (`new XTriggerHandler().run()`).
- The handler overrides only the events it needs (`beforeInsert`, `afterUpdate`, …), dispatched on
  `Trigger.operationType`.
- **Re-entry guard**: while a handler runs, DML it causes on the same object doesn't re-run it.
- **Bypass** two ways:
  - per handler in code: `TriggerHandler.bypass('ClaimTriggerHandler')`;
  - for everything via the `Bypass_Triggers` custom permission, granted only by the `VoltEdge_Data_Load`
    permission set.

**Other options.**

- Logic directly in triggers.
- Several triggers per object.
- An open-source framework (Kevin O'Hara's trigger handler, fflib Domain layer).
- Record-triggered Flows only.

**Why this one.**

- One trigger per object makes execution order predictable. Handlers are unit-testable, and the bypass is essential
  for migrations.
- A small in-house class has no dependency and shows the pattern clearly. fflib is powerful but heavy for an app
  this size.
- **Trade-off**: the re-entry guard is per handler, not per record. If a handler updates _other_ records of the same
  object, those don't get handler logic in that pass. Accepted, with a note to switch to a per-record guard if a real
  case appears.

## 3. Error logging

**What it does.** Records errors from any code path in `Error_Log__c`, even when the failing transaction rolls back.

**How it's built.**

- `ErrorLogger` publishes a `Log_Event__e` platform event with **Publish Immediately**. `LogEventTrigger` inserts
  the `Error_Log__c` rows in a separate transaction.
- It never throws. Past the Publish Immediately limit (150 per transaction), it writes to the debug log instead.
- Callers that may fail in bulk (notifications, the SLA batch) log **once per kind of failure**, with a count and up
  to 5 examples.
- `AsyncFailureFinalizer` is attached to queueables, so an uncaught exception (for example a governor limit) still
  leaves a log with the job id.

**Other options.**

- Insert `Error_Log__c` directly.
- Only `System.debug`.
- An external logging tool (for example Nebula Logger, or Splunk via callout).

**Why this one.**

- A direct insert is rolled back with the transaction that failed, so you lose the log exactly when you need it.
  Publish Immediately events survive the rollback (proven by `ErrorLoggerTest.log_transactionRolledBack_logStillSaved`).
- Debug logs aren't kept and aren't visible to admins.
- Nebula Logger uses the same idea and does much more. Writing a small version shows understanding of the
  mechanism.
- **Lesson built in**: logging one event per failed record hit "Too many Publish Immediate DML: 151" at 200
  records. Hence aggregate logging and the limit guard.

## 4. Appliance registration and warranty dates

**What it does.** A customer registers an appliance by serial number. Its warranty end date is calculated
automatically.

**How it's built.**

- `registerAppliance` LWC uses `lightning-record-edit-form`: Lightning Data Service, no Apex. The account comes from
  the logged-in user.
- `AssetWarrantyService` runs in before insert and before update:
  - Copies `SerialNumber` into `Serial_Key__c`, which is unique (the standard field can't be marked unique).
  - Sets `Warranty_End_Date__c` = purchase date + the months from `Warranty_Rule__mdt` for the product family.
  - On insert, fills it only when blank, so an extended warranty sold at purchase is kept.
  - On update, recalculates it only when the purchase date or product changes, so manual extensions survive
    unrelated edits.

**Other options.**

- A formula field for the warranty end date.
- A before-save Flow.
- A custom Apex controller for the form.

**Why this one.**

- A formula can't be overridden for extended warranties, and it isn't a stored value that indexes or filters well.
- A before-save Flow could set the date, but uniqueness and "only when these fields change" are cleaner and easier
  to bulk-test in Apex.
- LDS forms give field-level security, validation and layout for free. Custom Apex would only add code to secure.

## 5. Warranty eligibility engine

**What it does.** Decides every new claim instantly: **Approved**, **Needs Review** or **Rejected** (with a reason).
This stops paying for out-of-warranty, duplicate and fake-serial repairs.

**How it's built.**

- `ClaimEligibilityService`, called by `ClaimTriggerHandler` in **before insert**. The decision is written onto the
  records being inserted, so no extra DML.
- Fixed rule order:
  1. Invalid Serial (no serial, or the asset isn't the customer's) → Rejected
  2. No warranty rule for the product family → Needs Review
  3. Duplicate (a non-rejected claim on the same asset within the rule's window, including another claim in the same
     insert) → Rejected
  4. Warranty end unknown → Needs Review
  5. Out of Warranty → Rejected (paid repair possible)
  6. Excluded Fault → Rejected
  7. Fault "Other" → Needs Review
- The asset and duplicate queries use **`WITH SYSTEM_MODE`**.
- 2 SOQL queries regardless of batch size, asserted in a 200-record test.

**Other options.**

- A record-triggered Flow with decision elements.
- Validation rules.
- An after-insert process that updates the claims.
- Einstein / Business Rules Engine (decision tables).

**Why this one.**

- **Before insert** is the cheapest point: no second DML, no recursion, and the claim is born with its outcome.
- **System mode is a security decision.** Claims are Private. A customer or agent running in user mode can't see
  someone else's earlier claim on the same unit, so a user-mode duplicate check would pass, and the same repair would
  be paid twice. Proven by `evaluate_agentCannotSeeExistingClaim_stillDetectsDuplicate`.
- **Order matters**: a fraudulent or duplicate claim must be labelled as such even if it's also expired. That's easy
  to guarantee and test in Apex, harder to keep readable in a large Flow.
- Validation rules can only block a save. They can't set a status, and they can't look at other claims.
- Decision tables would suit a much larger rule set. Here the _data_ that changes (warranty months, excluded faults,
  duplicate window) is in Custom Metadata, and the _logic_ is code with tests.

## 6. Claim assignment and SLA due date

**What it does.** Sends each approved claim to a service center that covers the customer's postal code and has
capacity, and sets a repair deadline based on priority.

**How it's built.**

- `ClaimAssignmentService`:
  - `Service_Area__c` maps postal codes to centers. One postal code can have several centers.
  - Among candidates, it picks the **lowest load ratio** (open claims ÷ `Max_Open_Work_Orders__c`). On a tie, the
    larger center wins.
  - Load comes from one aggregate query, then is counted in memory, so a 200-claim insert spreads correctly across
    centers.
  - No center available → the claim stays Approved and unassigned. The save doesn't fail.
- `ClaimSlaService`:
  - `SLA_Due__c` = approval time + hours from `SLA_Setting__mdt` for the priority (calendar hours).
  - Never moved once set, so reassignment doesn't reset the promise to the customer.

**Other options.**

- Omni-Channel routing.
- Assignment rules (Case only) or queues per region.
- Round-robin.
- Entitlement milestones for the SLA.
- `BusinessHours.add()` for working-hours SLAs.

**Why this one.**

- Assignment rules don't exist for custom objects.
- Omni-Channel routes work to _agents_ by availability. Here the target is a _partner company_ chosen by geography
  and capacity, which is a data rule.
- Load-ratio balancing is fairer than round-robin when centers differ in size.
- In-memory counting is what makes bulk inserts correct. Counting per record would overfill the first center.
- **Shortcut documented**: calendar hours. `BusinessHours.add()` is a one-line change if the business defines working
  hours.

## 7. Reassignment when a center leaves

**What it does.** When a center is marked inactive (`Active_Partner__c` false), its not-yet-started claims are moved
to other centers.

**How it's built.**

- `AccountTriggerHandler` detects the change and enqueues `ClaimReassignmentQueueable`.
- The queueable works in chunks and chains itself, up to a maximum depth of 50, then logs and stops.
- Only "Assigned" claims move. "In Repair" stays put.
- The queueable only puts claims back to Approved. The claim trigger then routes them with the normal assignment
  logic.

**Other options.**

- Reassign synchronously in the Account trigger.
- A Batch Apex job.
- A scheduled cleanup.

**Why this one.**

- A center can hold hundreds of claims. That's too much work for the admin's single save, and it risks governor
  limits.
- A Queueable starts immediately and can chain, which is lighter than a batch for a one-off burst.
- **Bug found by tests**: the queueable first routed claims itself, then the trigger routed them again in the same
  update, using stale capacity. The center got overfilled. The fix: one routing path only, in the trigger.

## 8. SLA escalation

**What it does.** Every hour, finds claims past their deadline, flags them, and alerts the right people before the
customer complains.

**How it's built.**

- `ClaimSlaEscalationBatch` (Batch Apex plus Schedulable), hourly.
- Flags `Escalated__c` using partial-success DML.
- Sends a **custom notification** (bell and mobile) to the owner and the Service Escalations group.
- Sends one **email digest per escalation inbox per chunk**. The inbox comes from
  `SLA_Setting__mdt.Escalation_Email__c` for the priority.
- A failed notification is logged and never undoes the flag.

**Other options.**

- A scheduled-path record-triggered Flow ("X hours after SLA due").
- Entitlement milestone actions.
- Time-based workflow (retired).

**Why this one.**

- Scheduled paths queue one interview per record. If the due date changes, they have to be re-evaluated, and at
  volume they're hard to monitor.
- A batch reads all breached claims in one pass, groups emails into digests instead of one per claim, and is easy
  to test and re-run.
- **Trade-off**: up to an hour's delay. That's acceptable for SLA windows measured in hours or days.

## 9. Work orders and the dispatch console

**What it does.** Each assigned claim gets a work order. Service managers use one screen to see the queue, pick a
skilled technician with free capacity, and check part stock. The screen updates live when someone else makes a
change.

**How it's built.**

- `WorkOrderService` runs from the claim trigger after save. A claim that becomes Assigned gets one Unassigned work
  order.
  - It runs in system mode, because the person editing the claim may not own work orders.
  - If the claim moves to another center, its open work orders lose the technician.
- **Dispatch console**: a container LWC (`dispatchConsole`) with three panels: `dispatchWorkOrderList`,
  `dispatchTechnicianPanel`, `dispatchPartsPanel`.
  - The panels communicate through **Lightning Message Service** (`DispatchSelection` channel), so none of them
    knows about the others.
  - Live updates: `WorkOrderTrigger` publishes `Work_Order_Update__e` with **Publish After Commit**. The console
    subscribes with `lightning/empApi`. If streaming fails, a banner says live updates are off.
- `DispatchConsoleController.assignTechnician` enforces the rules on the server:
  - `SELECT … FOR UPDATE` on the work order, so two dispatchers can't both win.
  - The work order must still be Unassigned. The technician must be active, from the claim's center, skilled for
    the product family, and below `Max_Daily_Jobs__c`.
  - Readable errors come back as `AuraHandledException`.
- User mode everywhere (`WITH USER_MODE`, `update as user`), except the technician load count, which must include
  work orders the manager can't see.
- `Work_Order_Part__c` copies the part's price when a line is added. The work order's parts cost is a roll-up of
  those lines.

**Other options.**

- Salesforce Field Service: Dispatcher Console, scheduling optimisation.
- Standard list views and record pages.
- A single large LWC.
- Polling instead of streaming.
- A cross-object formula for the line cost.

**Why this one.**

- Field Service is the real-world answer at scale, but it needs extra licences, and it hides the logic this project
  wants to show.
- List views can't enforce "skilled, same center, under daily capacity" or prevent double assignment.
- Separate panels with LMS can be tested and reused on their own. One big component would be harder to change.
- Platform events with Publish After Commit mean no event for a rolled-back save. Polling would waste API calls and
  still lag.
- **Server-side checks with a row lock**: the UI can be bypassed, and two people can click at the same moment.
- **Copied price**: roll-ups can't sum cross-object formulas, and a copy freezes the price at the time of repair,
  which is what accounting needs.

## 10. ERP integration: stock and part orders (outbound)

**What it does.** The dispatcher checks live stock for a part across warehouses. Part orders are sent to the ERP,
which reserves stock or backorders it.

**How it's built.**

- **ERP mock**: Supabase (Postgres) with tables for parts, stock, orders and shipments.
  - `place_part_order` is a Postgres function, so "lock the stock row → check for an existing order → reserve →
    insert" is one atomic transaction.
  - `order_ref` is UNIQUE.
  - `reserved <= on_hand` is a CHECK constraint.
  - RLS is on with zero policies, so the public key can read nothing.
- **Salesforce side**:
  - `ErpClient` calls through the `Supabase_ERP` **Named Credential**. The secret lives in an **External
    Credential**, typed into Setup, never in source.
  - A `Part_Order__c` gets its `Order_Ref__c` (the idempotency key), Pending status and warehouse in before insert
    (`PartOrderTriggerHandler`).
  - After insert, it's sent asynchronously by `PartOrderSubmitQueueable`, 50 orders per run, chaining for the rest.
  - **Retries**: timeout, 408, 429 and 5xx retry with backoff of 2, 4 and 8 minutes (delayed Queueable), up to
    `App_Setting__mdt.Max_Callout_Retries__c`. Other 4xx fail at once.
  - Every call is recorded in `Integration_Log__c`. The logs are held in memory and inserted after the last callout.
- The stock check is a direct, non-cached `@AuraEnabled` call from the parts panel.

**Other options.**

- Call the ERP synchronously from the trigger or the UI.
- `@future` methods.
- Platform events plus an external subscriber.
- MuleSoft or another middleware.
- External Objects (Salesforce Connect) for stock.
- Endpoint and key in Custom Settings or code.

**Why this one.**

- Callouts aren't allowed in triggers, and a slow ERP shouldn't block the user's save. Hence Queueable: it supports
  chaining, delays and job ids, and it can carry state, unlike `@future`.
- **Idempotency is enforced by the database** (UNIQUE `order_ref`), not just by code. A retry after a timeout can
  never double-order, even if the first call actually succeeded. That's what makes retries safe.
- **Atomic reservation in Postgres**: two orders for the last unit queue on the row lock. One is confirmed, the
  other backordered (tested live).
- Named plus External Credentials keep secrets out of git and let a permission set control who may call the ERP.
- MuleSoft would be the enterprise choice. It's overkill for one system and adds cost.
- Salesforce Connect would make stock look like a Salesforce object, but order placement still needs a transactional
  call.
- **Platform rule handled**: no callout after uncommitted DML, so logs are written after the callouts.

## 11. ERP integration: shipment updates (inbound)

**What it does.** When the ERP ships or delivers a part, the Salesforce part order updates within seconds, with
tracking.

**How it's built.**

- **Apex REST** endpoint `/services/apexrest/erp/shipment` (`ErpShipmentResource`):
  - Status only moves forward: Confirmed → Shipped → Delivered.
  - A repeat returns 200 "already applied", an out-of-order event 409, an unknown ref 404, a bad payload 400.
  - Every call is logged.
- **Dedicated integration user**: Salesforce Integration licence, API-only profile, and `VoltEdge_ERP_Integration`.
  It can read part orders and write shipment fields only.
- **Outbox pattern in Supabase**:
  - Each shipment row tracks `sf_synced_at`, `sf_attempts` and `sf_last_error`.
  - A database trigger calls the `sync-shipments` Edge Function on change, and pg_cron calls it every 5 minutes, so
    failures heal themselves.
  - The Edge Function logs in with OAuth client credentials.
- The secret for calling the Edge Function is generated in Postgres Vault and never appears in code or logs.

**Other options.**

- Salesforce polls the ERP on a schedule.
- The ERP writes through the standard REST API (PATCH on `Part_Order__c`).
- Platform event published by the ERP.
- A fire-and-forget webhook with no outbox.

**Why this one.**

- Push is near real time. Polling wastes API calls and adds delay.
- A **custom endpoint** keeps a narrow contract: the ERP can only report shipment status, never edit arbitrary
  fields. It also validates the order of events.
- **Idempotent and order-aware responses** make retries safe.
- The **outbox** guarantees delivery. A plain webhook loses updates whenever Salesforce is unreachable.
- A least-privilege integration user limits the damage if the credential leaks.

## 12. Customer portal

**What it does.** Customers log in to register appliances, raise claims, follow their claims, and answer paid repair
quotes.

**How it's built.**

- Experience Cloud **Aura site** "VoltEdge Customers" (Customer Service template), login only. Self-registration and
  guest access are off.
- Customer Community licence (high volume, no roles). Access comes from the **sharing set** `Customer_Own_Records`
  (Account and claims where `Customer__c` is the user's account). Asset is Controlled by Parent, because sharing sets
  can't target Asset.
- LWCs: `registerAppliance`, `raiseClaim`, `myClaims` (via `CustomerPortalController`, user mode).
- **The customer is never taken from the form**: `raiseClaim` overwrites `Customer__c` with the logged-in user's
  account, and eligibility still rejects a claim on someone else's appliance.
- Claims raised by portal users are owned by the `Claim_Intake` queue. The customer keeps access through the sharing
  set.

**Other options.**

- LWR site.
- Customer Community Plus (roles, sharing rules).
- A separate web app calling Salesforce APIs.
- Self-registration.

**Why this one.**

- **Aura** templates bring ready-made object list and record pages. Only three custom LWCs were needed. LWR is
  faster, but more of the pages would have to be built by hand.
- **High-volume licences with sharing sets** are the cheapest, most scalable option for many customers who only see
  their own records. Plus licences are pricier and need roles you don't need here.
- **Defence in depth**: never trust a client-supplied customer id.
- **Queue ownership**: a high-volume portal user can't own a record that takes Apex shares. Found by a probe test.

## 13. Partner portal and claim sharing

**What it does.** Each service center's staff log in and see only their center's claims and work orders, and get
access the moment a claim is assigned to them.

**How it's built.**

- Experience Cloud Aura site "VoltEdge Partners" (Partner Central template), Partner Community licence (with roles).
- `ClaimSharingService` (Apex managed sharing):
  - Row cause `Service_Center__c`, Edit access.
  - **One share per claim** to the `RoleAndSubordinates` group of the center's top partner role, so partner users
    added later are covered with no code.
  - On a center change, only rows with this row cause are replaced. Owner and Manual shares are never touched.
- **Portal transactions**: a share row can't be inserted inside a portal user's transaction. Those saves publish
  `Claim_Share_Request__e` after commit, and `ClaimShareRequestTrigger` shares the claims as the Automated Process
  user.
- **Nightly repair**: `ClaimShareRecalcBatch` at 3:00 compares the shares each claim has with the one it should have.
  It adds missing shares, removes wrong or stale ones, and leaves correct ones alone, so there's no churn.
- Partners see the appliance and serial through **formula fields** on the claim, without being given the customer's
  account or asset.
- Account Role Optimization is turned off, so every partner account has stable roles to share with.

**Other options.**

- Criteria-based sharing rules per center.
- Share to each partner user individually.
- Make the center the record owner.
- Territory management.
- Implicit partner sharing via account ownership only.

**Why this one.**

- **Sharing rules** need one rule per center, maintained by hand as centers join. They can't follow a lookup to a
  role group dynamically.
- **Per-user shares** multiply rows and must be rebuilt whenever staff change. One share to a role group covers the
  whole team, present and future.
- **Changing the owner** would break internal ownership, queues and reporting.
- Custom row cause shares survive owner changes, and they are easy to find and recalculate.
- **Self-healing**: the event path can fail quietly (a failed publish returns an error, it doesn't throw), and
  centers join the portal after claims exist. The nightly diff batch fixes both.

## 14. Reimbursements and approvals

**What it does.** A service center bills VoltEdge for a finished repair. Small amounts are approved automatically.
Larger ones go to the Regional Manager, then Finance.

**How it's built.**

- **Before-save flow** `Reimbursement_Auto_Approve`: Auto-Approved when labour + parts ≤ the limit in
  `App_Setting__mdt` (5,000).
- **After-save flow** `Reimbursement_Submit_For_Approval`: submits the rest. The partner just sets Status to
  Submitted.
- **Approval process** `Reimbursement_Approval`: Regional Service Managers queue → Finance Approvers queue. Each
  queue is built from a role.
  - Approved → locked.
  - Rejected → unlocked, so the partner can fix and resubmit.
- **Validation rules**: partners can only save Draft or Submitted; amounts are locked after submit; the work order
  must be completed; the center must match the claim.
- Criteria-based sharing gives Regional Managers read access and Finance edit access to every non-draft
  reimbursement.

**Other options.**

- Apex for the threshold and the routing.
- A custom approval UI.
- Flow Orchestration.
- A "Submit for Approval" button for partners.

**Why this one.**

- **The rule of thumb used throughout**: Flow for a single-record decision that a non-developer may want to change,
  or for a screen. Apex for logic across many records, guarded system-mode writes, or deep testing.
- The threshold is one record, one comparison, one field update. A before-save flow costs no DML, and Finance can
  change the limit without a deploy.
- The approval process brings history, recall, record locking, and email and mobile approval for free. Queues built
  from roles mean a new manager needs no change.
- Auto-submit removes the "forgot to click Submit" failure.
- **Validation rules apply on every path** (UI, API, portal). Approval field updates skip them, which is why only the
  approval process can set Approved or Rejected.

## 15. Paid repair quotes

**What it does.** When a claim is rejected (for example out of warranty), an agent can offer a paid repair. The
customer accepts or declines it in the portal.

**How it's built.**

- Claim fields `Quote_Amount__c` and `Quote_Status__c` (Offered / Accepted / Declined). Validation rule
  `Quote_Needs_Rejected_Claim`.
- **Screen flow** `Accept_Paid_Repair_Quote` on the portal home shows the oldest open quote.
- The write goes through `PaidRepairQuoteService` (`without sharing`, with its own ownership check).
  - Accept → Paid Repair, Approved → routed and given a work order like any approved claim.
  - Decline → stays Rejected.
  - "Not yours" and "already answered" give the same message, so other customers' claims aren't revealed.

**Other options.**

- An LWC for the screen.
- A system-mode autolaunched flow for the write.
- Give customers Edit access on claims.

**Why this one.**

- Two simple screens don't need an LWC. Flow is quicker to build and change.
- Customers only have Read access on claims, by design. The write has to run with elevated rights, and an elevated
  write is easier to guard and unit-test in Apex than in a system-mode flow.
- Reusing the normal claim trigger means an accepted quote is routed, shared and notified with no special code.

## 16. Notifications

**What it does.** Customers get emails when their claim is assigned, rejected, or quoted. Partner users get a bell
notification when a claim is assigned to their center.

**How it's built.**

- `ClaimNotificationService`, called from the claim trigger after save:
  - Builds every email of the transaction and sends them in **one** `Messaging.sendEmail(emails, false)` call.
  - Uses Classic HTML templates sent to the customer's PersonContact. `Service_Center_Name__c` is a formula field,
    because merge fields can't follow lookups.
  - `reserveSingleEmailCapacity` fails fast when the daily limit is reached.
- Custom notification type `Claim_Assigned` goes to the center's active partner users.
- Nothing may fail the claim save: partial success, try/catch, and failures logged once per kind.
- 4 fixed queries regardless of batch size.

**Other options.**

- Email alerts in a record-triggered Flow.
- Workflow email alerts (retired).
- Marketing Cloud or another email service.
- Lightning email templates.

**Why this one.**

- A Flow email action sends per record. A 200-claim data load would use 200 sends, and you only get 10
  `sendEmail` calls per transaction in Apex. One bulk call is proven by the 200-claim test.
- Notification failures (a bounced address, the daily limit) must never undo a claim the customer just raised.
- Marketing Cloud is for campaigns, not transactional service emails.

## 17. Defect detection

**What it does.** Every night, finds product models whose manufacturing batch fails more often than normal, and
raises a Quality Alert before the problem grows into a recall.

**How it's built.**

- `ProductDefectBatch`, nightly at 2:00:
  - The scope is assets with a product and a batch number. A `LIMIT 1` subquery tells whether the unit has a real
    failure claim.
  - `Database.Stateful` maps count units and failing units per product + batch. Nothing is written per chunk.
  - In `finish()`, it compares the failure rate with `Defect_Rate_Threshold__c` (5%), ignoring batches below
    `Defect_Min_Units__c` (20 units). It inserts or refreshes `Quality_Alert__c` and publishes
    `Quality_Alert_Raised__e` for new alerts.
- What counts as a failure: a claim not rejected as Duplicate, Invalid Serial or Excluded Fault. Out of Warranty
  still counts, because the unit did fail.
- An open alert for the same product + batch is refreshed, not duplicated.

**Other options.**

- A report with a threshold-based subscription.
- CRM Analytics / Tableau anomaly detection.
- A real-time check in the claim trigger.
- Roll-up fields on Product2.

**Why this one.**

- A report can show rates but can't create a trackable alert record with an owner and status, or fire an event
  other systems can react to.
- CRM Analytics needs extra licences.
- A per-claim real-time check would rescan all of a batch's assets on every claim. A nightly batch reads everything
  once through a QueryLocator, which scales to millions of assets.
- The minimum-units rule avoids false alarms (1 failure out of 1 unit isn't a 100% failure rate).

## 18. Reports and dashboard

**What it does.** Shows operations health: SLA compliance by month, breach rate per center, top failing models,
cost per claim and open quality alerts.

**How it's built.**

- Custom report types `VE_Claims`, `VE_Reimbursements` and `VE_Quality_Alerts`.
- Five reports in the _VoltEdge Operations_ folder, and a **dynamic dashboard** (runs as the logged-in user).
- `SLA_Breached__c` is a number formula (1 when escalated), so it can be summed. Compliance is
  `1 - SUM(SLA_Breached__c) / RowCount`.

**Other options.**

- Automatic report types.
- A dashboard with a fixed running user.
- CRM Analytics.
- A custom LWC chart page.

**Why this one.**

- Custom report types control which fields appear, and keep report references stable.
- A dynamic dashboard respects each viewer's sharing, and no org-specific username has to live in source control.
- Standard reports are free, admin-editable and good enough for these metrics.

## 19. Security and access model

**What it does.** Every persona sees and does exactly what their job needs.

**How it's built.**

- **Sharing defaults**: Account, Claim, Case and Opportunity are Private. Contact and Asset are Controlled by Parent.
  - A role hierarchy is in place.
  - A criteria-based rule shares Service Center accounts with operations roles.
- **Permission sets, not profiles**: Admin, Support Agent, Service Manager, Technician (partners), Finance, Customer
  Portal, ERP Integration, Data Load, Read Only. Record type visibility is also granted through permission sets.
- **Apex**:
  - `with sharing` and user mode by default.
  - `without sharing` and system mode only where documented and needed: eligibility duplicates, share rows, the
    quote write, work order creation, the technician load count.
- **Secrets**: Named and External Credentials, Supabase secrets, Vault. Nothing in git.
- **Guest access is locked down**: guest profiles have no object permissions, Apex classes, API access or flows.
  `GuestAccessTest` fails CI if anyone grants one.
- **Demo visitors**: Read Only profile plus `VoltEdge_Read_Only` (view everything, change nothing).

**Other options.**

- Profile-based permissions.
- Public Read sharing defaults with field-level hiding.
- `without sharing` everywhere for simplicity.

**Why this one.**

- Salesforce is moving permissions off profiles. Permission sets are composable and deployable per persona.
- Private by default plus explicit sharing is the only safe model when external partners and customers share one
  org.
- **Each system-mode exception is a deliberate decision**, documented and tested. For example, the duplicate check
  _must_ see claims the user can't.

## 20. Quality: tests, static analysis, CI

**What it does.** Proves the app works and stays working.

**How it's built.**

- **148 Apex tests, 93% coverage, plus 23 Jest tests** for the LWCs.
  - Every service has positive, negative, bulk (200 records) and `System.runAs` tests.
  - The claim insert path asserts a fixed query count (11) for 200 claims.
  - `TestDataFactory` returns unsaved records, so tests control DML.
- **Salesforce Code Analyzer** (Recommended rules): 0 violations. Accepted findings are capped per file in
  `code-analyzer.yml`, so a new one still fails.
- **GitHub Actions CI** on every PR to `main`:
  - Code Analyzer.
  - A **fresh scratch org** (JWT login to the Dev Hub).
  - Deploy, retrying while the org's sharing recalculation is still running.
  - All Apex tests.
  - The scratch org is deleted afterwards.
- A permanent Developer Edition **demo org** with a read-only user.

**Other options.**

- Test against one long-lived sandbox.
- Coverage-only tests (the 75% minimum).
- SFDX auth URL login in CI.
- DevOps Center or Copado.

**Why this one.**

- A fresh scratch org per run proves the project deploys from source alone. A long-lived sandbox hides
  missing-metadata problems.
- Bulk tests and query-count asserts catch governor-limit bugs before production. Coverage alone doesn't.
- JWT: this Dev Hub issues no refresh token, so there's no auth URL to store. JWT with a classic Connected App is
  the standard headless login.
- GitHub Actions is free for public repos and shows the pipeline openly. DevOps Center and Copado target team
  release management, which this project doesn't need.
