# 3. Out of warranty: paid repair quote

**Situation.** Anita Desai's washer is 26 months old. The washer warranty is 24 months. It stops spinning.

## Step by step

| #   | Who           | Does                                                                 | What happens in the background                                                                                                                                                       |
| --- | ------------- | -------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1   | Anita         | Raises a claim in the customer portal.                               | Eligibility: the serial is hers, it's not a duplicate, but the warranty ended → **Rejected, reason Out of Warranty**. No center is assigned and no work order is created.            |
| 2   | System        | (right after)                                                        | Anita gets the **"claim rejected" email** explaining why.                                                                                                                            |
| 3   | Support agent | Opens the rejected claim and offers a paid repair: **Quote 3,500**.  | Quote Status → Offered. A quote is only allowed on a rejected claim (validation rule). Anita gets the **"paid repair quote" email**.                                                 |
| 4   | Anita         | Logs in. The portal home shows **"You have a repair quote: 3,500"**. | The screen flow shows her oldest open quote. She can only ever see her own.                                                                                                          |
| 5   | Anita         | Chooses **Accept**.                                                  | `PaidRepairQuoteService` checks the claim is hers and still Offered, then sets **Claim Type = Paid Repair, Status = Approved**.                                                      |
| 6   | System        | (same save)                                                          | The normal claim automation takes over, exactly as in [scenario 2](02-in-warranty-repair.md): center assigned, deadline set, work order created, claim shared, emails and bell sent. |
| 7   | Everyone      | Repair, parts and reimbursement as usual.                            | The claim is marked Paid Repair, so reports can tell it apart from warranty work.                                                                                                    |

**If Anita declines:** the claim stays Rejected and nothing else happens.

**If someone tries to answer a quote that isn't theirs, or answer twice:** they get the same neutral message either
way, so the system never reveals that someone else's claim exists.

## What VoltEdge gains

A rejection becomes revenue instead of a lost customer, with no phone calls and no re-entering the claim.

---

[← In-warranty repair](02-in-warranty-repair.md) · [All scenarios](README.md) ·
[Claims that need a person →](04-claims-that-need-review.md)
