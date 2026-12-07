# 1. Data model

**What it does.** Stores customers, appliances, claims, repair visits, parts, part orders, reimbursements, service
areas and quality alerts.

**How it's built.**

- Standard objects:
  - Person Account for customers.
  - Business Account (record type Service Center) for repair centers.
  - Contact (record type Technician) for technicians.
  - Product2 for appliance models.
  - Asset for one physical unit.
- Custom objects: `Claim__c`, `Work_Order__c`, `Part__c`, `Work_Order_Part__c` (junction), `Part_Order__c`,
  `Reimbursement__c`, `Service_Area__c`, `Quality_Alert__c`, `Error_Log__c`, `Integration_Log__c`.
- `Work_Order__c` is master-detail to the claim. `Reimbursement__c` is a lookup.
- `Serial_Key__c` and `Order_Ref__c` are unique External Ids.
- Rules live in Custom Metadata: `Warranty_Rule__mdt`, `SLA_Setting__mdt`, `App_Setting__mdt`.

**Other options.**

- Use **Case** for claims, with **Entitlements and Milestones** for warranty and SLA.
- Use one shared "customers" Account with a Contact per customer.
- Use a custom `Registered_Product__c` object instead of Asset.
- Keep rules in custom settings or hard-coded constants.

**Why this one.**

- **Custom Claim over Case**: Apex managed sharing with a custom row cause only exists on custom objects. On Case,
  only Manual shares are available, and Salesforce deletes those when the owner changes. That is fragile for partner
  access, which is central here.
- **Person Accounts**: one bucket account holding thousands of contacts causes ownership and data skew, and makes
  per-customer sharing awkward.
- **Asset**: it's the platform's own "installed product". Reports, portals and related lists already understand it.
- **Master-detail for work orders**: cascade delete, roll-ups and inherited sharing.
  **Lookup for reimbursements**: the record must be owned by the partner who submits it, which approval routing needs.
- **Custom Metadata**: deployable with the code, readable without SOQL (`getAll()`), and editable by an admin
  without a deploy.
- **Trade-off**: Entitlements would give SLA timers with no code. The project builds SLA logic in Apex on purpose,
  as a skills showcase. For a real client, Entitlements are worth reconsidering.

---

[← Why this application](00-why-this-application.md) · [All features](README.md) · [Trigger framework →](02-trigger-framework.md)
