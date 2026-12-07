# 11. ERP integration: shipment updates (inbound)

**What it does.** When the ERP ships or delivers a part, the Salesforce part order updates within seconds, with
tracking.

**How it's built.**

- **Apex REST** endpoint `/services/apexrest/erp/shipment` (`ErpShipmentResource`):
  - Status only moves forward: Confirmed → Shipped → Delivered.
  - A repeat returns 200 "already applied", an out-of-order event 409, an unknown ref 404, a bad payload 400.
  - Every call is logged.
- **Dedicated integration user**: Salesforce Integration licence, API-only profile, and `VoltEdge_ERP_Integration`.
  It can read part orders and write shipment fields only.
- **Outbox pattern in Supabase**:
  - Each shipment row tracks `sf_synced_at`, `sf_attempts` and `sf_last_error`.
  - A database trigger calls the `sync-shipments` Edge Function on change, and pg_cron calls it every 5 minutes, so
    failures heal themselves.
  - The Edge Function logs in with OAuth client credentials.
- The secret for calling the Edge Function is generated in Postgres Vault and never appears in code or logs.

**Other options.**

- Salesforce polls the ERP on a schedule.
- The ERP writes through the standard REST API (PATCH on `Part_Order__c`).
- Platform event published by the ERP.
- A fire-and-forget webhook with no outbox.

**Why this one.**

- Push is near real time. Polling wastes API calls and adds delay.
- A **custom endpoint** keeps a narrow contract: the ERP can only report shipment status, never edit arbitrary
  fields. It also validates the order of events.
- **Idempotent and order-aware responses** make retries safe.
- The **outbox** guarantees delivery. A plain webhook loses updates whenever Salesforce is unreachable.
- A least-privilege integration user limits the damage if the credential leaks.

---

[← ERP integration: stock and part orders (outbound)](10-erp-integration-stock-and-part-orders-outbound.md) · [All features](README.md) · [Customer portal →](12-customer-portal.md)
