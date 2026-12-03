# Data Model — DRAFT (Phase 1, for review)

Rule used: **standard object if it fits, custom only where it earns its place.**

## ERD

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
```

`ACCOUNT_PERSON` = Person Account (customer). `ACCOUNT_CENTER` = Business Account, record type Service Center.
`CONTACT_TECH` = Contact, record type Technician.

---

## Standard objects

### Account

| Record type                | Use                                                         |
| -------------------------- | ----------------------------------------------------------- |
| `PersonAccount` (Customer) | End customer. Becomes a Customer Community user in Phase 7. |
| `Service_Center`           | Authorized repair partner. Partner-enabled in Phase 7.      |

Custom fields (Service Center only):

| Field                     | Type     | Notes                                                                  |
| ------------------------- | -------- | ---------------------------------------------------------------------- |
| `Max_Open_Work_Orders__c` | Number   | Capacity used by assignment                                            |
| `Open_Work_Orders__c`     | Number   | Maintained by Apex (not roll-up: Work Order is a grandchild via Claim) |
| `Active_Partner__c`       | Checkbox | Excluded from assignment when false                                    |
| `Region__c`               | Picklist | North / South / East / West                                            |

### Contact (record type `Technician`)

| Field               | Type                  | Notes                    |
| ------------------- | --------------------- | ------------------------ |
| `Skills__c`         | Multi-select picklist | Washer, AC, Refrigerator |
| `Active__c`         | Checkbox              |                          |
| `Max_Daily_Jobs__c` | Number                | Used by dispatch console |

### Product2 (product model, e.g. "VoltEdge AC 1.5T Inverter")

| Field           | Type                          | Notes                                                    |
| --------------- | ----------------------------- | -------------------------------------------------------- |
| `Family` (std)  | Picklist                      | Washer, AC, Refrigerator — key into `Warranty_Rule__mdt` |
| `Model_Code__c` | Text(20), Unique, External Id |                                                          |

### Asset (registered product = one physical unit)

| Field                           | Type                      | Notes                                           |
| ------------------------------- | ------------------------- | ----------------------------------------------- |
| `SerialNumber` (std)            | Text                      | Marked unique via `Serial_Key__c`               |
| `Serial_Key__c`                 | Text, Unique, External Id | Copy of serial; std field can't be unique       |
| `PurchaseDate` (std)            | Date                      |                                                 |
| `AccountId`, `Product2Id` (std) | Lookup                    |                                                 |
| `Warranty_End_Date__c`          | Date                      | Set by Apex from `Warranty_Rule__mdt` on insert |
| `Manufacturing_Batch__c`        | Text(20)                  | Used by defect detection                        |
| `Dealer_Name__c`                | Text                      |                                                 |

---

## Custom objects

### Claim__c — the core record

| Field                    | Type                                           | Notes                                                                                                   |
| ------------------------ | ---------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| Name                     | Auto Number `CLM-{000000}`                     |                                                                                                         |
| `Customer__c`            | Lookup(Account), required                      |                                                                                                         |
| `Asset__c`               | Lookup(Asset), required                        |                                                                                                         |
| `Service_Center__c`      | Lookup(Account), filtered to Service Center RT | Drives Apex sharing                                                                                     |
| `Fault_Category__c`      | Picklist                                       | Not Cooling, Leakage, Electrical, Noise, Physical Damage, Other                                         |
| `Description__c`         | Long Text                                      |                                                                                                         |
| `Status__c`              | Picklist                                       | New → Eligibility Check → Approved / Needs Review / Rejected → Assigned → In Repair → Resolved → Closed |
| `Eligibility_Result__c`  | Picklist                                       | Auto-Approved, Needs Review, Rejected                                                                   |
| `Rejection_Reason__c`    | Picklist                                       | Out of Warranty, Excluded Fault, Duplicate, Invalid Serial                                              |
| `Claim_Type__c`          | Picklist                                       | In Warranty, Paid Repair                                                                                |
| `Quote_Amount__c`        | Currency                                       | Paid repair price offered on a rejected claim                                                           |
| `Quote_Status__c`        | Picklist                                       | Offered, Accepted, Declined (customer answers in the portal)                                            |
| `SLA_Breached__c`        | Formula (Number)                               | 1 when escalated, so reports can sum breaches                                                           |
| `Service_Center_Name__c` | Formula (Text)                                 | `Service_Center__r.Name`, for the customer email templates (merge fields can't follow lookups)          |
| `Priority__c`            | Picklist                                       | High, Medium, Low                                                                                       |
| `SLA_Due__c`             | Date/Time                                      | From `SLA_Setting__mdt`                                                                                 |
| `Escalated__c`           | Checkbox                                       | Set by SLA batch                                                                                        |
| `Postal_Code__c`         | Text(10)                                       | Service address, used for assignment                                                                    |

### Work_Order__c — one repair visit

| Field                | Type                                         | Notes                                                                       |
| -------------------- | -------------------------------------------- | --------------------------------------------------------------------------- |
| Name                 | Auto Number `WO-{000000}`                    |                                                                             |
| `Claim__c`           | **Master-Detail(Claim__c)**                  | Repeat visits = multiple work orders                                        |
| `Technician__c`      | Lookup(Contact), filtered to Technician RT   |                                                                             |
| `Status__c`          | Picklist                                     | Unassigned, Scheduled, Waiting for Parts, In Progress, Completed, Cancelled |
| `Scheduled_Start__c` | Date/Time                                    |                                                                             |
| `Completed_On__c`    | Date/Time                                    |                                                                             |
| `Labor_Hours__c`     | Number(4,2)                                  |                                                                             |
| `Parts_Cost__c`      | Roll-up SUM(Work_Order_Part__c.Line_Cost__c) |                                                                             |

### Part__c — spare part catalog (mirrors ERP)

| Field                  | Type                      | Notes                    |
| ---------------------- | ------------------------- | ------------------------ |
| `ERP_Part_Code__c`     | Text, Unique, External Id | Upsert key from Supabase |
| `Unit_Cost__c`         | Currency                  |                          |
| `Compatible_Family__c` | Multi-select picklist     |                          |

### Work_Order_Part__c — junction (parts used on a visit)

| Field           | Type                                  | Notes                                                                  |
| --------------- | ------------------------------------- | ---------------------------------------------------------------------- |
| `Work_Order__c` | **Master-Detail** (primary)           |                                                                        |
| `Part__c`       | **Master-Detail** (secondary)         |                                                                        |
| `Quantity__c`   | Number                                |                                                                        |
| `Unit_Cost__c`  | Currency                              | Copied from Part at insert (Phase 2 trigger) — freezes historical cost |
| `Line_Cost__c`  | Formula: `Quantity__c * Unit_Cost__c` | Same-object formula, because roll-ups can't sum cross-object formulas  |

### Part_Order__c — order placed in ERP

| Field                | Type                      | Notes                                                |
| -------------------- | ------------------------- | ---------------------------------------------------- |
| `Order_Ref__c`       | Text, Unique, External Id | **Idempotency key**, same value in Supabase          |
| `Work_Order__c`      | Lookup(Work_Order__c)     |                                                      |
| `Part__c`            | Lookup(Part__c)           |                                                      |
| `Quantity__c`        | Number                    |                                                      |
| `Status__c`          | Picklist                  | Pending, Sent, Failed, Confirmed, Shipped, Delivered |
| `Retry_Count__c`     | Number                    | Max 3                                                |
| `Tracking_Number__c` | Text                      | From ERP callback                                    |

### Reimbursement__c — service center's payment request

| Field                                | Type                      | Notes                                                                       |
| ------------------------------------ | ------------------------- | --------------------------------------------------------------------------- |
| `Work_Order__c`                      | Lookup, required          | Lookup (not M-D) so it has its own owner for approvals                      |
| `Service_Center__c`                  | Lookup(Account), required |                                                                             |
| `Labor_Amount__c`, `Parts_Amount__c` | Currency                  |                                                                             |
| `Total_Amount__c`                    | Formula                   |                                                                             |
| `Status__c`                          | Picklist                  | Draft, Submitted, Auto-Approved, Pending Approval, Approved, Rejected, Paid |

### Service_Area__c — which centers serve which postal codes

| Field               | Type                            | Notes                         |
| ------------------- | ------------------------------- | ----------------------------- |
| `Service_Center__c` | Lookup(Account), required       |                               |
| `Postal_Code__c`    | Text(10), indexed (External Id) | Selective query in assignment |

### Quality_Alert__c

| Field                    | Type             | Notes                       |
| ------------------------ | ---------------- | --------------------------- |
| `Product__c`             | Lookup(Product2) |                             |
| `Manufacturing_Batch__c` | Text             |                             |
| `Failure_Rate__c`        | Percent          |                             |
| `Claim_Count__c`         | Number           | Units with a real failure   |
| `Unit_Count__c`          | Number           | Registered units in batch   |
| `Last_Evaluated__c`      | Date             | Last nightly recalculation  |
| `Status__c`              | Picklist         | Open, Investigating, Closed |

### Error_Log__c / Integration_Log__c

`Error_Log__c`: Class__c, Method__c, Message__c (Long), Stack_Trace__c (Long), Record_Id__c, Severity__c.
`Integration_Log__c`: Endpoint__c, Direction__c (Inbound/Outbound), Request__c, Response__c (Long), Status_Code__c, Part_Order__c (Lookup), Attempt__c.

---

## Custom Metadata

| Type                 | Fields                                                                                                     |
| -------------------- | ---------------------------------------------------------------------------------------------------------- |
| `Warranty_Rule__mdt` | Product_Family__c, Warranty_Months__c, Duplicate_Window_Days__c, Excluded_Faults__c (text, `;`-separated)  |
| `SLA_Setting__mdt`   | Priority__c, Resolution_Hours__c, Escalation_Email__c                                                      |
| `App_Setting__mdt`   | Reimbursement_Auto_Approve_Limit__c, Defect_Rate_Threshold__c, Defect_Min_Units__c, Max_Callout_Retries__c |

## Platform Events

| Event                     | Purpose                                                                                                       |
| ------------------------- | ------------------------------------------------------------------------------------------------------------- |
| `Work_Order_Update__e`    | Live refresh of dispatch console                                                                              |
| `Quality_Alert_Raised__e` | New Quality Alert: notify quality team / external subscribers (an event can't share the `Quality_Alert` name) |

---

## Sharing model (OWD)

| Object                             | Internal             | External             | Why                                                                                 |
| ---------------------------------- | -------------------- | -------------------- | ----------------------------------------------------------------------------------- |
| Account                            | Private              | Private              | Customers and partners must not see each other                                      |
| Contact                            | Controlled by Parent | Controlled by Parent | Technicians follow their service center (Phase 6)                                   |
| Asset                              | Controlled by Parent | Controlled by Parent | Appliances follow the customer's account; sharing sets can't target Asset (Phase 7) |
| Claim__c                           | Private              | Private              | Shared to assigned center by **Apex managed sharing**                               |
| Work_Order__c                      | Controlled by Parent | —                    | Follows Claim                                                                       |
| Reimbursement__c                   | Private              | Private              | Center sees own; Regional Managers (Read) and Finance (Edit) by criteria rule       |
| Part_Order__c                      | Private              | Private              | Internal + Apex sharing to center                                                   |
| Part__c, Service_Area__c, Product2 | Public Read Only     | Public Read Only     | Reference data                                                                      |
| Quality_Alert__c                   | Private              | —                    | Quality team (owner rule to the Quality Manager role)                               |

---

## Key decisions (interview material)

1. **Claim is custom, not Case.** Apex sharing reasons (`Claim__Share` with a custom `RowCause`) exist only on custom
   objects. On Case you only get `Manual` row cause, which Salesforce deletes on owner change — fragile for partner access.
2. **Warranty on Asset, not Entitlement.** Entitlements/Milestones would hide the SLA logic in config; the project
   needs the batch-based escalation as a skill showcase. Revisit if this were a real client.
3. **Person Accounts for customers.** Avoids one "bucket" account with thousands of contacts (ownership/data skew).
4. **Work Order is master-detail to Claim** (cascade delete, roll-ups, inherited sharing).
   **Reimbursement is lookup** so its owner is the submitting partner user — needed for approval routing.
5. **`Open_Work_Orders__c` maintained by Apex**, because roll-ups can't reach a grandchild.
6. **`Serial_Key__c` / `Order_Ref__c` as unique External Ids** — dedupe and idempotent upserts.

## Open questions for you

- Keep **Asset** for registered products, or prefer a custom `Registered_Product__c` (more custom-dev surface, less platform reuse)?
- Any objects to cut for scope? Candidates: `Quality_Alert__c`, `Service_Area__c` (could be a postal prefix field on Account).
