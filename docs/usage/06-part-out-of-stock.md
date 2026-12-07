# 6. Part out of stock

**Situation.** An AC in Delhi needs an Inverter Compressor. The service manager checks stock in the Dispatch Console:
**Chennai 5 · Delhi 0 · Mumbai 4**.

## Step by step

| #   | Who / what       | Does                                                                                                                        | Detail                                                                                                                           |
| --- | ---------------- | --------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| 1   | Service manager  | Checks stock in the parts panel.                                                                                            | Live call to the ERP. Every call is recorded in Integration Log.                                                                 |
| 2   | Service manager  | Creates a **Part Order** for the work order (Inverter Compressor, quantity 1) and sets the work order to Waiting for Parts. | On save the order gets a unique **order reference**, status **Pending**, and a warehouse from the center's region (North → DEL). |
| 3   | System           | Sends the order to the ERP a moment later, in the background.                                                               | The user's save never waits for the ERP.                                                                                         |
| 4   | ERP              | Locks the stock row, sees 0 in DEL, and records the order as **Backordered**.                                               | Reserving stock and creating the order is one database transaction, so two orders can't both take the last unit.                 |
| 5   | Salesforce       | The part order shows **Backordered**.                                                                                       | The manager can see why the repair is waiting.                                                                                   |
| 6   | ERP (days later) | Stock arrives. The warehouse ships the order.                                                                               | The shipment is written to the ERP's outbox.                                                                                     |
| 7   | ERP → Salesforce | Within seconds, the part order shows **Shipped** with a tracking number, then **Delivered**.                                | The ERP calls a Salesforce endpoint as a dedicated integration user who can only update shipment fields.                         |
| 8   | Technician       | Gets the part and completes the repair.                                                                                     | As in [scenario 2](02-in-warranty-repair.md).                                                                                    |

## What makes it reliable

- **Safe to retry.** If the ERP times out or answers 5xx, Salesforce retries after 2, then 4, then 8 minutes. The ERP
  rejects a second order with the same reference, so a retry can never order twice, even if the first call actually
  got through.
- **Wrong requests fail fast.** A 4xx error (other than 408 or 429) means the request itself is wrong, so it's marked
  Failed straight away instead of retrying.
- **Updates can't go backwards.** Shipped can't overwrite Delivered. A repeated update answers "already applied", an
  out-of-order one is refused, and an unknown order reference is refused.
- **Nothing gets lost.** If Salesforce is unreachable when the part ships, the ERP keeps the update in its outbox and
  retries every 5 minutes until it's delivered.

---

[← Missed repair deadline](05-missed-repair-deadline.md) · [All scenarios](README.md) ·
[Large repair bill →](07-large-repair-bill.md)
