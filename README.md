# VoltEdge Warranty Claims & Service Operations

A Salesforce platform for an appliance maker that handles warranty claims from the customer's first click to the
service center's reimbursement. It decides warranty eligibility, routes claims to repair centers, orders parts from an
external ERP, gives customers and partners their own portals, and flags defective product batches.

Built with Salesforce DX (API 67.0): Apex, LWC, Flow, Experience Cloud, Platform Events, and a Supabase (Postgres + Edge
Functions) mock ERP.

## The problem

VoltEdge Appliances (fictional) had four expensive problems:

| Problem                                                                      | Cost                              |
| ---------------------------------------------------------------------------- | --------------------------------- |
| Invalid warranty repairs paid: expired units, duplicate claims, fake serials | ~8% of the warranty budget leaks  |
| Repair SLAs missed, nobody alerted until the customer complains              | Churn, bad reviews                |
| Technicians sent out without the parts they need                             | Second visits, double labour cost |
| Defective manufacturing batches spotted months late                          | Recalls that grow with every sale |

## The solution

| Problem              | What the platform does                                                                                                                                                                             |
| -------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Invalid claims       | **Eligibility engine** on claim insert: serial owned by the customer, in warranty, fault not excluded, no duplicate in 30 days. Rules in Custom Metadata. Auto-Approved / Needs Review / Rejected. |
| Missed SLAs          | **Auto-assignment** to the least-loaded center that covers the postal code, an SLA due date per priority, and an **hourly batch** that escalates breaches (bell notification + email digest).      |
| Missing parts        | **Dispatch console** (LWC) with live stock from the **ERP**; part orders sent by callout with retries, shipments pushed back by the ERP to an Apex REST endpoint.                                  |
| Late defect spotting | **Nightly batch** computes the failure rate per product model and manufacturing batch and raises a Quality Alert + Platform Event above the threshold.                                             |

Plus:

- **Customer portal:** register appliances, raise claims, accept paid repair quotes.
- **Partner portal:** each service center sees only its own claims.
- **Reimbursement approvals:** auto-approve under a threshold, otherwise Regional Manager, then Finance.
- **Customer emails** on assignment, rejection and quote.
- **Operations dashboard.**

## Architecture

```mermaid
flowchart LR
  subgraph Portals[Experience Cloud]
    C[Customer portal<br/>registerAppliance, raiseClaim, myClaims]
    P[Partner portal<br/>claims shared to the center]
  end

  subgraph Core[Salesforce core]
    CT[Claim trigger<br/>TriggerHandler framework]
    ELIG[ClaimEligibilityService<br/>Warranty_Rule__mdt]
    ASSIGN[ClaimAssignmentService<br/>+ ClaimSlaService]
    SHARE[ClaimSharingService<br/>Claim__Share, row cause]
    WO[WorkOrderService]
    NOTIFY[ClaimNotificationService<br/>emails + bell]
    DISPATCH[Dispatch console LWC<br/>LMS + empApi]
    FLOW[Flows + approval process<br/>reimbursements, quotes]
    SLA[Hourly SLA batch]
    DEFECT[Nightly defect batch]
    LOG[ErrorLogger<br/>Log_Event__e]
  end

  subgraph ERP[Supabase mock ERP]
    DB[(Postgres<br/>parts, stock, orders, shipments)]
    EF[sync-shipments<br/>Edge Function]
  end

  C -- raise claim --> CT
  CT --> ELIG --> ASSIGN --> SHARE --> P
  CT --> WO --> DISPATCH
  CT --> NOTIFY
  DISPATCH -- "Named Credential<br/>stock, place order" --> DB
  DB -- "trigger + pg_cron<br/>outbox" --> EF
  EF -- "OAuth client credentials<br/>/services/apexrest/erp/shipment" --> Core
  SLA --> NOTIFY
  DEFECT -- Quality_Alert_Raised__e --> Core
  P -- reimbursement --> FLOW
```

How a claim moves:

1. A customer raises a claim in the portal.
2. The eligibility engine decides on it in the same transaction.
3. An approved claim is assigned to a center, gets its SLA due date, and is shared to that center's partner role group.
   A work order is created for the dispatcher.
4. The customer gets an email and the center's partner users get a bell notification.
5. The dispatcher assigns a technician and orders missing parts from the ERP. The ERP pushes shipment updates back.
6. When the repair is done, the center submits a reimbursement, which goes through approval.

## Data model

```mermaid
erDiagram
    ACCOUNT_PERSON ||--o{ ASSET : owns
    PRODUCT2 ||--o{ ASSET : "model of"
    ASSET ||--o{ CLAIM : "claimed on"
    ACCOUNT_PERSON ||--o{ CLAIM : raises
    ACCOUNT_CENTER ||--o{ CLAIM : "assigned to"
    ACCOUNT_CENTER ||--o{ CONTACT_TECH : employs
    ACCOUNT_CENTER ||--o{ SERVICE_AREA : covers
    CLAIM ||--|{ WORK_ORDER : "master-detail"
    CONTACT_TECH ||--o{ WORK_ORDER : "works on"
    WORK_ORDER ||--o{ WORK_ORDER_PART : "master-detail"
    PART ||--o{ WORK_ORDER_PART : "master-detail"
    WORK_ORDER ||--o{ PART_ORDER : "orders from ERP"
    PART ||--o{ PART_ORDER : for
    WORK_ORDER ||--o{ REIMBURSEMENT : "billed by"
    ACCOUNT_CENTER ||--o{ REIMBURSEMENT : submits
    PRODUCT2 ||--o{ QUALITY_ALERT : "raised for"
```

