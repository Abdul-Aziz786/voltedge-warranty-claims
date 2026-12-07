# 5. Missed repair deadline

**Situation.** Rahul Verma's AC claim (High priority) was approved at 10:00 on Monday and assigned to Delhi Appliance
Care. The deadline is 24 hours later: **10:00 Tuesday**. A technician hasn't fixed it yet.

## Repair deadlines

| Priority | Deadline after approval |
| -------- | ----------------------- |
| High     | 24 hours                |
| Medium   | 48 hours                |
| Low      | 72 hours                |

- The clock starts when the claim is approved. It's set once and never moved, even if the claim later moves to
  another center: the promise to the customer stands.
- Hours are calendar hours. Switching to business hours is a one-line change if VoltEdge defines working hours.

## What happens

| When          | What                                                                                                                                                                                                      |
| ------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Tuesday 10:00 | Deadline passes. Nothing happens yet: the check runs on the hour.                                                                                                                                         |
| Tuesday 11:00 | The hourly SLA job finds the claim, past its deadline, not yet Resolved or Closed, and not escalated before. It sets **Escalated** (once per claim).                                                      |
| Tuesday 11:00 | A **bell notification** goes to the claim's owner and the **Service Escalations** group (desktop and mobile), linking to the claim.                                                                       |
| Tuesday 11:00 | One **email digest** goes to the escalation inbox for High priority (service-escalations@voltedge.example), listing every claim that breached in that run, not one email each.                            |
| Tuesday 11:05 | The service manager opens the claim, calls Delhi Appliance Care, and if needed moves the claim to another center: its open work order goes back to Unassigned in the new center's Dispatch Console queue. |
| Every month   | The breach counts in **SLA Compliance by Month** and **Center Performance** on the operations dashboard.                                                                                                  |

## If something goes wrong

If the notification fails (for example, a group was deleted), the claim is still marked Escalated. The failure is
logged once in Error Log, not once per claim.

---

[← Claims that need a person](04-claims-that-need-review.md) · [All scenarios](README.md) ·
[Part out of stock →](06-part-out-of-stock.md)
