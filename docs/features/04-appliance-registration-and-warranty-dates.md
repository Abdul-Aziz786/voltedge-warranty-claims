# 4. Appliance registration and warranty dates

**What it does.** A customer registers an appliance by serial number. Its warranty end date is calculated
automatically.

**How it's built.**

- `registerAppliance` LWC uses `lightning-record-edit-form`: Lightning Data Service, no Apex. The account comes from
  the logged-in user.
- `AssetWarrantyService` runs in before insert and before update:
  - Copies `SerialNumber` into `Serial_Key__c`, which is unique (the standard field can't be marked unique).
  - Sets `Warranty_End_Date__c` = purchase date + the months from `Warranty_Rule__mdt` for the product family.
  - On insert, fills it only when blank, so an extended warranty sold at purchase is kept.
  - On update, recalculates it only when the purchase date or product changes, so manual extensions survive
    unrelated edits.

**Other options.**

- A formula field for the warranty end date.
- A before-save Flow.
- A custom Apex controller for the form.

**Why this one.**

- A formula can't be overridden for extended warranties, and it isn't a stored value that indexes or filters well.
- A before-save Flow could set the date, but uniqueness and "only when these fields change" are cleaner and easier
  to bulk-test in Apex.
- LDS forms give field-level security, validation and layout for free. Custom Apex would only add code to secure.

---

[← Error logging](03-error-logging.md) · [All features](README.md) · [Warranty eligibility engine →](05-warranty-eligibility-engine.md)
