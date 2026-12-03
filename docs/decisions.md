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
