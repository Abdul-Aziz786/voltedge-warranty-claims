# 14. Deployment and environments

## 14.1 Source control and branching

- Salesforce DX source format in `force-app/main/default`; ERP schema in `supabase/`; scripts in `scripts/apex/`.
- One feature branch per roadmap item, merged into `main` (fast-forward). No branch protection (owner's choice).
- Commits use the GitHub no-reply address. Secrets, keys and `.env` files are git-ignored (`*.key`, `*.pem`).

## 14.2 CI pipeline (`.github/workflows/ci.yml`)

Runs on every pull request to `main` and on demand.

| Step                                     | Detail                                                                                                                                  |
| ---------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| Install Salesforce CLI and Code Analyzer | —                                                                                                                                       |
| Code Analyzer                            | `--rule-selector Recommended --severity-threshold 5`: any violation fails the build                                                     |
| Authenticate Dev Hub                     | `sf org login jwt` with secrets `DEVHUB_CLIENT_ID`, `DEVHUB_USERNAME`, `DEVHUB_JWT_KEY`; key written to `$RUNNER_TEMP`                  |
| Create scratch org                       | `config/project-scratch-def.json` (features: Communities, PersonAccounts, EnableSetPasswordInApi; sharing defaults in `objectSettings`) |
| Deploy source                            | Retried up to 10 times, 60 s apart, only while "sharing calculation … in progress"; any other error fails                               |
| Assign permission sets                   | —                                                                                                                                       |
| Run Apex tests                           | `RunLocalTests` with coverage                                                                                                           |
| Delete scratch org                       | Always runs; also deletes the key file                                                                                                  |

The Dev Hub needs a **classic Connected App** with a digital certificate, admin-approved for System Administrator:
JWT scratch org creation installs the hub's app into the new org (a local External Client App fails with C-1016).

## 14.3 Building a new org

**Scratch org** (development):

1. `sf org create scratch -f config/project-scratch-def.json -a voltedge -d -y 30 --target-dev-hub devhub`
2. `sf project deploy start --target-org voltedge`
3. `sf org assign permset -n VoltEdge_Admin -o voltedge`
4. `sf apex run -f scripts/apex/seed.apex -o voltedge`, then `demo-claims.apex`
5. Portal: `scripts/apex/portal/1-admin-role.apex`, `2-partner-accounts.apex`, `3-portal-users.apex` (three runs,
   because user and record DML can't share a transaction)
6. `sf apex run -f scripts/apex/schedule-jobs.apex -o voltedge`
7. `sf apex run test -o voltedge -l RunLocalTests -c -r human -w 20`

**Developer Edition demo org**: same steps, plus:

- Create a business Account record type, then enable Person Accounts in Setup (one-way).
- Create both Experience sites from their templates (`sf community create`) before deploying the bundles, and deploy
  a demo-only copy of the bundles that includes the template's extra routes and views.
- The `FeedItem.RypplePost` quick action doesn't exist there (already removed from layouts).
- Create the read-only demo user: Read Only profile + `VoltEdge_Read_Only`.

## 14.4 Manual post-deployment configuration

Items that are not (or can't be) deployed from source:

| Item                                                               | Where                                            |
| ------------------------------------------------------------------ | ------------------------------------------------ |
| ERP secret key on the `Supabase_ERP` External Credential principal | Setup → Named Credentials → External Credentials |
| Integration user and its connected app (client credentials)        | Setup; client id/secret into Supabase secrets    |
| Supabase: migrations, seed, Edge Function, Vault secret, pg_cron   | Supabase project                                 |
| Members of the `Service_Escalations` group                         | Setup → Public Groups                            |
| Users' roles (approvers, quality, portal account owners)           | Setup → Users                                    |
| Passwords for demo users                                           | Set by the owner                                 |
| Scheduled jobs                                                     | `schedule-jobs.apex`                             |

## 14.5 Deployment rules

- A deploy that recompiles Apex fails while the scheduled batches are queued: run `unschedule-jobs.apex`, deploy,
  then `schedule-jobs.apex`.
- Prettier formats staged files on commit (lint-staged). XML embedded-language formatting is off, because it
  corrupted a permission set's `<flow>` value once.
- Never deploy to a non-scratch org without the owner's agreement.

---

[← Testing strategy](13-testing-strategy.md) · [All sections](README.md) · [Operations runbook →](15-operations-runbook.md)
