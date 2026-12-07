# Design decisions

## Data model (Phase 1) — draft

See "Key decisions" in `docs/data-model.md`: custom Claim over Case (Apex sharing reasons), warranty on Asset,
Person Accounts for customers, Work Order master-detail / Reimbursement lookup, Apex-maintained open work order count,
unique External Ids for dedupe and idempotency.

## Phase 1 build notes

- Account OWD Private forces Case and Opportunity to Private too (Salesforce rule: child OWD can't be more open than Account).
- Junction `Unit_Cost__c` is copied, not a cross-object formula: roll-up summaries can't sum cross-object formulas, and a copy freezes the price at time of repair.
- Record type visibility is granted through permission sets, not profiles (profiles are being phased out for permissions).
- Smoke-tested in scratch org: roll-up (2 × 100 = 200), lookup filter rejects a business account as Customer, `Serial_Key__c` uniqueness is case-insensitive.

## Phase 2 — Apex foundation

- **Trigger framework re-entry guard** skips a handler while it is already running in the transaction. Trade-off: if a
  handler updates _other_ records of the same object, those records won't get handler logic in that pass. Accepted;
  revisit with a per-record guard if a real case needs it.
- **Bypass** two ways: per handler in code (`TriggerHandler.bypass`) and for everything via the `Bypass_Triggers`
  custom permission, granted only through the `VoltEdge_Data_Load` permission set during data loads.
- **ErrorLogger publishes `Log_Event__e` (Publish Immediately)** instead of inserting `Error_Log__c` directly: a direct
  insert is rolled back together with the failing transaction. Proven by `ErrorLoggerTest.log_transactionRolledBack_logStillSaved`.
- **TestDataFactory returns unsaved records** so tests control DML and can build 200-record bulk sets.
- **CI gate** fails on High/Critical Code Analyzer findings only; Moderate findings (e.g. test-method underscores,
  empty virtual methods in the base handler) are accepted style choices.

## Phase 3 — Warranty eligibility

- **Runs in before insert, no DML**: the decision is written onto the records being inserted, so the whole engine
  costs 2 SOQL queries regardless of batch size (asserted in the 200-record test).
- **Rule order** is fixed (Invalid Serial → Duplicate → Out of Warranty → Excluded Fault → Needs Review): a fraudulent
  or duplicate claim is labelled as such even if it is also expired.
- **`WITH SYSTEM_MODE` for the duplicate and asset queries**, deliberately: eligibility must not depend on who submits.
  A portal customer or agent can't see other people's claims (Claim OWD Private), but those still count as duplicates.
  Proven by `evaluate_agentCannotSeeExistingClaim_stillDetectsDuplicate`.
- **Duplicate = non-rejected claim on the same asset within the window**, including another claim in the same insert.
  Rejected claims don't block a corrected re-submission.
- **Warranty end date**: filled on insert only when blank (extended warranties sold at purchase), recalculated on update
  only when PurchaseDate/Product changes, so manual extensions survive unrelated edits.
- **TestDataFactory unique values** use a random per-transaction prefix: static counters reset between `@TestSetup`
  and each test method, which caused a DUPLICATE_VALUE on `Serial_Key__c` in the bulk test.
- Code Analyzer flags `ApexUnitTestClassShouldHaveAsserts` on tests that assert through a helper method — false positive.

## Phase 4 — Assignment & SLA

- **Routing by postal code** via `Service_Area__c` (a postal code can be served by several centers), then the
  **lowest load ratio** (open claims ÷ capacity); tie → larger center. Load = one aggregate query, then counted in
  memory so a 200-claim insert spreads across centers correctly. Total for eligibility + routing: 4 queries per insert.
- **Capacity counts open claims (Assigned / In Repair)**, using `Max_Open_Work_Orders__c` as the limit.
  `Open_Work_Orders__c` is left for Phase 6 when work orders exist.
- **No center available → claim stays Approved and unassigned** rather than failing the save; dispatchers pick it up.
- **SLA starts at approval**, calendar hours. Never moved once set, so reassignment doesn't reset the customer promise.
  Shortcut: switch to `BusinessHours.add()` if the business defines working hours.
- **Reassignment is a Queueable** started from the Account trigger when `Active_Partner__c` goes false — a center can
  hold hundreds of claims, too many for the user's save. Only "Assigned" claims move; "In Repair" stays put.
- **Bug found by tests:** the queueable first routed claims itself and then the Claim trigger routed them again in the
  same update. The trigger's capacity query still saw the old values (before-update), so a center got overfilled.
  Fix: the queueable only puts claims back to Approved and lets the trigger route once.
- **Chained queueables can't run in tests**, so chaining is guarded by `Test.isRunningTest()` and the chunk logic is
  tested with `chunkSize = 1`. Max chain depth 50, then it logs and stops.
- **Escalation batch** flags `Escalated__c` with partial-success DML, then sends a custom notification. A failed
  notification is logged and never undoes the flag. `SLA_Setting__mdt.Escalation_Email__c` is not used yet.

## Phase 5 — ERP (Supabase)

- **RLS on, zero policies**: the public anon key can read nothing. Only the server-side secret key (held in a Salesforce
  External Credential) bypasses RLS. Supabase's linter reports "RLS enabled, no policy" as INFO — intended.
- **`order_ref` is UNIQUE** in `part_orders`: the database itself rejects a second order for the same Salesforce
  `Order_Ref__c`, so a retried callout can never double-order, even if application code has a bug.
- **Stock = on_hand + reserved** with `reserved <= on_hand` as a CHECK constraint, so stock can't be over-allocated.
- **Seed has deliberate gaps** (P-AC-COMP = 0 in DEL, P-WM-MOTOR = 1 in CHN) to exercise backorders.
- Schema lives in `supabase/migrations` (applied via the Supabase connector); `supabase/seed.sql` is re-run safe.
- **`place_part_order` is a Postgres function**, so reserve-stock + create-order is one atomic transaction. It locks
  the stock row first (concurrent orders for the last unit queue up), then checks for an existing `order_ref` and
  returns it with `replayed: true`. Execute is revoked from anon/authenticated; only the secret key may call it.
- **Secrets never in source**: the Named Credential holds only the URL; the External Credential defines the `apikey`
  header as `{!$Credential.Supabase_ERP.SecretKey}`, and the key itself is typed into Setup on the principal.
  Access to the principal is granted via permission sets (Admin, Service Manager).
- **Callouts before DML**: Salesforce rejects a callout after uncommitted DML, so `ErpClient` keeps logs in memory and
  the queueable inserts them after the last callout.
- **Retry policy**: timeout / 408 / 429 / 5xx retried with backoff 2, 4, 8 min (delayed Queueable, max 10 min) up to
  `App_Setting__mdt.Max_Callout_Retries__c`; other 4xx fail at once. Safe because the ERP de-duplicates on `order_ref`.
- **50 orders per queueable run** (limit is 100 callouts per transaction); the rest chains on.
- Test fix: tests can see real scheduled jobs and job names are unique, so the schedule test aborts the existing job first
  (rolled back after the test).
- **Live test (2026-12-03)**: two orders for the last Drum Motor in CHN → first Confirmed, second Backordered; resending
  the first `order_ref` returned `replayed: true` with no new row and no extra reservation.
- Gotcha: External Credential custom headers that use `{!$Credential...}` need **Allow Formulas in HTTP Header** on the
  Named Credential; without it the literal formula is sent and Supabase answers 401 "Invalid API key".
- Gotcha: a 200 with `[]` meant the publishable key was saved — RLS hid every row. Only the `sb_secret_` key bypasses RLS.
- **Inbound endpoint `/erp/shipment`**: status only moves forward (Confirmed → Shipped → Delivered). Repeats return
  200 "already applied", out-of-order events return 409, unknown refs 404, bad payloads 400. Every call is logged.
- **Dedicated integration user** (Salesforce Integration license, "Minimum Access - API Only Integrations" profile,
  `VoltEdge_ERP_Integration` permission set): it can only read Part Orders and write shipment fields.
  View All instead of Modify All (Modify All would also grant Delete); the single update runs in a tiny
  `without sharing` inner class — `update as system` alone still applies sharing in a `with sharing` class (found by test).
- **Outbox pattern in Supabase**: each shipment row carries `sf_synced_at / sf_attempts / sf_last_error`. A trigger rings
  the Edge Function on change; pg_cron rings every 5 minutes, so failures self-heal. 400/404 give up at once, 5xx and
  network errors retry up to 10 times, 409 counts as synced.
- **Doorbell secret** is generated inside Postgres (Vault) and checked by `check_sync_secret()`; it never appears in code,
  logs or chat. The function is deployed with `verify_jwt = false` because it authenticates the caller itself.
- **Live round trip (2026-12-03)**: `ship_part_order` in Supabase → trigger → Edge Function → OAuth client credentials →
  Apex REST → `PO-000000` Shipped with tracking in Salesforce within seconds, logged as the "VoltEdge ERP Integration"
  user; `deliver_shipment` → Delivered the same way. ERP stock decremented (on_hand 1→0, reserved 1→0).

## Phase 6 — Dispatch console

- **Work orders are created by the claim trigger**, not by the dispatcher: a claim that becomes Assigned gets one
  Unassigned work order (`WorkOrderService`, after insert/update, system mode because the claim's editor may not own
  work orders). If the claim moves to another center, its open work orders lose the technician and go back to Unassigned.
  One query; existing bulk tests now allow 5 queries for a 200-claim insert.
- **Assignment rules live in the controller** (`DispatchConsoleController.assignTechnician`): `FOR UPDATE` on the work
  order so two dispatchers can't both win; then still Unassigned, technician active, same center as the claim, skilled for
  the product family, below `Max_Daily_Jobs__c`. Errors are `AuraHandledException` with a readable message.
- **User mode everywhere in the console**, except the technician load count (load must include work orders the manager
  can't see). Gotcha: `update as user` on a record that still carries the queried master-detail field fails with
  "fields inaccessible: Claim__c" — update a fresh sObject with only the changed fields.
- **Live refresh**: `WorkOrderTrigger` publishes `Work_Order_Update__e` (Publish After Commit, so no event for a rolled-back
  save); the console subscribes with `lightning/empApi` and refreshes the queue and technician panels. If streaming
  fails, a banner says live updates are off.
- **Lightning Message Service** (`DispatchSelection`) carries the selected work order and product family from the queue to
  the technician and parts panels; the panels don't know about each other.
- **Visibility for managers**: Account and Contact were Private, so service managers saw no centers or technicians.
  Added an Account criteria-based sharing rule (record type Service Center → Read for the Service Operations Director role
  and below) and set Contact to Controlled by Parent (technicians follow their center). Gotchas: criteria-based rules are
  not applied in Apex tests, so the test inserts the equivalent `AccountShare`; and `EntityDefinition` kept reporting
  Contact as Private after the change, while `ContactShare` became read-only (proof it applied).
- **Deploy gotcha**: a deploy that recompiles Apex fails while `ClaimSlaEscalationBatch` is scheduled. Abort the job,
  deploy, then run `scripts/apex/schedule-jobs.apex` again.
- **Demo data**: `scripts/apex/demo-claims.apex` inserts one claim per in-warranty seed asset (max 8, re-runnable).
- **Live check (2026-12-03)**: Chennai queue showed 4 work orders; Arun was flagged "No AC skill"; assigning to Ravi showed
  the toast, removed the order and set his load to 1/4; ERP stock for the inverter compressor came back CHN 5 · DEL 0 · MUM 4.

## Phase 7 — Experience Cloud portals

- **Two Aura sites**: "VoltEdge Customers" (Customer Service template, `/customers`) and "VoltEdge Partners" (Partner
  Central, `/partners`). Aura over LWR because the templates bring object list and record pages for free; the custom
  parts are three LWCs. Both are login-only (`isAvailableToGuests: false`), self-registration off, welcome emails off.
- **Licenses**: customers use Customer Community (high volume: no roles, so access comes from **sharing sets**);
  service-center staff use Partner Community (roles, so access comes from **Apex managed sharing** to the center's role
  group). Partner users reuse `VoltEdge_Technician`; customers get `VoltEdge_Customer_Portal` (Asset create, Claim create,
  read-only status fields, `CustomerPortalController`).
- **Sharing set `Customer_Own_Records`**: Account `Id` and Claim `Customer__c` = the user's account, so customers also see
  claims an agent raised for them. Asset can't be targeted by a sharing set, so **Asset became Controlled by Parent**.
- **Customer is never taken from the form**: `raiseClaim` overwrites `Customer__c` with the logged-in user's account, and
  the eligibility service still rejects a claim on an appliance that isn't the customer's (defence in depth).
- **Apex managed sharing** (`ClaimSharingService`, written by Claude at the owner's request; contract
  `ClaimSharingServiceTest`, written first): row cause `Service_Center__c`, Edit access, **one share per claim** to the
  `RoleAndSubordinates` group of the center's top partner role — partner users added later are covered with no code.
  On a center change only rows with this row cause are deleted, then re-created; Owner/Manual shares are never touched.
  `without sharing` because the running user (portal customer, ERP integration user) can't see other share rows.
  Null centers are removed before `PortalAccountId IN :centers` (a null there matches every internal role).
  Cost: 2 extra queries per claim transaction (bulk tests now allow 7, still fixed for 200 claims).
- **Backfill**: claims assigned before a center had partner users have no share; `scripts/apex/recalc-claim-shares.apex`
  shares them (run once in this org: 8 claims, 6 shares — Mumbai has no partner users). Since Phase 11 the nightly
  `ClaimShareRecalcBatch` does this automatically.
- **Account Role Optimization turned off** (`SharingSettings.enableAccountRoleOptimization = false`). With it on, an
  account's first partner user gets a per-user "Person Account" role with no `PortalAccountId`, and account roles only
  appear with a second user — so "share to the center's role group" silently shares with nobody. Off = stable account
  roles to share with. Found with a throwaway test that printed the partner user's role.
- **Guest lockdown**: `enableSecureGuestAccess` was false in the scratch org — now true. Guest profiles have no object
  permissions, no Apex classes, no API, no flows; `GuestAccessTest` fails CI if anyone grants one.
- **Test users**: tests create portal users as `TestDataFactory.portalAccountOwner()` (admin with the Service Operations
  Director role + `VoltEdge_Admin`). The sample "CEO" role can't be assigned (INVALID_CROSS_REFERENCE_KEY), and a test
  can't change its own running user's role. Standard external profiles need
  `CommunitiesSettings.enableOotbProfExtUserOpsEnable`.
- **Org setup**: `scripts/apex/portal/1-admin-role.apex`, `2-partner-accounts.apex`, `3-portal-users.apex` — three files
  because user and record DML can't share a transaction (MIXED_DML). No passwords: use "Log in to Experience as User".
- **Source hygiene**: retrieved Network files carried the Dev Hub owner's personal email as `emailSenderAddress` →
  replaced with `noreply@example.com`. Site files' `siteAdmin` / `siteGuestRecordDefaultOwner` (org-specific usernames)
  removed. `scripts/apex/unschedule-jobs.apex` pauses the SLA job before Apex deploys.
- **Live check (2026-12-03)**, logged in as customer Anita Desai: registered appliance VE-DEMO-0001 (owned by her,
  warranty end computed by the Asset trigger); raised CLM-000010 on her washer → Rejected (warranty ended Oct 2026),
  upload panel shown, "My claims" refreshed by itself. Found and fixed: permission sets lacked Apex class access to
  `CustomerPortalController` (Apex tests don't check class access). New assets take a moment to appear in lookup search.
- **Live check, partner (2026-12-03)**: logged in as Chennai Portal Manager → home lists exactly the 4 Chennai claims.
  Appliance and serial come from formula fields on the claim (`Product_Name__c`, `Asset_Serial__c`). A formula shows
  its value even when the user can't read the related record, so partners see what they are repairing without being
  given the customer's asset or account. `ClaimSharingServiceTest` checks both halves. The partner site has its own
  navigation menu (Claims, Work Orders, Files) and header text instead of the Partner Central template's sales wording.

## Phase 8 — Reimbursement & approvals

### Why Flow here, Apex there

The rule: **Flow for a single-record decision a non-developer may want to change, or for a screen; Apex where the logic
spans many records, needs a guarded write in system mode, or must be unit-tested in depth.**

| Piece                                                     | Built with                                                        | Why                                                                                                                                                                                                                                    |
| --------------------------------------------------------- | ----------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Auto-approve under the limit                              | Before-save flow `Reimbursement_Auto_Approve`                     | One record, one threshold, one field update. Before-save costs no DML. The limit stays in `App_Setting__mdt` so Finance can change it without a deploy.                                                                                |
| Send the rest to approval                                 | After-save flow `Reimbursement_Submit_For_Approval`               | The "Submit for Approval" action needs a saved record. Partners just set Status to Submitted: there's no portal button to forget.                                                                                                      |
| Regional Manager → Finance                                | Approval process `Reimbursement_Approval`                         | Approval history, recall, record locking, email and mobile approval come with the platform. Each step goes to a queue made of a role, so a new manager needs no change.                                                                |
| Who may set which status, locked amounts, center check    | Validation rules                                                  | Declarative, and they apply on every path (UI, API, portal). Approval field updates skip validation rules, which is why only the approval process can set Approved / Rejected.                                                         |
| Customer answers a paid repair quote                      | Screen flow `Accept_Paid_Repair_Quote` + `PaidRepairQuoteService` | The screen is Flow (no LWC needed for 2 screens). The write is Apex: customers only have Read on their claims, so it runs `without sharing` and checks ownership itself — easier to guard and test in Apex than in a system-mode flow. |
| Claim routing, eligibility, SLA, sharing (earlier phases) | Apex                                                              | Bulk logic across many records, capacity counting, callouts and sharing rows: needs tests with 200 records and precise control.                                                                                                        |

### Reimbursement lifecycle

- **Draft → Submitted**. The before-save flow makes it **Auto-Approved** when labor + parts ≤ the limit (5,000), else
  leaves it Submitted. The flow computes the total itself, because `Total_Amount__c` isn't evaluated yet before save on
  insert. A partner typing Auto-Approved on a large amount goes through the same check → approval.
- **Submitted → Pending Approval** (initial submission action) → Regional Service Managers queue → Finance Approvers queue
  → **Approved** (locked). Reject at either step → **Rejected**, unlocked so the partner can fix and resubmit. Recall →
  Draft. **Paid** is set by Finance.
- **Validation rules**: `Partner_Status_Changes` (partners can only save as Draft / Submitted, and only from Draft or
  Rejected), `Amounts_Locked_After_Submit`, `Work_Order_Must_Be_Completed`, `Center_Must_Match_Claim`.
- **Sharing**: partner-owned reimbursements sit under the partner roles, outside the Regional Manager and Finance branches.
  The data model's "Finance via role hierarchy" wasn't true, so two criteria-based sharing rules share every non-Draft
  reimbursement (Regional Managers Read, Finance Edit).
- **Partners** get create/edit on reimbursements (`VoltEdge_Technician`), a Reimbursements menu item and a related list on
  the work order.

### Paid repair quotes

- New claim fields `Quote_Amount__c`, `Quote_Status__c` (Offered / Accepted / Declined). An agent quotes a rejected claim;
  validation rule `Quote_Needs_Rejected_Claim`.
- The flow sits on the customer portal home and shows the oldest open quote (user context, so the sharing set limits it
  to the customer's own claims). Accept → `Claim_Type__c` Paid Repair, Status Approved → the claim trigger routes it and
  opens a work order like any approved claim. Decline → stays Rejected. "Not yours" and "already answered" give the same
  message, so other customers' claims aren't revealed.
- Flow gotcha: comparing the radio field as text (`{!Answer} = 'Accept'`) recorded Declined even with Accept selected;
  the decision now uses **Was Selected** on the choice. Found in the live check, not by Apex tests (screen flows can't
  run in Apex tests).

### Tests and live check (2026-12-03)

- `ReimbursementApprovalTest` (9, runs as a partner user, answers both approval steps), `PaidRepairQuoteServiceTest` (8).
  Full suite 117 tests, 93% coverage.
- Live: a Chennai work order billed at 2,000 → Auto-Approved; at 7,500 → Pending Approval with the Regional Service
  Managers queue. The quote screen showed on Anita Desai's portal home for CLM-000010 (3,500).
- **Bug found and fixed: portal saves couldn't share claims (Phase 7 code)**. When a portal customer's save routed a claim
  to a center with partner users (accepting a quote, raising an in-warranty claim), the `Claim__Share` insert failed with
  INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY, even as `insert as system`. Earlier tests missed it: customer-run tests
  used centers without partner users. A throwaway probe test separated two causes, and both had to go:
  1. **Owner**: a claim owned by a high-volume portal user can't take the share, whoever inserts it (it failed as admin
     too). `ClaimTriggerHandler` now gives portal-raised claims to the **`Claim_Intake` queue** (support agents); the
     customer keeps access through the sharing set. `scripts/apex/portal-claims-to-intake.apex` moved the one existing
     customer-owned claim.
  2. **Running user**: even on a queue-owned claim, the insert fails inside the customer's transaction. Portal-user
     transactions now publish **`Claim_Share_Request__e`** (after commit); `ClaimShareRequestTrigger` re-shares those
     claims to their current center as the Automated Process user. The customer and partner permission sets need
     Create on the event — without it `EventBus.publish` fails quietly (it returns an error, it doesn't throw), so the
     service logs a failed publish through `ErrorLogger` instead of failing the customer's save.
     Contract: `ClaimSharingServiceTest.customerRaisesClaim_centerGetsAccess`. Live: Anita accepted the CLM-000010 quote in
     the portal → Assigned to Chennai Cool Repairs, work order opened, Edit share to the Chennai partner group.
- **Prettier gotcha**: `@prettier/plugin-xml` formatted the text of a permission set's `<flow>` tag as embedded code
  (Flow, the JavaScript type checker) and turned `Accept_Paid_Repair_Quote` into `Accept_Paid_Repair_Quote;` on commit,
  which broke the next deploy. `.prettierrc` now sets `embeddedLanguageFormatting: off` for XML.

## Phase 9 — Defect detection & analytics

### Reports and dashboard

- **Custom report types** (`VE_Claims`, `VE_Reimbursements`, `VE_Quality_Alerts`) rather than the automatic ones: the
  field list is chosen, and reports reference fields as `Claim__c$Field__c`, which stays stable.
- **Reports** (folder _VoltEdge Operations_):
  - _SLA Compliance by Month_: claims whose deadline has passed, grouped by deadline month;
    compliance = `1 - SLA_Breached__c:SUM / RowCount`. `SLA_Breached__c` is a number formula (1 when the SLA batch
    escalated the claim) because a checkbox can't be summed.
  - _Center Performance_: claims, breaches and breach rate per assigned center.
  - _Top Failing Models_: claims per product, without duplicates and invalid serials.
  - _Cost per Claim by Month_: average approved reimbursement. One reimbursement per work order and one work order per
    claim, so that average is the cost per claim; a real system would roll costs up to the claim.
  - _Open Quality Alerts_: what the defect batch raised and nobody closed yet.
- **Dashboard** _VoltEdge Operations_ is dynamic (`LoggedInUser`): each viewer sees what their sharing allows, and no
  org-specific running username has to live in source. Five components: SLA compliance line, breach rate by center,
  top failing models, cost per claim, open alerts table.
- Metadata gotchas, each found by a failed deploy: summary groupings can't sort by record count in metadata (charts sort
  by value instead); chart components need `sortBy` and `chartAxisRange`; a chart on a custom summary formula needs
  `autoselectColumnsFromReport=false` plus `groupingColumn`; tables need indicator colours and reject `showValues`;
  hand-written `dashboardTableColumn` entries broke the table, so center performance is a bar chart of breach rate.
- Live check (2026-12-03): every report returns data through the Analytics API, and the dashboard renders. SLA
  compliance is empty until some claim's deadline passes (demo claims are all from today).

### Defect batch

- `ProductDefectBatch`, written by Claude at the owner's request against the contract `ProductDefectBatchTest` (written
  first). Nightly at 2:00 (`scripts/apex/schedule-jobs.apex`).
  - Scope Asset (with a Product2 and a manufacturing batch), with a `LIMIT 1` subquery for real failure claims: one
    row tells us the unit failed.
  - `Database.Stateful` maps of units and failing units per product + batch; nothing is written per chunk.
  - `finish()`: one query for active alerts, one update, one insert, one publish of `Quality_Alert_Raised__e` for new
    alerts. Failed publishes go to `ErrorLogger`. No threshold configured means no alerts.
  - The subquery says `Rejection_Reason__c = NULL OR ... NOT IN` explicitly, so it doesn't depend on how `NOT IN`
    treats nulls.
- What counts as a failure: a unit with at least one claim not rejected as Duplicate, Invalid Serial or Excluded Fault.
  Out of Warranty still counts, because the unit did fail. A unit counts once however many claims it has.
- `Defect_Min_Units__c` (20) keeps tiny batches out: 1 failure in 1 unit is not a 100% failure rate. Threshold:
  `Defect_Rate_Threshold__c` (5%).
- An Open or Investigating alert for the same product + batch is refreshed, not duplicated, and no new event is sent.
  After a Closed alert, a new alert means the problem came back.
- The tests run the batch both ways: `executeBatch` with scope 2000 (tests only run one `execute()`), and chunk by chunk
  through `start().iterator()` to prove state carries across chunks and to read `publishedAlerts`.
- Alert visibility: owner sharing rule to the Quality Manager role. No permission set grants the quality team object
  access yet.
- Live run (2026-12-03): completed with 0 errors and 0 alerts. Correct for this org: every demo manufacturing batch has
  a single unit, below the 20-unit minimum.

## Phase 10 — Notifications

### Apex, not Flow, for the emails

- `ClaimNotificationService`, called by `ClaimTriggerHandler` after insert and after update (after sharing sync).
  An email action per record in a record-triggered flow is a separate send; Apex builds every message of the
  transaction and sends them in **one** `Messaging.sendEmail(emails, false)` call (the limit is 10 calls per
  transaction). The 200-claim test proves one call.
- Which email: `Claim_Assigned` when the claim gets or changes its service center, `Claim_Rejected` when it becomes
  Rejected, `Paid_Repair_Quote` when the quote becomes Offered (wins over the others in the same save). An unrelated
  edit sends nothing.
- Templates are Classic custom HTML templates in the `VoltEdge Customer Emails` folder, sent to the customer's
  PersonContact with the claim as `whatId`. Classic merge fields can't follow lookups, so `Claim__c.Service_Center_Name__c`
  is a formula field for the template. `saveAsActivity` is off: the claim history already shows the change.
- Customers without an email are skipped. `reserveSingleEmailCapacity` fails fast on the daily limit.

### Nothing may fail the claim save

- Sends use partial success and everything sits in try/catch. Failures are logged **once per kind per transaction**
  (count plus up to 5 examples), not once per claim: each `ErrorLogger` entry is a Publish Immediately event, and
  per-claim logging of a mass failure hit "Too many Publish Immediate DML: 151" at 200 claims.

### Partner notifications

- Custom notification type `Claim_Assigned` (desktop + mobile) to every active partner user of the new center, linked to
  the claim. A center not on the portal yet gets only the customer email.
- Query cost: 4 fixed queries (templates, claims with customers, notification type, partner users), whatever the batch
  size. The bulk budget in `ClaimAssignmentServiceTest` went from 7 to 11.

### SLA escalation digest

- `ClaimSlaEscalationBatch` (Phase 4) now also emails one plain-text digest per escalation inbox per chunk. The inbox
  comes from `SLA_Setting__mdt.Escalation_Email__c` for the claim's priority (`getAll()`, no SOQL). The existing
  custom notification to owner + Service Escalations stays.

### Live check (2026-12-04)

- Rollback probe: moving CLM-000005 to Delhi Appliance Care saved, queued the `Claim_Assigned` email with the real
  merge values (customer, product, serial, center, SLA due) in one `sendEmail` call, and logged nothing. It was rolled
  back, so no email went out.
- Full suite: 139/139.

## Phase 11 — Hardening

### Code Analyzer clean

- `sf code-analyzer run --workspace force-app --rule-selector Recommended` reports 0 violations, and CI now fails on
  any finding (`--severity-threshold 5`, was 2). There were no High or Critical findings to begin with; of 347, most
  were style rules.
- Turned off in `code-analyzer.yml`, each with its reason: `MethodNamingConventions` (only test methods are named
  `unit_scenario_expectation`), `ApexDoc` (class headers + why-comments house style), `ApexUnitTestClassShouldHaveRunAs`
  (runAs where permissions are the subject).
- 30 findings accepted as **bulk suppressions capped per file**, so a new one still fails CI:
  - complexity in guard-clause methods and in the owner's core logic (reviewed, not rewritten);
  - natural parameter lists (logger, ERP, test factories);
  - duplicated portal setup in two test pairs;
  - the trigger framework's empty virtual hooks (kept out of the owner's file).
- Suppression paths are relative to the workspace (`force-app`), not the project root. Code Analyzer doesn't run the
  project's `eslint.config.js` (its bundled ESLint can't load the Jest plugin), so the Jest wire-adapter rule is
  suppressed for the two test files.
