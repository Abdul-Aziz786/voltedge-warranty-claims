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
  handler updates *other* records of the same object, those records won't get handler logic in that pass. Accepted;
  revisit with a per-record guard if a real case needs it.
- **Bypass** two ways: per handler in code (`TriggerHandler.bypass`) and for everything via the `Bypass_Triggers`
  custom permission, granted only through the `VoltEdge_Data_Load` permission set during data loads.
- **ErrorLogger publishes `Log_Event__e` (Publish Immediately)** instead of inserting `Error_Log__c` directly: a direct
  insert is rolled back together with the failing transaction. Proven by `ErrorLoggerTest.log_transactionRolledBack_logStillSaved`.
- **TestDataFactory returns unsaved records** so tests control DML and can build 200-record bulk sets.
- **CI gate** fails on High/Critical Code Analyzer findings only; Moderate findings (e.g. test-method underscores,
  empty virtual methods in the base handler) are accepted style choices.
