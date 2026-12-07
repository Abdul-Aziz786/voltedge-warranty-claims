# 19. Security and access model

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

---

[← Reports and dashboard](18-reports-and-dashboard.md) · [All features](README.md) · [Quality: tests, static analysis, CI →](20-quality.md)
