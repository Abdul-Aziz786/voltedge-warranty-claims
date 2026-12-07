# 3. Data model

## 3.1 Entity relationship diagram

```mermaid
erDiagram
    ACCOUNT_PERSON ||--o{ ASSET : owns
    PRODUCT2 ||--o{ ASSET : "model of"
    ASSET ||--o{ CLAIM : "claimed on"
    ACCOUNT_PERSON ||--o{ CLAIM : raises
    ACCOUNT_CENTER ||--o{ CLAIM : "assigned to"
    ACCOUNT_CENTER ||--o{ CONTACT_TECH : employs
    ACCOUNT_CENTER ||--o{ SERVICE_AREA : covers
    CLAIM ||--|{ WORK_ORDER : "master-detail"
    CONTACT_TECH ||--o{ WORK_ORDER : "works on"
    WORK_ORDER ||--o{ WORK_ORDER_PART : "master-detail"
    PART ||--o{ WORK_ORDER_PART : "master-detail"
    WORK_ORDER ||--o{ PART_ORDER : "orders from ERP"
    PART ||--o{ PART_ORDER : for
    WORK_ORDER ||--o{ REIMBURSEMENT : "billed by"
    ACCOUNT_CENTER ||--o{ REIMBURSEMENT : submits
    PRODUCT2 ||--o{ QUALITY_ALERT : "raised for"
    PART_ORDER ||--o{ INTEGRATION_LOG : "logged by"
```

`ACCOUNT_PERSON` is a Person Account (customer). `ACCOUNT_CENTER` is a business Account with record type
`Service_Center`. `CONTACT_TECH` is a Contact with record type `Technician`.

## 3.2 Objects

| Object                   | Kind     | Role                                                                        | Volume driver        |
| ------------------------ | -------- | --------------------------------------------------------------------------- | -------------------- |
| Account (Person)         | Standard | Customer                                                                    | Customers            |
| Account (Service Center) | Standard | Repair company; capacity, region, active flag                               | Tens                 |
| Contact (Technician)     | Standard | Technician; skills, daily job limit                                         | Hundreds             |
| Product2                 | Standard | Appliance model; family drives warranty rules                               | Tens                 |
| Asset                    | Standard | One physical unit: serial, purchase date, warranty end, manufacturing batch | Units sold (largest) |
| `Claim__c`               | Custom   | The core record: one repair request, its eligibility, center, SLA, quote    | Claims               |
| `Work_Order__c`          | Custom   | One repair visit; technician, status, costs                                 | ~1 per claim         |
| `Work_Order_Part__c`     | Custom   | Junction: parts used on a visit, price frozen at insert                     | Few per work order   |
| `Part__c`                | Custom   | Spare part catalogue, mirrors the ERP (`ERP_Part_Code__c`)                  | Tens                 |
| `Part_Order__c`          | Custom   | Order placed in the ERP; idempotency key, status, tracking                  | Some work orders     |
| `Reimbursement__c`       | Custom   | Service center's bill for a completed work order                            | ~1 per work order    |
| `Service_Area__c`        | Custom   | Postal code → service center                                                | Hundreds             |
| `Quality_Alert__c`       | Custom   | Failure-rate alert per product + manufacturing batch                        | Few                  |
| `Error_Log__c`           | Custom   | Errors from Apex, written via `Log_Event__e`                                | Operational          |
| `Integration_Log__c`     | Custom   | Every ERP call in and out                                                   | Per callout          |

## 3.3 Relationship decisions

| Relationship                       | Type                               | Reason                                                                                       |
| ---------------------------------- | ---------------------------------- | -------------------------------------------------------------------------------------------- |
| Work Order → Claim                 | Master-detail                      | Cascade delete, roll-ups, sharing inherited from the claim                                   |
| Work Order Part → Work Order, Part | Master-detail (junction)           | Roll-up of parts cost onto the work order                                                    |
| Reimbursement → Work Order         | Lookup                             | The reimbursement must be owned by the submitting partner user, which approval routing needs |
| Claim → Asset, Customer            | Lookup (Restrict delete)           | A claim can't lose its appliance or customer                                                 |
| Claim → Service Center             | Lookup (Set Null)                  | Removing a center doesn't delete claims                                                      |
| Asset uniqueness                   | `Serial_Key__c` unique External Id | The standard `SerialNumber` can't be made unique; copied by `AssetWarrantyService`           |
| Part order idempotency             | `Order_Ref__c` unique External Id  | Shared key with the ERP's UNIQUE `order_ref`                                                 |
| Open work order count on Account   | Number maintained by Apex          | Roll-ups can't reach work orders through Claim (grandchild)                                  |

