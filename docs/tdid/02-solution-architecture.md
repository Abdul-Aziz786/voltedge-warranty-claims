# 2. Solution architecture

## 2.1 Logical architecture

```mermaid
flowchart LR
  subgraph Users
    CU[Customers]
    PU[Service center staff]
    IU[Internal users<br/>agents, managers, finance, quality]
  end

  subgraph SF[Salesforce org]
    direction TB
    subgraph EXP[Experience Cloud]
      CP[Customer portal /customers]
      PP[Partner portal /partners]
    end
    APP[Lightning app VoltEdge Service<br/>Dispatch Console]
    subgraph CORE[Business logic]
      TRG[Triggers + TriggerHandler]
      SVC[Apex services<br/>eligibility, assignment, SLA,<br/>work orders, sharing, notifications]
      DEC[Flows + approval process<br/>+ validation rules]
      ASYNC[Batches, Queueables, schedules]
    end
    DATA[(Objects + Custom Metadata)]
    EVT{{Platform events}}
    REST[Apex REST /erp/shipment]
    NC[Named + External Credential<br/>Supabase_ERP]
  end

  subgraph ERP[Supabase mock ERP]
    PG[(Postgres<br/>parts, stock, orders, shipments)]
    FN[Edge Function sync-shipments]
    CRON[pg_cron + DB trigger]
  end

  CU --> CP
  PU --> PP
  IU --> APP
  CP & PP & APP --> CORE
  CORE --> DATA
  CORE <--> EVT
  ASYNC -- callouts --> NC --> PG
  APP -- stock check --> NC
  CRON --> FN -- OAuth client credentials --> REST --> CORE
  PG --> CRON
```

## 2.2 Component overview

| Layer          | Components                                                                                                                                                                                                                                                                                                                 |
| -------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Presentation   | Lightning app `VoltEdge_Service`; Lightning page `Dispatch_Console`; LWCs `dispatchConsole`, `dispatchWorkOrderList`, `dispatchTechnicianPanel`, `dispatchPartsPanel`, `registerAppliance`, `raiseClaim`, `myClaims`; Experience sites `VoltEdge_Customers1`, `VoltEdge_Partners1`; screen flow `Accept_Paid_Repair_Quote` |
| Business logic | 8 triggers on 6 objects and 2 events; 28 Apex classes (excluding tests); 3 flows; 1 approval process; 5 validation rules                                                                                                                                                                                                   |
| Configuration  | Custom Metadata `Warranty_Rule__mdt` (3), `SLA_Setting__mdt` (3), `App_Setting__mdt` (1); custom permission `Bypass_Triggers`; custom labels                                                                                                                                                                               |
| Data           | 10 custom objects, 5 standard objects extended, 4 platform events                                                                                                                                                                                                                                                          |
| Security       | 9 permission sets, 5 roles, 3 queues, 1 public group, sharing rules on 3 objects, 1 sharing set, Apex managed sharing on `Claim__c`                                                                                                                                                                                        |
| Integration    | Named Credential + External Credential `Supabase_ERP`; Apex REST `ErpShipmentResource`; integration user; Supabase schema, function and outbox                                                                                                                                                                             |
| Messaging      | Custom notification types `Claim_Assigned`, `Claim_SLA_Breach`; Classic email templates in `VoltEdge_Customer_Emails`; message channel `DispatchSelection`                                                                                                                                                                 |
| Analytics      | 3 custom report types, 5 reports, 1 dynamic dashboard                                                                                                                                                                                                                                                                      |

## 2.3 Orgs and environments

| Environment                | Type                          | Purpose                                                        |
| -------------------------- | ----------------------------- | -------------------------------------------------------------- |
| Dev Hub (`devhub`)         | Developer Edition             | Creates scratch orgs; hosts the CI Connected App               |
| Scratch org (`voltedge`)   | Scratch, 30 days              | Development and manual testing                                 |
| CI scratch org             | Scratch, per pipeline run     | Fresh deploy and full test run on every PR, deleted afterwards |
| Demo org (`voltedge-demo`) | Developer Edition (permanent) | Showcase with seed data and a read-only demo user              |
| Supabase project           | Free tier, ap-south-1         | Mock ERP                                                       |

Details: [Deployment and environments](14-deployment-and-environments.md).

## 2.4 Licences

| Licence                          | Used by                            | Why                                                                   |
| -------------------------------- | ---------------------------------- | --------------------------------------------------------------------- |
| Salesforce                       | Internal staff, admin, demo viewer | Full CRM access, approvals, dashboards                                |
| Customer Community (high volume) | Customers                          | Cheapest at scale; customers only see their own records (sharing set) |
| Partner Community                | Service center staff               | Roles, so claims can be shared with a center's role group             |
| Salesforce Integration           | ERP integration user               | API-only, least privilege                                             |

## 2.5 Design principles

1. **Platform first.** Use a standard feature when it fits (Asset, Person Accounts, approval process, sharing sets,
   reports), and write code where the business rule needs it.
2. **Flow for single-record decisions an admin may change, or for screens. Apex for multi-record, guarded or
   heavily tested logic.**
3. **Bulk-safe by default.** Every trigger path handles 200 records with a fixed number of queries, asserted in tests.
4. **Private by default.** Records are opened up deliberately: role hierarchy, sharing rules, sharing set, Apex
   sharing. User mode in Apex unless a documented reason requires system mode.
5. **Configuration over code** for values the business changes: warranty lengths, SLA hours, thresholds and limits
   live in Custom Metadata.
6. **Side effects never break the main save.** Notifications, sharing repair and logging fail safely and are logged.
7. **Idempotent integration.** Every message to and from the ERP can be retried safely.
8. **No secrets in source.** Credentials live in External Credentials, Supabase secrets and Vault.

---

[← Introduction](01-introduction.md) · [All sections](README.md) · [Data model →](03-data-model.md)
