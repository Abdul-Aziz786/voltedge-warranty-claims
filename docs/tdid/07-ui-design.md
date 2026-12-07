# 7. User interface design

## 7.1 Internal users: Lightning app `VoltEdge_Service`

- Navigation: Accounts, Contacts, Assets, Products, Claims, **Dispatch Console** (Lightning page `Dispatch_Console`),
  Work Orders, Parts, Part Orders, Reimbursements, Service Areas, Quality Alerts, Reports, Dashboards.
- Custom tabs also exist for Error Logs, Integration Logs and Work Order Parts (reachable from App Launcher, not in
  the app's navigation).
- Standard record pages and page layouts for every object. Custom fields were added to the Account, Contact, Asset
  and Product2 layouts.
- Text shown by the LWCs comes from custom labels (`DC_*` for the console, `CP_*` for the portal), so it can be
  translated.

## 7.2 Dispatch Console

```mermaid
flowchart LR
  subgraph DC[dispatchConsole container]
    WL[dispatchWorkOrderList<br/>center picker + Unassigned queue]
    TP[dispatchTechnicianPanel<br/>skills, load, assign]
    PP[dispatchPartsPanel<br/>compatible parts, live stock]
  end
  WL -- "LMS DispatchSelection<br/>(work order, product family)" --> TP
  WL -- LMS --> PP
  EV{{Work_Order_Update__e}} -- empApi --> DC
  TP -- assignTechnician --> CTRL[DispatchConsoleController]
  WL -- getWorkOrders --> CTRL
  PP -- getCompatibleParts / getPartStock --> CTRL
  CTRL -- callout --> ERP[(ERP)]
```

| Component                 | Responsibility                                                                                                                          | Data access                                                                    |
| ------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------ |
| `dispatchConsole`         | Layout; subscribes to `/event/Work_Order_Update__e` with `lightning/empApi`; tells panels to refresh; shows a banner if streaming fails | —                                                                              |
| `dispatchWorkOrderList`   | Pick a service center; list its Unassigned work orders; publish the selection                                                           | `@AuraEnabled(cacheable)` controller methods, user mode                        |
| `dispatchTechnicianPanel` | Technicians of the center with skills and today's load; flags missing skill or full load; Assign button                                 | Controller; `assignTechnician` (not cacheable)                                 |
| `dispatchPartsPanel`      | Parts compatible with the product family; "Check stock" per part                                                                        | `getCompatibleParts` (cacheable), `getPartStock` (live, not cacheable, logged) |

**Assignment rules enforced on the server** (`assignTechnician`): `FOR UPDATE` on the work order; still Unassigned;
technician active, same center as the claim, skilled for the product family, below `Max_Daily_Jobs__c`. On success
the work order becomes Scheduled. Errors come back as readable `AuraHandledException` messages, shown as toasts.

The panels never reference each other. They communicate only through the `DispatchSelection` message channel, so
each can be tested and placed alone.

## 7.3 Experience Cloud sites

| Site                                       | Template                | URL          | Licence            | Access model                                    |
| ------------------------------------------ | ----------------------- | ------------ | ------------------ | ----------------------------------------------- |
| VoltEdge Customers (`VoltEdge_Customers1`) | Customer Service (Aura) | `/customers` | Customer Community | Sharing set `Customer_Own_Records`              |
| VoltEdge Partners (`VoltEdge_Partners1`)   | Partner Central (Aura)  | `/partners`  | Partner Community  | Apex managed sharing to the center's role group |

Both are login-only, with self-registration off. The partner site has its own navigation menu (Claims, Work
Orders, Files) and header text.

**Customer portal pages**

| Area          | Component                       | Behaviour                                                                                                        |
| ------------- | ------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| Home          | Flow `Accept_Paid_Repair_Quote` | Shows the oldest open quote, if any                                                                              |
| Register      | `registerAppliance`             | `lightning-record-edit-form` for Asset; account from the logged-in user                                          |
| Raise a claim | `raiseClaim`                    | `lightning-record-edit-form` for `Claim__c`; customer forced to the user's account; file upload panel after save |
| My claims     | `myClaims`                      | `CustomerPortalController.getMyClaims` (user mode); refreshes after a new claim                                  |
| Object pages  | Template list and record pages  | Claims, assets                                                                                                   |

**Partner portal pages**: home lists the center's claims (`myClaims`, same controller, Apex sharing decides);
standard list and record pages for claims, work orders and reimbursements; a Reimbursements related list on the
work order.

## 7.4 Notifications seen by users

| Channel                                                           | Content                                           | Recipients                             |
| ----------------------------------------------------------------- | ------------------------------------------------- | -------------------------------------- |
| Email (Classic HTML templates, folder `VoltEdge_Customer_Emails`) | Claim assigned, claim rejected, paid repair quote | Customer (PersonContact)               |
| Bell / mobile `Claim_Assigned`                                    | New claim for your center                         | Center's active partner users          |
| Bell / mobile `Claim_SLA_Breach`                                  | Claim past its deadline                           | Claim owner, Service Escalations group |
| Plain-text email digest                                           | All breaches in one run, per priority inbox       | `SLA_Setting__mdt.Escalation_Email__c` |
| Approval emails / mobile                                          | Reimbursement awaiting approval                   | Approval queue members                 |

---

[← Apex design](06-apex-design.md) · [All sections](README.md) · [Integration design →](08-integration-design.md)
