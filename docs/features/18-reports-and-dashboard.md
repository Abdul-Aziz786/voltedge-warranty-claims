# 18. Reports and dashboard

**What it does.** Shows operations health: SLA compliance by month, breach rate per center, top failing models,
cost per claim and open quality alerts.

**How it's built.**

- Custom report types `VE_Claims`, `VE_Reimbursements` and `VE_Quality_Alerts`.
- Five reports in the _VoltEdge Operations_ folder, and a **dynamic dashboard** (runs as the logged-in user).
- `SLA_Breached__c` is a number formula (1 when escalated), so it can be summed. Compliance is
  `1 - SUM(SLA_Breached__c) / RowCount`.

**Other options.**

- Automatic report types.
- A dashboard with a fixed running user.
- CRM Analytics.
- A custom LWC chart page.

**Why this one.**

- Custom report types control which fields appear, and keep report references stable.
- A dynamic dashboard respects each viewer's sharing, and no org-specific username has to live in source control.
- Standard reports are free, admin-editable and good enough for these metrics.

---

[← Defect detection](17-defect-detection.md) · [All features](README.md) · [Security and access model →](19-security-and-access-model.md)