- Inline `@SuppressWarnings('PMD.…')` with a reason where the code is intentionally that way: snake_case ERP DTO fields
  (they mirror the JSON), `ErrorLogger`'s debug fallback, tests asserting through a helper, test helpers reading all of
  the test's own data.

### Fixes found on the way

- **`ErrorLogger` never throws on the Publish Immediately limit (150).** Past it, the event goes to the debug log. The
  Phase 10 failure was one caller; `ClaimSlaEscalationBatch.notify` had the same per-claim pattern (a mass notification
  failure in a 200-claim chunk would have crashed the chunk). Fixed once in the shared code, which also protects the
  owner's batches. Test: 160 log calls, no exception, 150 logs saved.
- **`AsyncFailureFinalizer`** attached by both queueables (part order submit, center reassignment). An uncaught exception
  (e.g. a limit) used to leave orders Pending with nothing in `Error_Log__c`; now it is logged with the job id.
- Missing test for the reassignment chain's safety stop at 50 runs (`reassign_chainAtMaxDepth_stopsAndLogs`).

### Bulk/LDV and coverage

- Every trigger path has a 200-record test, and the claim insert path asserts a fixed query count (11) for 200 claims.
  Trigger-path queries filter on Ids or lookups. The batches are the large-volume readers: the SLA batch filters on
  `SLA_Due__c` + status (a custom index on `SLA_Due__c` is worth requesting at real volume) and the defect batch reads
  every asset with a batch number by design, through a QueryLocator. Not load-tested beyond 200-record tests.