Other decisions: Claim is custom rather than Case (custom Apex sharing row causes exist only on custom objects);
warranty is tracked on Asset rather than Entitlements. See [feature 1](../features/01-data-model.md).

## 3.4 Data dictionary (custom fields)

Standard fields are not listed. Generated from `force-app/main/default/objects`.

#### Account

| API name                  | Label                | Type     | Details                          | Flags | Description                                                          |
| ------------------------- | -------------------- | -------- | -------------------------------- | ----- | -------------------------------------------------------------------- |
| `Active_Partner__c`       | Active Partner       | Checkbox | default true                     |       |                                                                      |
| `Max_Open_Work_Orders__c` | Max Open Work Orders | Number   | 5,0                              |       | Capacity used by claim assignment.                                   |
| `Open_Work_Orders__c`     | Open Work Orders     | Number   | 5,0                              |       | Maintained by Apex; roll-ups cannot reach work orders through Claim. |
| `Region__c`               | Region               | Picklist | values: North, South, East, West |       |                                                                      |

Record types on `Account`: `Service_Center`

#### App_Setting__mdt

| API name                              | Label                            | Type   | Details | Flags | Description                                                                                                                                  |
| ------------------------------------- | -------------------------------- | ------ | ------- | ----- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| `Defect_Min_Units__c`                 | Defect Min Units                 | Number | 18,0    |       | A product batch needs at least this many registered units before the defect batch judges its failure rate (1 failure in 1 unit is not 100%). |
| `Defect_Rate_Threshold__c`            | Defect Rate Threshold (%)        | Number | 18,2    |       |                                                                                                                                              |
| `Max_Callout_Retries__c`              | Max Callout Retries              | Number | 18,2    |       |                                                                                                                                              |
| `Reimbursement_Auto_Approve_Limit__c` | Reimbursement Auto Approve Limit | Number | 18,2    |       |                                                                                                                                              |

#### Asset

| API name                 | Label               | Type | Details   | Flags               | Description                                                        |
| ------------------------ | ------------------- | ---- | --------- | ------------------- | ------------------------------------------------------------------ |
| `Dealer_Name__c`         | Dealer Name         | Text | length 80 |                     |                                                                    |
| `Manufacturing_Batch__c` | Manufacturing Batch | Text | length 20 |                     |                                                                    |
| `Serial_Key__c`          | Serial Key          | Text | length 40 | Unique, External Id | Unique copy of Serial Number; the standard field cannot be unique. |
| `Warranty_End_Date__c`   | Warranty End Date   | Date |           |                     |                                                                    |

#### Claim_Share_Request__e

| API name       | Label     | Type         | Details       | Flags | Description                   |
| -------------- | --------- | ------------ | ------------- | ----- | ----------------------------- |
| `Claim_Ids__c` | Claim Ids | LongTextArea | length 131072 |       | Comma-separated Claim__c Ids. |

#### Claim__c

