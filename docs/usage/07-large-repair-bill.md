# 7. Large repair bill

**Situation.** Delhi Appliance Care replaced a compressor: labour 1,500 plus parts 6,000, so **7,500**. The
auto-approve limit is **5,000**.

## Step by step

| #   | Who                             | Does                                                               | What happens                                                                                                                                                |
| --- | ------------------------------- | ------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | Delhi partner (portal)          | Creates a reimbursement on the completed work order, as **Draft**. | Checks: the work order must be Completed, and the center must be the claim's center.                                                                        |
| 2   | Delhi partner                   | Sets Status to **Submitted** and saves.                            | 7,500 > 5,000, so it isn't auto-approved. It's **submitted for approval automatically**: no button to forget. Status → **Pending Approval**, record locked. |
| 3   | Regional Service Managers queue | Gets the request by email, bell and mobile.                        | Any member of the queue's role can approve. A new manager in that role needs no setup.                                                                      |
| 4   | Regional manager                | **Approves** from the mobile app.                                  | Moves to the **Finance Approvers** queue.                                                                                                                   |
| 5   | Finance                         | **Approves**.                                                      | Status → **Approved**, still locked.                                                                                                                        |
| 6   | Finance                         | Pays and sets **Paid**.                                            | Counted in "Cost per Claim by Month" on the dashboard.                                                                                                      |

## Other paths

- **Rejected at either step**: status Rejected and the record unlocks. The partner corrects the amounts and submits
  again.
- **Recalled** by the submitter before a decision: back to Draft.
- **Partner tries to set Auto-Approved or Approved themselves**: refused. Partners can only save Draft or Submitted,
  and amounts can't change after submission.
- **Small bill (≤ 5,000)**: Auto-Approved the moment it's submitted, as in [scenario 2](02-in-warranty-repair.md).

## Changing the limit

The 5,000 limit is in **App Setting** custom metadata. Finance asks an admin to change it in Setup: no code, no
deploy.

---

[← Part out of stock](06-part-out-of-stock.md) · [All scenarios](README.md) · [Defective batch →](08-defective-batch.md)
