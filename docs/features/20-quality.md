# 20. Quality: tests, static analysis, CI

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

---

[← Security and access model](19-security-and-access-model.md) · [All features](README.md)
