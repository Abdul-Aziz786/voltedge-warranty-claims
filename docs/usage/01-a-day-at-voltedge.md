# 1. A day at VoltEdge

What the system does on its own, and what people do, across one day. Times are the org's time zone. The numbers
are examples: the demo org's data is smaller.

## Scheduled jobs

| When              | Job                       | What it does                                                                                 |
| ----------------- | ------------------------- | -------------------------------------------------------------------------------------------- |
| Every hour, :00   | `ClaimSlaEscalationBatch` | Flags claims past their repair deadline, sends a bell notification and an email digest       |
| Every night, 2:00 | `ProductDefectBatch`      | Calculates the failure rate per model and manufacturing batch, raises Quality Alerts         |
| Every night, 3:00 | `ClaimShareRecalcBatch`   | Checks that every claim is shared with exactly the right center, and repairs any that aren't |
| Every 5 minutes   | Supabase pg_cron          | Re-sends any shipment update that hasn't reached Salesforce yet                              |

## A typical day

**02:00.** The defect batch runs. Overnight, it finds that 6 of 80 washers from batch B-2026-07 have had real
failures: 7.5%, above the 5% threshold. A Quality Alert is created, and an event is published.

**03:00.** The sharing batch runs. Chennai Express Service joined the partner portal yesterday, so its 3 older claims
get shared with its staff. Everything else is already correct and is left alone.

**08:30.** The service manager for the South region opens the **Dispatch Console** and filters to Chennai Cool
Repairs. Four new work orders came in overnight, from claims customers raised in the portal. Each one shows the
appliance, the fault, the priority and the deadline.

**08:45.** For a "Not Cooling" AC claim, she selects the work order. The technician panel shows Ravi (AC skill,
1 of 4 jobs today) and Arun (no AC skill, flagged). She assigns Ravi. The work order disappears from the queue, his
load goes to 2/4, and anyone else with the console open sees the same change within seconds.

**08:50.** The parts panel shows the compatible parts. She checks stock for the Inverter Compressor: Chennai 5,
Delhi 0, Mumbai 4, live from the ERP. She orders one from Chennai.

**09:00.** The hourly SLA job runs. Nothing breached.

**10:15.** Priya Raman's washer stops draining. She logs in to the customer portal and raises a claim. Before the
page has finished refreshing, the claim is Approved and assigned to Chennai Cool Repairs, with a deadline 48 hours
from now. She gets an email naming the center. The Chennai portal manager gets a bell notification on desktop and
mobile. [Full walkthrough](02-in-warranty-repair.md).

**11:00.** A support agent opens the **Claim Intake** queue (where portal claims land) and filters to Needs Review. Two claims are waiting: one with fault "Other", one
for a model with no warranty rule. She reads the descriptions and decides.
[Details](04-claims-that-need-review.md).

**12:40.** The ERP ships the compressor ordered at 08:50. Within seconds, the part order in Salesforce shows
**Shipped** with a tracking number. Nobody re-keyed anything.

**14:00.** Ravi finishes a repair. In the partner portal, he records the parts he used on the work order and marks
it Completed. The Chennai manager submits a reimbursement for 2,000. It's under the 5,000 limit, so it's
**Auto-Approved** on save.

**15:00.** The SLA job finds a High-priority claim in Delhi that passed its 24-hour deadline. It's flagged as
Escalated. The claim owner and the Service Escalations group get a bell notification, and
service-escalations@voltedge.example gets a digest. [Details](05-missed-repair-deadline.md).

**16:30.** A reimbursement of 7,500 from Delhi goes into the Regional Service Managers' approval queue. The regional
manager approves it from the mobile app. It moves to Finance. [Details](07-large-repair-bill.md).

**17:30.** The operations dashboard shows today's picture: SLA compliance by month, breach rate by center, top
failing models, cost per claim, open quality alerts. Each person sees only the data they're allowed to see.

---

[All scenarios](README.md) · [In-warranty repair, end to end →](02-in-warranty-repair.md)
