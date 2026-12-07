# 4. Security model

## 4.1 Principles

- Private by default: access is granted deliberately through the role hierarchy, sharing rules, a sharing set and
  Apex managed sharing.
- Permissions come from **permission sets**, one per persona, not profiles. Profiles are minimal: standard
  internal, Customer Community User, Partner Community User, API-only integration, Read Only.
- Apex runs `with sharing` and in user mode (`WITH USER_MODE`, `as user`) unless a documented reason needs system
  mode ([4.8](#48-system-mode-exceptions)).

## 4.2 Sharing defaults (org-wide defaults)

| Object                    | Label                | Type            | Internal sharing default | External sharing default |
| ------------------------- | -------------------- | --------------- | ------------------------ | ------------------------ |
| `Account`                 | Account              | Standard        | Private                  | Private                  |
| `App_Setting__mdt`        | App Setting          | Custom metadata | —                        | —                        |
| `Asset`                   | Asset                | Standard        | ControlledByParent       | ControlledByParent       |
| `Case`                    | Case                 | Standard        | Private                  | Private                  |
| `Claim_Share_Request__e`  | Claim Share Request  | Platform event  | —                        | —                        |
| `Claim__c`                | Claim                | Custom          | Private                  | Private                  |
| `Contact`                 | Contact              | Standard        | ControlledByParent       | ControlledByParent       |
| `Error_Log__c`            | Error Log            | Custom          | Private                  | Private                  |
| `Integration_Log__c`      | Integration Log      | Custom          | Private                  | Private                  |
| `Log_Event__e`            | Log Event            | Platform event  | —                        | —                        |
| `Opportunity`             | Opportunity          | Standard        | Private                  | Private                  |
| `Part_Order__c`           | Part Order           | Custom          | Private                  | Private                  |
| `Part__c`                 | Part                 | Custom          | Read                     | Read                     |
| `Quality_Alert_Raised__e` | Quality Alert Raised | Platform event  | —                        | —                        |
| `Quality_Alert__c`        | Quality Alert        | Custom          | Private                  | Private                  |
| `Reimbursement__c`        | Reimbursement        | Custom          | Private                  | Private                  |
| `SLA_Setting__mdt`        | SLA Setting          | Custom metadata | —                        | —                        |
| `Service_Area__c`         | Service Area         | Custom          | Read                     | Read                     |
| `Warranty_Rule__mdt`      | Warranty Rule        | Custom metadata | —                        | —                        |
| `Work_Order_Part__c`      | Work Order Part      | Custom          | ControlledByParent       | ControlledByParent       |
| `Work_Order_Update__e`    | Work Order Update    | Platform event  | —                        | —                        |
| `Work_Order__c`           | Work Order           | Custom          | ControlledByParent       | ControlledByParent       |

Notes:

- Account Private forces Case and Opportunity to Private (a child can't be more open than Account).
- Asset is Controlled by Parent because sharing sets can't target Asset; customers see their assets through their
  account.
- Contact is Controlled by Parent, so technicians are visible to whoever can see their service center.
- The scratch org definition sets the same defaults (`objectSettings`), so fresh CI orgs start correct.

## 4.3 Role hierarchy

```mermaid
flowchart TB
  CEO --> SOD[Service Operations Director]
  SOD --> RSM[Regional Service Manager]
  RSM --> SA[Support Agent]
  CFO --> FM[Finance Manager]
  COO --> QM[Quality Manager]
  SOD -.-> PR[Partner roles<br/>one per service center account]
```

- `CEO`, `CFO` and `COO` are the org's sample roles. The five `VE_*` roles are in source.
- Partner roles are created by Salesforce under the partner account owner's role (Service Operations Director), so
  service operations see partner work through the hierarchy.
- **Account Role Optimization is off** (`SharingSettings.enableAccountRoleOptimization = false`). With it on, a
  center's first partner user gets a per-user role, and "share to the center's role group" would share with nobody.

## 4.4 Queues and groups

| Name                        | Type         | Object             | Members                                     | Used for                           |
| --------------------------- | ------------ | ------------------ | ------------------------------------------- | ---------------------------------- |
| `Claim_Intake`              | Queue        | `Claim__c`         | Support Agent role and subordinates         | Owner of every portal-raised claim |
| `Regional_Service_Managers` | Queue        | `Reimbursement__c` | Regional Service Manager role               | First approval step                |
| `Finance_Approvers`         | Queue        | `Reimbursement__c` | Finance Manager role                        | Second approval step               |
| `Service_Escalations`       | Public group | —                  | Added by admins (regional service managers) | SLA breach bell notifications      |

## 4.5 Sharing rules and sharing set

| Object             | Rule                             | Criteria / source            | Shared with                           | Access |
| ------------------ | -------------------------------- | ---------------------------- | ------------------------------------- | ------ |
| Account            | `Service_Centers_to_Service_Ops` | Record type = Service Center | Service Operations Director and below | Read   |
| `Reimbursement__c` | `Submitted_To_Regional_Managers` | Status ≠ Draft               | Regional Service Manager role         | Read   |
| `Reimbursement__c` | `Submitted_To_Finance`           | Status ≠ Draft               | Finance Manager role                  | Edit   |
| `Quality_Alert__c` | `All_Alerts_To_Quality`          | Owner-based                  | Quality Manager role and below        | Edit   |

**Sharing set `Customer_Own_Records`** (Customer Community User profile): Account where `Id` = the user's account,
and `Claim__c` where `Customer__c` = the user's account, both Read. Customers therefore also see claims an agent
raised for them.

## 4.6 Apex managed sharing (`Claim__c`)

| Aspect                         | Design                                                                                                                                                                |
| ------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Row cause                      | `Service_Center__c` ("Assigned Service Center")                                                                                                                       |
| Target                         | The `RoleAndSubordinates` group of the center's top partner role: one share per claim covers all current and future partner users                                     |
| Access                         | Edit                                                                                                                                                                  |
| When                           | After insert/update of a claim whose center changed (`ClaimSharingService.syncShares`)                                                                                |
| Change of center               | Only rows with this row cause are replaced. Owner and Manual shares are never touched                                                                                 |
| Portal users                   | Shares can't be inserted in a portal user's transaction, so `Claim_Share_Request__e` is published and `ClaimShareRequestTrigger` shares as the Automated Process user |
| Claim owner                    | Portal-raised claims are owned by `Claim_Intake`: records owned by a high-volume portal user can't take Apex shares                                                   |
| Repair                         | `ClaimShareRecalcBatch` nightly at 3:00: adds missing shares, deletes wrong or stale ones, leaves correct ones                                                        |
| Partners' view of the customer | Formula fields `Product_Name__c` and `Asset_Serial__c` show the appliance without sharing the customer's account or asset                                             |

## 4.7 Permission sets

| Permission set             | Label                    | Description                                                                                                                                                                                                                      |
| -------------------------- | ------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `VoltEdge_Admin`           | VoltEdge Admin           | Full access to VoltEdge objects (developers/admins).                                                                                                                                                                             |
| `VoltEdge_Customer_Portal` | VoltEdge Customer Portal | Portal customers: register their appliances and raise claims on them. Record access comes from sharing sets.                                                                                                                     |
| `VoltEdge_Data_Load`       | VoltEdge Data Load       | Temporary, for bulk data loads: bypasses all trigger handlers. Remove after the load.                                                                                                                                            |
| `VoltEdge_ERP_Integration` | VoltEdge ERP Integration | For the ERP integration user only: post shipment updates to Part Orders and write inbound logs. View All on Part Order because the integration must find every order regardless of owner (Modify All would also require Delete). |
| `VoltEdge_Finance`         | VoltEdge Finance         | Reviews and approves reimbursements.                                                                                                                                                                                             |
| `VoltEdge_Read_Only`       | VoltEdge Read Only       | View-only access to every VoltEdge record, for demo visitors and auditors. Cannot create, edit or delete.                                                                                                                        |
| `VoltEdge_Service_Manager` | VoltEdge Service Manager | Assigns claims, dispatches technicians, orders parts.                                                                                                                                                                            |
| `VoltEdge_Support_Agent`   | VoltEdge Support Agent   | Intake and triage of warranty claims.                                                                                                                                                                                            |
| `VoltEdge_Technician`      | VoltEdge Technician      | Updates assigned work orders and parts used.                                                                                                                                                                                     |

| Object                   | Admin  | Customer_Portal | Data_Load | ERP_Integration | Finance | Read_Only | Service_Manager | Support_Agent | Technician |
| ------------------------ | ------ | --------------- | --------- | --------------- | ------- | --------- | --------------- | ------------- | ---------- |
| `Account`                |        | R               |           |                 |         | RV        |                 |               |            |
| `Asset`                  |        | CRE             |           |                 |         | RV        |                 |               |            |
| `Claim_Share_Request__e` |        | CR              |           |                 |         |           |                 |               | CR         |
| `Claim__c`               | CREDVM | CR              |           |                 | R       | RV        | CRE             | CRE           | R          |
| `Contact`                |        | R               |           |                 |         | RV        |                 |               |            |
| `Error_Log__c`           | CREDVM |                 |           |                 |         |           |                 |               |            |
| `Integration_Log__c`     | CREDVM |                 |           | CR              |         |           |                 |               |            |
| `Part_Order__c`          | CREDVM |                 |           | REV             |         | RV        | CRE             | R             | R          |
| `Part__c`                | CREDVM |                 |           |                 | R       | RV        | R               | R             | R          |
| `Product2`               |        | R               |           |                 |         |           |                 |               |            |
| `Quality_Alert__c`       | CREDVM |                 |           |                 |         | RV        | R               |               |            |
| `Reimbursement__c`       | CREDVM |                 |           |                 | RE      | RV        | R               |               | CRE        |
| `Service_Area__c`        | CREDVM |                 |           |                 |         | RV        | CRE             | R             |            |
| `Work_Order_Part__c`     | CREDVM |                 |           |                 | R       | RV        | CRED            |               | CRED       |
| `Work_Order_Update__e`   | R      |                 |           |                 |         | R         | R               |               |            |
| `Work_Order__c`          | CREDVM |                 |           |                 | R       | RV        | CRED            | R             | RE         |

| Apex class                  | Granted to                        |
| --------------------------- | --------------------------------- |
| `CustomerPortalController`  | Customer_Portal, Technician       |
| `DispatchConsoleController` | Admin, Read_Only, Service_Manager |
| `ErpShipmentResource`       | ERP_Integration                   |
| `PaidRepairQuoteService`    | Customer_Portal                   |

Legend: C create, R read, E edit, D delete, V view all, M modify all. The Admin permission set adds VoltEdge
objects on top of the System Administrator profile, which already covers standard objects. Record type visibility
(`Service_Center`, `Technician`, `PersonAccount`) is granted through permission sets.

Other grants:

- External Credential principal `Supabase_ERP` (callouts): Admin and Service Manager. Not Read Only, so the demo
  viewer's stock checks fail and are logged.
- Custom permission `Bypass_Triggers`: Data Load only, assigned temporarily during bulk loads.
- `Claim_Share_Request__e` create: Customer Portal and Technician. Without it, `EventBus.publish` returns an error
  instead of throwing.

## 4.8 System-mode exceptions

Every place Apex deliberately ignores the running user's access:

| Where                                                 | Mode                                    | Why                                                                                    |
| ----------------------------------------------------- | --------------------------------------- | -------------------------------------------------------------------------------------- |
| `ClaimEligibilityService` asset and duplicate queries | `WITH SYSTEM_MODE`                      | Duplicates must count claims the submitter can't see, or the same repair is paid twice |
| `ClaimSharingService`                                 | `without sharing`                       | The running user (customer, integration user) can't see other share rows               |
| `PaidRepairQuoteService`                              | `without sharing` + own ownership check | Customers only have Read on claims; the write is guarded in code                       |
| `WorkOrderService`                                    | System-mode DML                         | The claim's editor may not have create access on work orders                           |
| `DispatchConsoleController.openJobCounts`             | System mode                             | A technician's load includes work orders the manager can't see                         |
| `DispatchConsoleController.getPartStock` logs         | `insert as system`                      | The audit trail must not depend on the manager's create access to logs                 |
| `ClaimTriggerHandler.ownPortalClaimsByIntakeQueue`    | `WITH SYSTEM_MODE` (queue lookup)       | Portal users can't query queues                                                        |
| `ErpShipmentResource` update                          | Small `without sharing` inner class     | `update as system` alone still applies sharing in a `with sharing` class               |
| `ErrorLogger` persist                                 | Event trigger (Automated Process)       | Logs are written regardless of the failing user's access                               |

## 4.9 Experience Cloud security

- Both sites are login-only (`isAvailableToGuests: false`). Self-registration and welcome emails are off.
- Secure guest access is on. Guest profiles have no object permissions, Apex classes, API access or flows;
  `GuestAccessTest` fails CI if any are granted.
- The customer is never taken from client input: `raiseClaim` overwrites `Customer__c` with the user's account, and
  eligibility still rejects a serial that isn't the customer's.

## 4.10 Integration security

- The ERP secret key lives only in the External Credential principal, entered in Setup. The Named Credential holds
  the URL only. Supabase RLS is on with no policies, so the public key reads nothing.
- Inbound calls use a dedicated Salesforce Integration user (API-only profile, `VoltEdge_ERP_Integration`): read
  part orders, update shipment fields, write logs. View All instead of Modify All, which would also grant delete.
- The Edge Function's caller secret is generated in Postgres Vault and checked by `check_sync_secret()`.
- CI uses JWT bearer flow with a classic Connected App. The private key is a GitHub secret, written to the runner's
  temp folder and deleted at the end of the job.

---

[← Data model](03-data-model.md) · [All sections](README.md) · [Automation design →](05-automation-design.md)
