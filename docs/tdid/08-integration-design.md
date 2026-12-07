# 8. Integration design

## 8.1 Interface catalogue

| ID     | Interface        | Direction | Pattern                         | Trigger                            | Endpoint                                                                                   |
| ------ | ---------------- | --------- | ------------------------------- | ---------------------------------- | ------------------------------------------------------------------------------------------ |
| INT-01 | Stock check      | SF → ERP  | Request/reply, synchronous      | Manager clicks "Check stock"       | `GET /rest/v1/stock?select=warehouse,on_hand,reserved&order=warehouse&part_code=eq.{code}` |
| INT-02 | Place part order | SF → ERP  | Fire-and-forget, async, retried | `Part_Order__c` inserted (Pending) | `POST /rest/v1/rpc/place_part_order`                                                       |
| INT-03 | Shipment update  | ERP → SF  | Push with outbox, retried       | ERP ships or delivers an order     | `POST /services/apexrest/erp/shipment`                                                     |

## 8.2 Authentication and configuration

| Interface      | Salesforce side                                                                                                                                                                                                          | ERP side                                                                                                                                                                               |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| INT-01, INT-02 | Named Credential `Supabase_ERP` (URL only) + External Credential `Supabase_ERP` (custom header `apikey: {!$Credential.Supabase_ERP.SecretKey}`; "Allow Formulas in HTTP Header" on). Principal access via permission set | Supabase secret key (`sb_secret_…`) bypasses RLS. Tables have RLS on and no policies; `place_part_order` execute revoked from anon/authenticated                                       |
| INT-03         | Integration user (Salesforce Integration licence, `VoltEdge_ERP_Integration`), OAuth 2.0 client credentials flow through a connected app                                                                                 | Edge Function `sync-shipments` holds the client id/secret as Supabase secrets; its own caller secret is in Vault, checked by `check_sync_secret()`; deployed with `verify_jwt = false` |

No endpoint, key or secret is in source control.

## 8.3 INT-01 Stock check

- Called by `DispatchConsoleController.getPartStock(partCode)` → `ErpClient.getStock`. Not cacheable: stock is live.
- Response: list of `{ warehouse, on_hand, reserved }`; the console shows available = on_hand − reserved per
  warehouse (CHN, DEL, MUM).
- Errors: `ErpException` → "ERP stock check failed: …" toast. Every call is written to `Integration_Log__c` with
  `insert as system` after the callout.

## 8.4 INT-02 Place part order

**Request** (JSON body to the Postgres function):

```json
{
  "p_order_ref": "3f2b9c1e-…",
  "p_part_code": "P-AC-COMP",
  "p_quantity": 1,
  "p_warehouse": "DEL",
  "p_sf_work_order_id": "a09…"
}
```

**Response**: `{ "order_ref", "status": "Confirmed" | "Backordered", "warehouse", "available", "replayed" }`.
`replayed: true` means the order already existed and nothing new was reserved.

**ERP processing** (`place_part_order`, one transaction): lock the stock row → return the existing order if
`order_ref` exists → reserve if available (`reserved <= on_hand` enforced by CHECK) → insert the order as Confirmed,
or Backordered when stock is short.

**Salesforce processing** (`PartOrderSubmitQueueable`):

| Outcome                | Action                                                                                   |
| ---------------------- | ---------------------------------------------------------------------------------------- |
| 2xx                    | Part order status from the response (Confirmed / Backordered)                            |
| Timeout, 408, 429, 5xx | Retry with a delayed Queueable after 2, 4, 8 minutes, up to `Max_Callout_Retries__c` (3) |
| Other 4xx              | Status Failed at once; logged                                                            |
| Retries exhausted      | Status Failed; logged                                                                    |
| Uncaught exception     | `AsyncFailureFinalizer` logs it with the job id                                          |

Limits: 50 orders per run, the rest chained. Logs are inserted after the last callout (no callout after DML).

## 8.5 INT-03 Shipment update

**Request** (from the Edge Function):

```json
{ "order_ref": "3f2b9c1e-…", "status": "Shipped" | "Delivered", "tracking_number": "…" }
```

**Responses** (`ErpShipmentResource`):

| Code          | Meaning                                    | ERP outbox treats it as |
| ------------- | ------------------------------------------ | ----------------------- |
| 200           | Applied, or "already applied" for a repeat | Synced                  |
| 400           | Bad payload                                | Give up                 |
| 404           | Unknown `order_ref`                        | Give up                 |
| 409           | Out of order (status would go backwards)   | Synced                  |
| 5xx / network | Salesforce problem                         | Retry (up to 10 times)  |

Status only moves forward: Confirmed → Shipped → Delivered. Every call is logged in `Integration_Log__c`
(direction Inbound).

**Outbox** (Supabase): each `shipments` row carries `sf_synced_at`, `sf_attempts`, `sf_last_error`. A database
trigger calls the Edge Function when a shipment changes, and pg_cron calls it every 5 minutes for anything not yet
synced.

```mermaid
sequenceDiagram
  participant DB as Postgres (shipments)
  participant FN as Edge Function sync-shipments
  participant SF as Salesforce /erp/shipment
  DB->>FN: trigger on change / pg_cron every 5 min
  FN->>SF: OAuth client credentials → token
  FN->>SF: POST {order_ref, status, tracking_number}
  SF-->>FN: 200 / 409 → mark synced · 400/404 → give up · 5xx → retry later
  FN->>DB: update sf_synced_at / sf_attempts / sf_last_error
```

## 8.6 ERP data model (Supabase)

Migrations in `supabase/migrations`: `erp_schema`, `place_part_order`, `shipment_sync_outbox`. Seed: `supabase/seed.sql`.

| Table         | Key columns                                                                                                   | Constraints                                                        |
| ------------- | ------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| `parts`       | `part_code` (PK), name, unit_cost, compatible_families, active                                                | unit_cost ≥ 0                                                      |
| `stock`       | (`part_code`, `warehouse`) PK, on_hand, reserved                                                              | warehouse ∈ CHN/DEL/MUM; on_hand, reserved ≥ 0; reserved ≤ on_hand |
| `part_orders` | id, **`order_ref` UNIQUE**, part_code, quantity, warehouse, status, sf_work_order_id                          | status ∈ Confirmed/Backordered/Shipped/Delivered/Cancelled         |
| `shipments`   | id, part_order_id (unique), carrier, tracking_number (unique), status, shipped_at, delivered_at, sync columns | status ∈ In Transit/Delivered                                      |

## 8.7 Mapping

| Salesforce (`Part_Order__c`)                     | ERP                                                          |
| ------------------------------------------------ | ------------------------------------------------------------ |
| `Order_Ref__c` (UUID, set once in before insert) | `part_orders.order_ref`                                      |
| `Part__r.ERP_Part_Code__c`                       | `part_code`                                                  |
| `Quantity__c`                                    | `quantity`                                                   |
| `Warehouse__c`                                   | `warehouse`                                                  |
| `Work_Order__c`                                  | `sf_work_order_id`                                           |
| `Status__c`                                      | `status` (plus Pending, Sent, Failed on the Salesforce side) |
| `Tracking_Number__c`                             | `shipments.tracking_number`                                  |
| `Retry_Count__c`                                 | — (Salesforce retry counter)                                 |

---

[← User interface design](07-ui-design.md) · [All sections](README.md) ·
[Asynchronous processing →](09-async-and-scheduling.md)