- `ACCOUNT_PERSON` is a Person Account (the customer).
- `ACCOUNT_CENTER` is a business Account with the Service Center record type.
- `CONTACT_TECH` is a Contact with the Technician record type.

Fields, sharing model and the reasons behind the relationships: [docs/data-model.md](docs/data-model.md).

Who it is for and what each persona can do: [docs/user-stories.md](docs/user-stories.md).

## Key decisions

Why this application, and every feature with its implementation, the alternatives and why this one: [docs/features/](docs/features/README.md).
How it's used day to day, scenario by scenario: [docs/usage/](docs/usage/README.md).
Technical Design & Implementation Document (TDID): [docs/tdid/](docs/tdid/README.md).
Full log: [docs/decisions.md](docs/decisions.md). Interview-style write-ups of the hardest bugs: [docs/stories.md](docs/stories.md).

- **Claim is a custom object, not Case.** Apex managed sharing with a custom row cause only exists on custom objects.
  Manual shares on Case are deleted when the owner changes.
- **System mode for the duplicate check.** Claims are Private, so a user-mode check would pass for anyone who can't see
  the first claim, and the same repair would be paid twice.
- **One share per claim, to the center's partner role group.** A partner user added later gets access with no code.
  Claims raised by high-volume portal users are owned by a queue and shared through a Platform Event handled by the
  Automated Process user, because share rows can't be inserted in a portal user's transaction.
  A nightly batch repairs any share that is missing or wrong.
- **Idempotent ERP integration.**
  - `order_ref` is UNIQUE in Postgres, so a retried callout can never double-order.
  - Stock reservation is one atomic Postgres function.
  - Inbound shipment status only moves forward: repeats get 200, out-of-order events 409, unknown refs 404.
- **Secrets never in source.** Keys live only in External Credentials, Supabase secrets and Vault.
- **Flow where admins should own the rule, Apex where volume or transactions matter.**
  - Flow: reimbursement thresholds, approval routing, the customer quote screen.
  - Apex: eligibility, assignment, sharing, and emails (one bulk `sendEmail` call per transaction instead of one per record).
- **Logging that survives rollbacks.** `ErrorLogger` publishes `Log_Event__e` (Publish Immediately), so a log is kept even
  when the failing transaction rolls back. Failures are logged once per batch, not per record, and logging never fails
  the transaction itself.

## Quality

- **Tests:** 148 Apex tests, 93% org coverage, plus 23 Jest tests for the LWCs.
  - Every service has positive, negative, bulk (200 records) and `System.runAs` tests.
  - Bulk tests also assert a fixed query count for 200 claims.
- **Static analysis:** Salesforce Code Analyzer (Recommended rules) reports 0 violations. Rules turned off and findings
  accepted are listed with reasons in [code-analyzer.yml](code-analyzer.yml).
- **CI** ([.github/workflows/ci.yml](.github/workflows/ci.yml)) runs on every PR to `main`: Code Analyzer (fails on any
  finding), a fresh scratch org deploy, then all Apex tests.
- Guest users have no object, Apex or API access. `GuestAccessTest` fails the build if someone grants any.

## Setup

Prerequisites: Salesforce CLI, a Dev Hub org (`sf org login web --set-default-dev-hub --alias devhub`), Node 22.

1. Create the scratch org and deploy:

   ```bash
   sf org create scratch -f config/project-scratch-def.json -a voltedge -d -y 30 --target-dev-hub devhub
   ```

   ```bash
   sf project deploy start --target-org voltedge
   ```

   ```bash
   sf org assign permset -n VoltEdge_Admin -o voltedge
   ```

2. Seed data and demo claims (both re-run safe):

   ```bash
   sf apex run -f scripts/apex/seed.apex -o voltedge
   ```

   ```bash
   sf apex run -f scripts/apex/demo-claims.apex -o voltedge
   ```

3. Portals (optional): run `scripts/apex/portal/1-admin-role.apex`, `2-partner-accounts.apex`, then
   `3-portal-users.apex`, in that order.
4. Schedule the SLA and defect jobs:

   ```bash
   sf apex run -f scripts/apex/schedule-jobs.apex -o voltedge
   ```

5. Run the tests:

   ```bash
   sf apex run test -o voltedge -l RunLocalTests -c -r human -w 20
   ```

6. ERP (optional): create a Supabase project, apply `supabase/migrations` and `supabase/seed.sql`, and deploy
   `supabase/functions/sync-shipments`. Then:
   - Put the Supabase secret key on the `Supabase_ERP` External Credential principal in Setup.
   - Create the External Client App for the inbound OAuth client-credentials flow.
   - Store its client id and secret as Supabase function secrets.

   Never commit any of these values.

> A deploy that recompiles Apex fails while the scheduled jobs exist. Run `scripts/apex/unschedule-jobs.apex`, deploy,
> then run `scripts/apex/schedule-jobs.apex` again.

## Project layout

| Path                                    | What                                                                 |
| --------------------------------------- | -------------------------------------------------------------------- |
| `force-app/main/default/classes`        | Apex services, controllers, batches, queueables and their tests      |
| `force-app/main/default/lwc`            | Dispatch console (4 components) and customer portal components (3)   |
| `force-app/main/default/flows`          | Reimbursement auto-approve and submit, paid repair quote screen flow |
| `force-app/main/default/customMetadata` | Warranty rules, SLA settings per priority, app settings              |
| `supabase/`                             | ERP schema migrations, seed data, `sync-shipments` Edge Function     |
| `scripts/apex/`                         | Seed, demo data, portal setup, job scheduling, share backfill        |
| `docs/`                                 | TDID, user stories, features, usage, data model, decisions, stories  |
| `ROADMAP.md`                            | Phase-by-phase plan and status                                       |