- 148 Apex tests, 93% org coverage; lowest own class is `ClaimReassignmentQueueable`. 23 Jest tests.

### Nightly share recalculation

- `ClaimShareRecalcBatch` (written by Claude at the owner's request), daily at 3:00 after the defect batch, scheduled by
  `scripts/apex/schedule-jobs.apex`. `scripts/apex/recalc-claim-shares.apex` now just starts it.
- The logic is `ClaimSharingService.recalculate()`, next to the existing share code (one place knows how a claim is
  shared). Per claim it compares the existing `Service_Center__c` shares with the one it should have:
  - adds the missing share;
  - deletes shares to any other group, or every share when the claim has no center;
  - leaves a correct share alone, so a healthy org sees no delete/re-create churn. Manual and Owner shares are never
    read or touched.
- Repairs: claims assigned before their center had partner users, failed `Claim_Share_Request__e` publishes, shares
  removed by hand.
- Scope is every claim, center-less ones included (a stale share there must go), through a QueryLocator. 3 queries per
  chunk of 200.
- Inserts use partial success: a claim that can't take a share (e.g. still owned by a high-volume portal user) is logged
  and doesn't block the chunk.
- Tests (in `ClaimSharingServiceTest`, reusing its centers):
  - center joins the portal later, so its old claims get shared;
  - a wrong share and a stale share are removed;
  - healthy shares keep the same row Ids;
  - Manual shares are kept;
  - the schedule runs at 3:00.
- Live (2026-12-04):
  - First run: completed, 0 errors, all 7 shares unchanged (same Ids).
  - Then I deleted CLM-000002's share by hand; the next run restored it (Edit, Chennai partner group).

### CI on a fresh org (2026-12-04)

- **JWT login to the Dev Hub.** This Dev Hub issues no refresh token to the CLI, so there is no SFDX auth URL to store.
  CI logs in with `sf org login jwt` and three secrets: `DEVHUB_CLIENT_ID`, `DEVHUB_USERNAME`, `DEVHUB_JWT_KEY`.
- **It has to be a classic Connected App** ("VoltEdge CI Connected App", certificate CN=voltedge-ci, admin-approved
  System Administrator). With a JWT Dev Hub login, `org create scratch` installs the hub's app into the new scratch
  org and logs in to it with the same key. A local External Client App can't be copied that way (error C-1016).
- **The key file stays for the whole job** (`$RUNNER_TEMP`, removed in the always-run cleanup step): the CLI reuses its
  path to log in to the scratch org.
- **Fresh orgs start with public sharing defaults.** Deploying Private / Controlled by Parent triggers an asynchronous
  recalculation, and tests run straight after the deploy still saw the old defaults (2 of 148 failed). Fix:
  - `objectSettings` in the scratch org definition applies the defaults at org creation;
  - the CI deploy retries while that recalculation is still running ("sharing calculation ... already in progress"),
    and fails at once on any other error.
- First green run: fresh org, deploy, 148/148 tests, 93% coverage.

### Demo org: Developer Edition (2026-12-07)

A permanent Developer Edition org (`voltedge-demo`) so the project can be shown after scratch orgs expire.
What differs from a scratch org:

- **Person Accounts** are switched on by hand in Setup (one-way, owner's decision). The org needs a business Account
  record type first, and the PersonAccount record type isn't visible to anyone by default: tests failed (106 of 148)
  until `VoltEdge_Admin` listed `PersonAccount.PersonAccount`. Scratch orgs have the feature too, so it stays in source.
- **No `FeedItem.RypplePost` quick action** in Developer Edition. It was removed from the Account and Contact layouts
  (unused here; it only came from the retrieved defaults).
- **Experience sites need their template routes.** A deployed ExperienceBundle fails without the Enablement/Quip
  routes the template adds. Steps used: create both sites with `sf community create`, retrieve them, add the template's
  extra routes and views to a deploy-only copy of our bundles (with `appPageId` pointed at our app page), deploy.
  This copy is not in source: scratch orgs don't need it.
- **5 MB data storage**: seed and demo data fit easily (10 customers, 15 assets, 8 claims).
- Setup after deploy: `seed.apex`, `demo-claims.apex`, `portal/1-3`, `schedule-jobs.apex`, then 148/148 tests, 93%.

**Read-only demo user.** Profile "Read Only" plus a new `VoltEdge_Read_Only` permission set (derived from Service
Manager): read and View All on every VoltEdge object and on Account, Contact and Asset; no create, edit or delete;
fields read-only; no ERP principal (stock checks fail and are logged). Platform events can't take View All, so
`Work_Order_Update__e` is read only. Console writes use `update as user`, so they are refused for this user.
Checked with `UserRecordAccess` on a sample record of each object: read everywhere, edit and delete nowhere.
