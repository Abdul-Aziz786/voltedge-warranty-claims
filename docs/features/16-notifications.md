# 16. Notifications

**What it does.** Customers get emails when their claim is assigned, rejected, or quoted. Partner users get a bell
notification when a claim is assigned to their center.

**How it's built.**

- `ClaimNotificationService`, called from the claim trigger after save:
  - Builds every email of the transaction and sends them in **one** `Messaging.sendEmail(emails, false)` call.
  - Uses Classic HTML templates sent to the customer's PersonContact. `Service_Center_Name__c` is a formula field,
    because merge fields can't follow lookups.
  - `reserveSingleEmailCapacity` fails fast when the daily limit is reached.
- Custom notification type `Claim_Assigned` goes to the center's active partner users.
- Nothing may fail the claim save: partial success, try/catch, and failures logged once per kind.
- 4 fixed queries regardless of batch size.

**Other options.**

- Email alerts in a record-triggered Flow.
- Workflow email alerts (retired).
- Marketing Cloud or another email service.
- Lightning email templates.

**Why this one.**

- A Flow email action sends per record. A 200-claim data load would use 200 sends, and you only get 10
  `sendEmail` calls per transaction in Apex. One bulk call is proven by the 200-claim test.
- Notification failures (a bounced address, the daily limit) must never undo a claim the customer just raised.
- Marketing Cloud is for campaigns, not transactional service emails.

---

[← Paid repair quotes](15-paid-repair-quotes.md) · [All features](README.md) · [Defect detection →](17-defect-detection.md)
