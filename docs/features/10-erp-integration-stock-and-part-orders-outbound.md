# 10. ERP integration: stock and part orders (outbound)

**What it does.** The dispatcher checks live stock for a part across warehouses. Part orders are sent to the ERP,
which reserves stock or backorders it.

**How it's built.**

- **ERP mock**: Supabase (Postgres) with tables for parts, stock, orders and shipments.
  - `place_part_order` is a Postgres function, so "lock the stock row → check for an existing order → reserve →
    insert" is one atomic transaction.
  - `order_ref` is UNIQUE.
  - `reserved <= on_hand` is a CHECK constraint.
  - RLS is on with zero policies, so the public key can read nothing.
- **Salesforce side**:
  - `ErpClient` calls through the `Supabase_ERP` **Named Credential**. The secret lives in an **External
    Credential**, typed into Setup, never in source.
  - A `Part_Order__c` gets its `Order_Ref__c` (the idempotency key), Pending status and warehouse in before insert
    (`PartOrderTriggerHandler`).
  - After insert, it's sent asynchronously by `PartOrderSubmitQueueable`, 50 orders per run, chaining for the rest.
  - **Retries**: timeout, 408, 429 and 5xx retry with backoff of 2, 4 and 8 minutes (delayed Queueable), up to
    `App_Setting__mdt.Max_Callout_Retries__c`. Other 4xx fail at once.
  - Every call is recorded in `Integration_Log__c`. The logs are held in memory and inserted after the last callout.
- The stock check is a direct, non-cached `@AuraEnabled` call from the parts panel.

**Other options.**

- Call the ERP synchronously from the trigger or the UI.
- `@future` methods.
- Platform events plus an external subscriber.
- MuleSoft or another middleware.
- External Objects (Salesforce Connect) for stock.
- Endpoint and key in Custom Settings or code.

**Why this one.**

- Callouts aren't allowed in triggers, and a slow ERP shouldn't block the user's save. Hence Queueable: it supports
  chaining, delays and job ids, and it can carry state, unlike `@future`.
- **Idempotency is enforced by the database** (UNIQUE `order_ref`), not just by code. A retry after a timeout can
  never double-order, even if the first call actually succeeded. That's what makes retries safe.
- **Atomic reservation in Postgres**: two orders for the last unit queue on the row lock. One is confirmed, the
  other backordered (tested live).
- Named plus External Credentials keep secrets out of git and let a permission set control who may call the ERP.
- MuleSoft would be the enterprise choice. It's overkill for one system and adds cost.
- Salesforce Connect would make stock look like a Salesforce object, but order placement still needs a transactional
  call.
- **Platform rule handled**: no callout after uncommitted DML, so logs are written after the callouts.

---

[← Work orders and the dispatch console](09-work-orders-and-the-dispatch-console.md) · [All features](README.md) · [ERP integration: shipment updates (inbound) →](11-erp-integration-shipment-updates-inbound.md)
