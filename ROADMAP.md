# VoltEdge Warranty Claims & Service Operations — Roadmap

Business problem: VoltEdge Appliances pays for invalid warranty repairs (~8% leak), misses repair SLAs,
sends technicians without parts, and cannot spot defective product batches. This platform fixes that.

Each phase ends with: code merged via PR, tests passing in CI, and one "interview story" written in `docs/stories.md`.

---

## Phase 0 — Setup (Week 1)

- [x] SFDX project skeleton, git repo
- [x] Enable Dev Hub in a Developer Edition org, `sf org login web --set-default-dev-hub --alias devhub`
- [x] Public GitHub repo, all branches pushed. No branch protection (owner's choice); feature branches merged by fast-forward, CI runs on PRs and on demand
- [x] Create scratch org: `sf org create scratch -f config/project-scratch-def.json -a voltedge -d -y 30`
- [x] Supabase project "VoltEdge ERP" (ref `fmgugqojazihfeqmfbvy`, ap-south-1) — tables come in Phase 5
- [x] User stories in `docs/user-stories.md`; ERD as Mermaid in `README.md` and `docs/data-model.md`

## Phase 1 — Data model & security (Week 2)

Full draft: `docs/data-model.md`. Standard: Account (Person + Service Center RT), Contact (Technician RT), Product2, Asset.
Custom: `Claim__c`, `Work_Order__c`, `Part__c`, `Work_Order_Part__c` (junction), `Part_Order__c`, `Reimbursement__c`,
`Service_Area__c`, `Quality_Alert__c`, `Error_Log__c`, `Integration_Log__c`.

- [x] Fields, relationships (justify master-detail vs lookup in `docs/decisions.md`), record types
- [x] OWD: Account/Case/Opportunity + Claim **Private**; role hierarchy; permission sets (Admin, Support Agent, Service Manager, Technician, Finance)
- [x] Custom Metadata: `Warranty_Rule__mdt`, `SLA_Setting__mdt`, `App_Setting__mdt` + records
- [x] Lightning app "VoltEdge Service", tabs, page layouts
- [x] Add custom fields to standard object page layouts (Account, Contact, Asset, Product2)
- [x] Seed data: `sf apex run -f scripts/apex/seed.apex -o voltedge` (re-run safe)

## Phase 2 — Apex foundation (Week 2–3)

- [x] Trigger handler framework (one trigger per object, recursion guard, bypass via Custom Permission)
- [x] `ErrorLogger` via `Log_Event__e` platform event (survives rollback). Custom exceptions: added in Phase 3 when first needed
- [x] `TestDataFactory`
- [x] CI: `.github/workflows/ci.yml` — Code Analyzer + scratch org deploy + Apex tests on every PR to `main`
- [x] GitHub secrets for the JWT Dev Hub login: `DEVHUB_CLIENT_ID`, `DEVHUB_USERNAME`, `DEVHUB_JWT_KEY` (this Dev Hub issues no refresh token, so no SFDX auth URL)

## Phase 3 — Warranty eligibility engine (Week 3)

- [x] On Claim insert: serial valid? in warranty? exclusions? duplicate within 30 days? (`ClaimEligibilityService`)
- [x] Rules read from `Warranty_Rule__mdt`; result: Auto-Approved / Needs Review / Rejected
- [x] Bulk tests (200 records), negative tests, `System.runAs`
- [x] Asset trigger: `Serial_Key__c` + `Warranty_End_Date__c` from rules (`AssetWarrantyService`)
- [x] Work Order Part: copy part price into `Unit_Cost__c`

## Phase 4 — Assignment & SLA (Week 4)

- [x] Assign service center by postal code (Service_Area__c) with capacity, lowest load ratio (aggregate SOQL)
- [x] SLA due date from `SLA_Setting__mdt` when a claim is approved
- [x] Hourly Scheduled Batch: escalate breaches, custom notification to owner + Service Escalations group
- [x] Queueable reassignment when a service center is deactivated (chained in chunks)
- [x] `scripts/apex/schedule-jobs.apex` (re-run safe)

## Phase 5 — ERP integration with Supabase (Week 5–6)

- [x] Supabase tables: `parts`, `stock`, `part_orders`, `shipments`; RLS on; unique `order_ref` (`supabase/migrations`, `supabase/seed.sql`)
- [x] Outbound: Named Credential + External Credential → stock check, place order (`ErpClient`, `place_part_order` RPC)
- [x] Supabase secret key on the `Supabase_ERP` principal; live test passed (confirm, backorder, replay)
- [x] Inbound: `@RestResource` `/erp/shipment` (forward-only status, idempotent, 400/404/409), API-only integration user
- [x] External Client App with OAuth Client Credentials (Setup UI) + Supabase function secrets; live round trip passed
- [x] Supabase outbox: `sync-shipments` Edge Function rung by pg_net trigger + pg_cron every 5 min; Vault-held doorbell secret
- [x] Retry with Queueable (exponential backoff), log to `Integration_Log__c`, idempotent on `order_ref`
- [x] `HttpCalloutMock` tests incl. failure + timeout (`ErpCalloutMock`, `PartOrderSubmitQueueableTest`)

## Phase 6 — Dispatch console LWC (Week 7–8)

- [x] Unassigned work orders, technician workload, parts status panels
- [x] Assign technician; LMS between panels; Platform Event for live refresh (`lightning/empApi`)
- [x] Loading/error states, Jest tests

## Phase 7 — Experience Cloud portals (Week 9)

- [x] Customer portal: register product, raise claim, upload invoice/photos
- [x] Partner portal: service center sees only its claims
- [x] Apex managed sharing on reassignment (`Claim__Share`)
- [x] Sharing sets, guest user locked down

## Phase 8 — Reimbursement & approvals (Week 10)

- [x] Record-triggered flow: auto-approve under threshold
- [x] Multi-step approval process (Regional Manager → Finance)
- [x] Screen flow: customer accepts paid repair quote
- [x] Document "why Flow here, Apex there" in `docs/decisions.md`

## Phase 9 — Defect detection & analytics (Week 10)

- [x] Nightly `Database.Stateful` batch: failure rate per model/batch → Quality Alert + Platform Event
- [x] Reports & dashboards: SLA compliance, cost per claim, top failing models, center performance

## Phase 10 — Notifications (Week 11)

- [x] Email templates, custom notifications on assignment/escalation

## Phase 11 — Hardening & portfolio (Week 11–12)

- [x] Bulk/LDV test pass, Code Analyzer clean, coverage > 85% with real assertions
- [x] README: problem → solution → architecture diagram → ERD → decisions → setup steps
- [ ] 5–7 min demo video, read-only demo user in a Developer Edition org
- [ ] LinkedIn/blog post