| API name                 | Label               | Type             | Details                                                                                                 | Flags    | Description                                                                                                                                                                                                     |
| ------------------------ | ------------------- | ---------------- | ------------------------------------------------------------------------------------------------------- | -------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Asset_Serial__c`        | Serial Number       | Formula (Text)   | formula: `Asset__r.SerialNumber`                                                                        |          | Appliance serial number, for users who can't open the customer's asset (partners need it on site).                                                                                                              |
| `Asset__c`               | Asset               | Lookup           | → `Asset` (Restrict)                                                                                    | Required |                                                                                                                                                                                                                 |
| `Claim_Type__c`          | Claim Type          | Picklist         | values: In Warranty, Paid Repair                                                                        |          |                                                                                                                                                                                                                 |
| `Customer__c`            | Customer            | Lookup           | → `Account` (Restrict)                                                                                  | Required |                                                                                                                                                                                                                 |
| `Description__c`         | Description         | LongTextArea     | length 32768                                                                                            |          |                                                                                                                                                                                                                 |
| `Eligibility_Result__c`  | Eligibility Result  | Picklist         | values: Auto-Approved, Needs Review, Rejected                                                           |          |                                                                                                                                                                                                                 |
| `Escalated__c`           | Escalated           | Checkbox         | default false                                                                                           |          |                                                                                                                                                                                                                 |
| `Fault_Category__c`      | Fault Category      | Picklist         | values: Not Cooling, Leakage, Electrical, Noise, Physical Damage, Other                                 |          |                                                                                                                                                                                                                 |
| `Postal_Code__c`         | Postal Code         | Text             | length 10                                                                                               |          |                                                                                                                                                                                                                 |
| `Priority__c`            | Priority            | Picklist         | values: High, Medium, Low                                                                               |          |                                                                                                                                                                                                                 |
| `Product_Name__c`        | Product             | Formula (Text)   | formula: `Asset__r.Product2.Name`                                                                       |          | Appliance product, for users who can't open the customer's asset (partners). Cross-object formulas show the value regardless of access to the asset, so only this field is exposed, not the customer's account. |
| `Quote_Amount__c`        | Quote Amount        | Currency         | 16,2                                                                                                    |          | Paid repair price offered when the claim is not covered by warranty.                                                                                                                                            |
| `Quote_Status__c`        | Quote Status        | Picklist         | values: Offered, Accepted, Declined                                                                     |          | Offered by an agent; Accepted or Declined by the customer in the portal (screen flow Accept_Paid_Repair_Quote).                                                                                                 |
| `Rejection_Reason__c`    | Rejection Reason    | Picklist         | values: Out of Warranty, Excluded Fault, Duplicate, Invalid Serial                                      |          |                                                                                                                                                                                                                 |
| `SLA_Breached__c`        | SLA Breached        | Formula (Number) | formula: `IF(Escalated__c, 1, 0)`; 18,0                                                                 |          | 1 when the SLA batch escalated the claim, else 0. A number so reports can sum it: SLA compliance = 1 - breaches / claims.                                                                                       |
| `SLA_Due__c`             | SLA Due             | DateTime         |                                                                                                         |          |                                                                                                                                                                                                                 |
| `Service_Center_Name__c` | Service Center Name | Formula (Text)   | formula: `Service_Center__r.Name`                                                                       |          | For email templates: Classic merge fields can't follow the Service_Center__c lookup.                                                                                                                            |
| `Service_Center__c`      | Service Center      | Lookup           | → `Account` (SetNull)                                                                                   |          |                                                                                                                                                                                                                 |
| `Status__c`              | Status              | Picklist         | values: New, Eligibility Check, Approved, Needs Review, Rejected, Assigned, In Repair, Resolved, Closed |          |                                                                                                                                                                                                                 |

#### Contact

| API name            | Label          | Type                | Details                          | Flags | Description |
| ------------------- | -------------- | ------------------- | -------------------------------- | ----- | ----------- |
| `Active__c`         | Active         | Checkbox            | default true                     |       |             |
| `Max_Daily_Jobs__c` | Max Daily Jobs | Number              | 3,0                              |       |             |
| `Skills__c`         | Skills         | MultiselectPicklist | values: Washer, AC, Refrigerator |       |             |

Record types on `Contact`: `Technician`

#### Error_Log__c

| API name         | Label       | Type         | Details                      | Flags | Description |
| ---------------- | ----------- | ------------ | ---------------------------- | ----- | ----------- |
| `Class__c`       | Class       | Text         | length 255                   |       |             |
| `Message__c`     | Message     | LongTextArea | length 32768                 |       |             |
| `Method__c`      | Method      | Text         | length 255                   |       |             |
| `Record_Id__c`   | Record Id   | Text         | length 18                    |       |             |
| `Severity__c`    | Severity    | Picklist     | values: Error, Warning, Info |       |             |
| `Stack_Trace__c` | Stack Trace | LongTextArea | length 32768                 |       |             |
| `User__c`        | User        | Lookup       | → `User` (SetNull)           |       |             |

#### Integration_Log__c

| API name         | Label       | Type         | Details                     | Flags | Description |
| ---------------- | ----------- | ------------ | --------------------------- | ----- | ----------- |
| `Attempt__c`     | Attempt     | Number       | 2,0                         |       |             |
| `Direction__c`   | Direction   | Picklist     | values: Inbound, Outbound   |       |             |
| `Endpoint__c`    | Endpoint    | Text         | length 255                  |       |             |
| `Part_Order__c`  | Part Order  | Lookup       | → `Part_Order__c` (SetNull) |       |             |
| `Request__c`     | Request     | LongTextArea | length 32768                |       |             |
| `Response__c`    | Response    | LongTextArea | length 32768                |       |             |
| `Status_Code__c` | Status Code | Number       | 3,0                         |       |             |

#### Log_Event__e

| API name         | Label       | Type         | Details      | Flags | Description |
| ---------------- | ----------- | ------------ | ------------ | ----- | ----------- |
| `Class__c`       | Class       | Text         | length 255   |       |             |
| `Message__c`     | Message     | LongTextArea | length 32768 |       |             |
| `Method__c`      | Method      | Text         | length 255   |       |             |
| `Record_Id__c`   | Record Id   | Text         | length 18    |       |             |
| `Stack_Trace__c` | Stack Trace | LongTextArea | length 32768 |       |             |
| `User_Id__c`     | User Id     | Text         | length 18    |       |             |

#### Part_Order__c

| API name             | Label           | Type     | Details                                                                   | Flags               | Description                                                               |
| -------------------- | --------------- | -------- | ------------------------------------------------------------------------- | ------------------- | ------------------------------------------------------------------------- |
| `Order_Ref__c`       | Order Ref       | Text     | length 40                                                                 | Unique, External Id | Idempotency key shared with the ERP.                                      |
| `Part__c`            | Part            | Lookup   | → `Part__c` (SetNull)                                                     |                     |                                                                           |
| `Quantity__c`        | Quantity        | Number   | 5,0; default 1                                                            |                     |                                                                           |
| `Retry_Count__c`     | Retry Count     | Number   | 2,0; default 0                                                            |                     |                                                                           |
| `Status__c`          | Status          | Picklist | values: Pending, Sent, Failed, Confirmed, Backordered, Shipped, Delivered |                     |                                                                           |
| `Tracking_Number__c` | Tracking Number | Text     | length 60                                                                 |                     |                                                                           |
| `Warehouse__c`       | Warehouse       | Picklist | values: CHN, DEL, MUM                                                     |                     | ERP warehouse. Defaults from the service center's region when left blank. |
| `Work_Order__c`      | Work Order      | Lookup   | → `Work_Order__c` (SetNull)                                               |                     |                                                                           |

#### Part__c

| API name               | Label             | Type                | Details                          | Flags                         | Description |
| ---------------------- | ----------------- | ------------------- | -------------------------------- | ----------------------------- | ----------- |
| `Compatible_Family__c` | Compatible Family | MultiselectPicklist | values: Washer, AC, Refrigerator |                               |             |
| `ERP_Part_Code__c`     | ERP Part Code     | Text                | length 40                        | Required, Unique, External Id |             |
| `Unit_Cost__c`         | Unit Cost         | Currency            | 16,2                             |                               |             |

#### Product2

| API name        | Label      | Type | Details   | Flags               | Description |
| --------------- | ---------- | ---- | --------- | ------------------- | ----------- |
| `Model_Code__c` | Model Code | Text | length 20 | Unique, External Id |             |

#### Quality_Alert_Raised__e

| API name                 | Label               | Type   | Details   | Flags | Description |
| ------------------------ | ------------------- | ------ | --------- | ----- | ----------- |
| `Alert_Id__c`            | Alert Id            | Text   | length 18 |       |             |
| `Failure_Rate__c`        | Failure Rate        | Number | 5,2       |       |             |
| `Manufacturing_Batch__c` | Manufacturing Batch | Text   | length 20 |       |             |
| `Product_Id__c`          | Product Id          | Text   | length 18 |       |             |

#### Quality_Alert__c

| API name                 | Label               | Type     | Details                             | Flags | Description                                                                                                                         |
| ------------------------ | ------------------- | -------- | ----------------------------------- | ----- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `Claim_Count__c`         | Claim Count         | Number   | 7,0                                 |       | Units of this product and batch with at least one real failure claim (duplicates, invalid serials and excluded faults don't count). |
| `Failure_Rate__c`        | Failure Rate        | Percent  | 5,2                                 |       |                                                                                                                                     |
| `Last_Evaluated__c`      | Last Evaluated      | Date     |                                     |       | Last night the defect batch recalculated this alert.                                                                                |
| `Manufacturing_Batch__c` | Manufacturing Batch | Text     | length 20                           |       |                                                                                                                                     |
| `Product__c`             | Product             | Lookup   | → `Product2` (SetNull)              |       |                                                                                                                                     |
| `Status__c`              | Status              | Picklist | values: Open, Investigating, Closed |       |                                                                                                                                     |
| `Unit_Count__c`          | Unit Count          | Number   | 9,0                                 |       | Registered units (assets) of this product in this manufacturing batch. Failure rate = Claim_Count__c / Unit_Count__c.               |

#### Reimbursement__c

| API name            | Label          | Type               | Details                                                                             | Flags    | Description |
| ------------------- | -------------- | ------------------ | ----------------------------------------------------------------------------------- | -------- | ----------- |
| `Labor_Amount__c`   | Labor Amount   | Currency           | 16,2                                                                                |          |             |
| `Parts_Amount__c`   | Parts Amount   | Currency           | 16,2                                                                                |          |             |
| `Service_Center__c` | Service Center | Lookup             | → `Account` (Restrict)                                                              | Required |             |
| `Status__c`         | Status         | Picklist           | values: Draft, Submitted, Auto-Approved, Pending Approval, Approved, Rejected, Paid |          |             |
| `Total_Amount__c`   | Total Amount   | Formula (Currency) | formula: `Labor_Amount__c + Parts_Amount__c`; 18,2                                  |          |             |
| `Work_Order__c`     | Work Order     | Lookup             | → `Work_Order__c` (Restrict)                                                        | Required |             |

#### SLA_Setting__mdt

| API name              | Label            | Type   | Details    | Flags | Description |
| --------------------- | ---------------- | ------ | ---------- | ----- | ----------- |
| `Escalation_Email__c` | Escalation Email | Email  |            |       |             |
| `Priority__c`         | Priority         | Text   | length 255 |       |             |
| `Resolution_Hours__c` | Resolution Hours | Number | 18,2       |       |             |

#### Service_Area__c

| API name            | Label          | Type   | Details                | Flags       | Description                                          |
| ------------------- | -------------- | ------ | ---------------------- | ----------- | ---------------------------------------------------- |
| `Postal_Code__c`    | Postal Code    | Text   | length 10              | External Id | External Id so assignment queries on it are indexed. |
| `Service_Center__c` | Service Center | Lookup | → `Account` (Restrict) | Required    |                                                      |

#### Warranty_Rule__mdt

| API name                   | Label                 | Type   | Details    | Flags | Description |
| -------------------------- | --------------------- | ------ | ---------- | ----- | ----------- |
| `Duplicate_Window_Days__c` | Duplicate Window Days | Number | 18,2       |       |             |
| `Excluded_Faults__c`       | Excluded Faults       | Text   | length 255 |       |             |
| `Product_Family__c`        | Product Family        | Text   | length 255 |       |             |
| `Warranty_Months__c`       | Warranty Months       | Number | 18,2       |       |             |

#### Work_Order_Part__c

| API name        | Label      | Type               | Details                                     | Flags | Description                                                                                      |
| --------------- | ---------- | ------------------ | ------------------------------------------- | ----- | ------------------------------------------------------------------------------------------------ |
| `Line_Cost__c`  | Line Cost  | Formula (Currency) | formula: `Quantity__c * Unit_Cost__c`; 18,2 |       |                                                                                                  |
| `Part__c`       | Part       | MasterDetail       | → `Part__c`                                 |       |                                                                                                  |
| `Quantity__c`   | Quantity   | Number             | 5,0; default 1                              |       |                                                                                                  |
| `Unit_Cost__c`  | Unit Cost  | Currency           | 16,2                                        |       | Copied from Part at insert so cost history is frozen; roll-ups cannot sum cross-object formulas. |
| `Work_Order__c` | Work Order | MasterDetail       | → `Work_Order__c`                           |       |                                                                                                  |

#### Work_Order_Update__e

| API name           | Label         | Type | Details   | Flags | Description |
| ------------------ | ------------- | ---- | --------- | ----- | ----------- |
| `Change__c`        | Change        | Text | length 40 |       |             |
| `Work_Order_Id__c` | Work Order Id | Text | length 18 |       |             |

#### Work_Order__c

| API name             | Label           | Type         | Details                                                                             | Flags | Description |
| -------------------- | --------------- | ------------ | ----------------------------------------------------------------------------------- | ----- | ----------- |
| `Claim__c`           | Claim           | MasterDetail | → `Claim__c`                                                                        |       |             |
| `Completed_On__c`    | Completed On    | DateTime     |                                                                                     |       |             |
| `Labor_Hours__c`     | Labor Hours     | Number       | 4,2                                                                                 |       |             |
| `Parts_Cost__c`      | Parts Cost      | Summary      | sum of `Work_Order_Part__c.Line_Cost__c`                                            |       |             |
| `Scheduled_Start__c` | Scheduled Start | DateTime     |                                                                                     |       |             |
| `Status__c`          | Status          | Picklist     | values: Unassigned, Scheduled, Waiting for Parts, In Progress, Completed, Cancelled |       |             |
| `Technician__c`      | Technician      | Lookup       | → `Contact` (SetNull)                                                               |       |             |

## 3.5 Custom metadata records

| Record                       | Values                                                                                                                 |
| ---------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| `App_Setting.Default`        | Reimbursement_Auto_Approve_Limit__c=5000; Defect_Rate_Threshold__c=5; Max_Callout_Retries__c=3; Defect_Min_Units__c=20 |
| `SLA_Setting.High`           | Priority__c=High; Resolution_Hours__c=24; Escalation_Email__c=service-escalations@voltedge.example                     |
| `SLA_Setting.Low`            | Priority__c=Low; Resolution_Hours__c=72; Escalation_Email__c=service-escalations@voltedge.example                      |
| `SLA_Setting.Medium`         | Priority__c=Medium; Resolution_Hours__c=48; Escalation_Email__c=service-escalations@voltedge.example                   |
| `Warranty_Rule.AC`           | Product_Family__c=AC; Warranty_Months__c=12; Duplicate_Window_Days__c=30; Excluded_Faults__c=Physical Damage           |
| `Warranty_Rule.Refrigerator` | Product_Family__c=Refrigerator; Warranty_Months__c=12; Duplicate_Window_Days__c=30; Excluded_Faults__c=Physical Damage |
| `Warranty_Rule.Washer`       | Product_Family__c=Washer; Warranty_Months__c=24; Duplicate_Window_Days__c=30; Excluded_Faults__c=Physical Damage       |

| Type                 | Read by                                                                                                                          |
| -------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `Warranty_Rule__mdt` | `WarrantyRules` → `AssetWarrantyService`, `ClaimEligibilityService`                                                              |
| `SLA_Setting__mdt`   | `ClaimSlaService` (hours), `ClaimSlaEscalationBatch` (digest inbox)                                                              |
| `App_Setting__mdt`   | `Reimbursement_Auto_Approve` flow (limit), `PartOrderSubmitQueueable` (retries), `ProductDefectBatch` (threshold, minimum units) |

All are read with `getAll()` / `getInstance()`, which uses no SOQL.

## 3.6 Platform events

| Event                     | Publish behaviour    | Publisher                                        | Subscriber                                          | Purpose                                                     |
| ------------------------- | -------------------- | ------------------------------------------------ | --------------------------------------------------- | ----------------------------------------------------------- |
| `Log_Event__e`            | Publish Immediately  | `ErrorLogger`                                    | `LogEventTrigger` → `Error_Log__c`                  | Logs survive the failing transaction's rollback             |
| `Work_Order_Update__e`    | Publish After Commit | `WorkOrderTriggerHandler`                        | Dispatch Console (`lightning/empApi`)               | Live refresh of open consoles                               |
| `Claim_Share_Request__e`  | Publish After Commit | `ClaimSharingService` (portal-user transactions) | `ClaimShareRequestTrigger` (Automated Process user) | Share rows can't be inserted in a portal user's transaction |
| `Quality_Alert_Raised__e` | Publish After Commit | `ProductDefectBatch`                             | None in the org (for downstream systems)            | Announce new quality alerts                                 |

## 3.7 Data retention and volumes

- `Error_Log__c` and `Integration_Log__c` grow with activity. No automatic purge is built; see
  [limitations](16-limitations-and-future-work.md).
- The largest tables at scale are Asset and `Claim__c`. Batches read them with QueryLocators; trigger paths only
  query by Id or lookup. See [non-functional design](12-non-functional.md).

---

[← Solution architecture](02-solution-architecture.md) · [All sections](README.md) · [Security model →](04-security-model.md)
