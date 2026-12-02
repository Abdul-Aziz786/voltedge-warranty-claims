# VoltEdge Warranty Claims — project notes

Salesforce DX portfolio project. Plan and phase status: `ROADMAP.md`. Design decisions: `docs/decisions.md`.

- Source in `force-app/main/default`. API version from `sfdx-project.json`.
- Scratch org alias `voltedge`, Dev Hub alias `devhub`.
- ERP mock is Supabase; secrets live only in Named/External Credentials and Supabase secrets, never in git.
- Follow the skills in `.claude/skills/` for Apex, tests, LWC, deploys and ERP integration.
- The owner writes the core logic (trigger framework, eligibility engine, Apex sharing, batches) themselves;
  for those, review and explain rather than writing the whole thing.
- One feature branch per roadmap item, merged by PR. Tick the ROADMAP checkbox when done.
