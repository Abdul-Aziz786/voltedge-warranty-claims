# 11. Reporting and analytics

## 11.1 Custom report types

| Report type         | Base object        | Purpose                        |
| ------------------- | ------------------ | ------------------------------ |
| `VE_Claims`         | `Claim__c`         | Claims, SLA, centers, products |
| `VE_Reimbursements` | `Reimbursement__c` | Repair costs and approvals     |
| `VE_Quality_Alerts` | `Quality_Alert__c` | Defect alerts                  |

Custom report types are used instead of the automatic ones to control the field list and keep report column
references (`Claim__c$Field__c`) stable.

## 11.2 Reports (folder VoltEdge Operations)

| Report                  | Question answered                | Logic                                                                                                           |
| ----------------------- | -------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| SLA Compliance by Month | Are we meeting repair deadlines? | Claims whose deadline has passed, grouped by deadline month; compliance = `1 − SUM(SLA_Breached__c) / RowCount` |
| Center Performance      | Which centers breach most?       | Claims, breaches and breach rate per assigned center                                                            |
| Top Failing Models      | Which products fail most?        | Claims per product, excluding Duplicate and Invalid Serial rejections                                           |
| Cost per Claim by Month | What does a repair cost us?      | Average approved reimbursement per month (one reimbursement per work order, one work order per claim)           |
| Open Quality Alerts     | What defects are open?           | Alerts not Closed                                                                                               |

`SLA_Breached__c` is a number formula (1 when escalated) so it can be summed; checkboxes can't be.

## 11.3 Dashboard

**VoltEdge Operations** (folder VoltEdge Dashboards), a dynamic dashboard that runs as the logged-in user, so each
viewer sees what their sharing allows and no org-specific username is stored in source.

| Component             | Source report           | Chart  |
| --------------------- | ----------------------- | ------ |
| SLA compliance trend  | SLA Compliance by Month | Line   |
| Breach rate by center | Center Performance      | Bar    |
| Top failing models    | Top Failing Models      | Bar    |
| Cost per claim        | Cost per Claim by Month | Column |
| Open alerts           | Open Quality Alerts     | Table  |

---

[← Error handling and logging](10-error-handling-and-logging.md) · [All sections](README.md) ·
[Non-functional design →](12-non-functional.md)
