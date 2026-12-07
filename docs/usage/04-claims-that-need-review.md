# 4. Claims that need a person

The eligibility check decides most claims instantly. These are the cases it rejects with a reason, or hands to a
support agent.

## Rejected automatically, with a reason

| Situation                                                                                                                                                    | Result                        | Customer sees                                                                                   |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------- | ----------------------------------------------------------------------------------------------- |
| The serial number isn't on one of the customer's appliances                                                                                                  | Rejected, **Invalid Serial**  | Rejection email                                                                                 |
| Another claim (not rejected) on the same appliance within the last 30 days (also counts claims the customer can't see, and a second claim in the same batch) | Rejected, **Duplicate**       | Rejection email                                                                                 |
| Warranty ended (washers 24 months, ACs and fridges 12 months from purchase)                                                                                  | Rejected, **Out of Warranty** | Rejection email; a paid repair can be offered ([scenario 3](03-out-of-warranty-paid-repair.md)) |
| Fault "Physical Damage" (excluded for every product family)                                                                                                  | Rejected, **Excluded Fault**  | Rejection email                                                                                 |

A claim that was itself rejected doesn't block a corrected claim: the duplicate check only counts claims that weren't
rejected.

## Sent to a person: Needs Review

| Situation                                             | Why a person decides                          |
| ----------------------------------------------------- | --------------------------------------------- |
| Fault "Other"                                         | The rules can't judge a fault they don't know |
| No warranty rule for the product family (a new range) | There's no warranty length to compare with    |
| No purchase date, so no warranty end date             | Coverage can't be calculated                  |

## What the support agent does

1. Opens the **Claim Intake** queue (portal claims land there) and filters to Needs Review.
2. Reads the description and attachments, and calls the customer if needed.
3. Decides:
   - **Approve**: sets Status to Approved. From that save on, it's the normal flow: center assigned, deadline set,
     work order, sharing, emails ([scenario 2](02-in-warranty-repair.md)).
   - **Reject**: sets Status to Rejected with a reason. The customer gets the rejection email.
   - **Reject and offer a paid repair**: [scenario 3](03-out-of-warranty-paid-repair.md).

## Why the rules run as the system, not as the user

Claims are private. Anita can't see Priya's claims, and an agent may not see another region's. If the duplicate check
only looked at claims the submitter can see, a second claim on the same appliance would pass, and VoltEdge would pay
twice. So the check always sees every claim, while the customer still sees only their own.

## Changing the rules

Warranty length, the duplicate window and excluded faults live in **Warranty Rule** custom metadata, one record per
product family. An admin changes them in Setup, with no code change and no deploy.

---

[← Out of warranty](03-out-of-warranty-paid-repair.md) · [All scenarios](README.md) ·
[Missed repair deadline →](05-missed-repair-deadline.md)
