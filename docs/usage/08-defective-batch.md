# 8. Defective batch

**Situation.** VoltEdge sold 80 Front Load Washers from manufacturing batch **B-2026-07**. Over a few weeks, 6 of them
have had real failure claims. The numbers here are an example: in the demo org, every batch has a single unit, below
the minimum.

## What happens

| When             | Who / what   | What                                                                                                                                          |
| ---------------- | ------------ | --------------------------------------------------------------------------------------------------------------------------------------------- |
| Every night 2:00 | Defect batch | Counts, per product model and manufacturing batch, how many units exist and how many have failed. 6 of 80 = **7.5%**.                         |
|                  |              | Above the **5%** threshold, and the batch has at least **20 units**, so it counts.                                                            |
|                  |              | Creates a **Quality Alert** (Open) for Washer 7kg, batch B-2026-07, with the rate and counts, and publishes a **Quality Alert Raised** event. |
| Next morning     | Quality team | Sees the alert in **Open Quality Alerts** on the dashboard. Sets it to Investigating and contacts the factory.                                |
| Following nights | Defect batch | If the rate is still high, the **same** alert is updated with fresh numbers. No duplicate alert, no repeat event.                             |
| Later            | Quality team | Closes the alert once the cause is fixed. If the batch's rate climbs again after that, a **new** alert is raised: the problem came back.      |

## What counts as a failure

- A unit counts once, however many claims it has.
- **Counted**: any claim that wasn't rejected as Duplicate, Invalid Serial or Excluded Fault. Out-of-warranty claims
  still count, because the unit did fail.
- **Not counted**: duplicates, fake serials and physical damage. They say nothing about manufacturing quality.
- **Below 20 units, no alert.** One failure in one unit isn't a 100% failure rate.

## What VoltEdge gains

A bad production run is flagged after a handful of failures, instead of months later when it has become a recall. The
event lets other systems (for example, stopping sales of that batch) react automatically.

## Changing the thresholds

The rate threshold (5%) and the minimum units (20) are in **App Setting** custom metadata.

---

[← Large repair bill](07-large-repair-bill.md) · [All scenarios](README.md) ·
[A center leaves the network →](09-center-leaves-the-network.md)
