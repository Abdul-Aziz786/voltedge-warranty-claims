---
name: sf-deploy
description: How to create the scratch org, deploy, load data and run tests for this project.
---

1. `sf org create scratch -f config/project-scratch-def.json -a voltedge -d -y 30 --target-dev-hub devhub`
2. `sf project deploy start --target-org voltedge`
3. Assign permission sets: `sf org assign permset -n VoltEdge_Admin -o voltedge`
4. Seed data: `sf apex run -f scripts/apex/seed.apex -o voltedge`
   4b. Schedule jobs: `sf apex run -f scripts/apex/schedule-jobs.apex -o voltedge`
5. Tests: `sf apex run test -o voltedge -l RunLocalTests -c -r human -w 20`
6. Open: `sf org open -o voltedge`
   Report failures with the exact error lines; never deploy to a non-scratch org without asking.

- A deploy that recompiles Apex fails while the SLA batch is scheduled: run `scripts/apex/unschedule-jobs.apex`, deploy, then `scripts/apex/schedule-jobs.apex`.
