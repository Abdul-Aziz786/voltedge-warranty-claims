# 10. When something fails

Real systems fail: the ERP goes down, email limits run out, a configuration is changed by mistake. The rule
throughout VoltEdge: **a failure in a side effect never undoes the customer's claim**, and every failure is either
retried or logged where an admin can see it.

## Where admins look

| Tab                 | What's there                                                                                        |
| ------------------- | --------------------------------------------------------------------------------------------------- |
| **Error Log**       | Anything that went wrong in Apex: what failed, how many records, examples, the job id if async      |
| **Integration Log** | Every call to and from the ERP: direction, endpoint, request, response, status code, attempt number |
| Part Order list     | Orders stuck in **Failed** or **Pending**                                                           |

Errors are saved even when the transaction that failed is rolled back.

## What happens when…

| Failure                                                        | What the system does                                                                                                                                              | What a person does                                                                                     |
| -------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| **ERP is down** when a part order is sent                      | Retries after 2, 4 and 8 minutes. Safe, because the ERP refuses a second order with the same reference. After the last retry, the order is **Failed** and logged. | Checks Integration Log. Once the ERP is back, creates a new part order (orders are sent when created). |
| **ERP is down** during a stock check                           | The console shows "ERP stock check failed" with the reason. The call is logged.                                                                                   | Tries again, or orders from the usual warehouse.                                                       |
| **Salesforce unreachable** when a part ships                   | The ERP keeps the update in its outbox and retries every 5 minutes, up to 10 times.                                                                               | Nothing, unless it gives up (then visible in the ERP's outbox).                                        |
| **Shipment update arrives twice or out of order**              | A repeat answers "already applied". Out-of-order updates are refused. Status never goes backwards.                                                                | Nothing.                                                                                               |
| **Daily email limit reached**                                  | The claim saves normally. The emails are skipped and logged once, with a count.                                                                                   | Sees it in Error Log; follows up with customers if needed.                                             |
| **Customer has no email address**                              | Skipped quietly. Their claim works as normal.                                                                                                                     | Nothing.                                                                                               |
| **Bell notification fails** (for example, a group was deleted) | The claim (or escalation flag) is saved. The failure is logged once per kind, not once per claim.                                                                 | Fixes the configuration.                                                                               |
| **Claim sharing failed** for a center                          | The nightly 3:00 job finds the missing share and adds it.                                                                                                         | Nothing. The partner has access by next morning at the latest.                                         |
| **Background job crashes** (for example, a governor limit)     | Logged with the job id by a finalizer, instead of disappearing silently.                                                                                          | Reads Error Log and re-runs.                                                                           |
| **Hundreds of errors in one batch**                            | Logged as one entry with a count and up to 5 examples, so logging itself can't hit a limit and fail the batch.                                                    | Reads one summary instead of 200 rows.                                                                 |

## Protecting against people, not just outages

- **Two dispatchers assign the same work order at once**: a row lock means only one wins. The other gets a clear
  message.
- **A customer edits the form to claim on someone else's appliance**: the customer is always set from their login,
  and the eligibility check still rejects a serial that isn't theirs.
- **A partner tries to approve their own reimbursement**: refused by validation. Only the approval process can set
  Approved.
- **Someone grants guest users access by mistake**: an automated test fails the build.

---

[← A center leaves the network](09-center-leaves-the-network.md) · [All scenarios](README.md)
