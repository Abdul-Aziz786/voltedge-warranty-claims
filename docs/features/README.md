# VoltEdge Warranty Claims — feature guide

The whole app, one feature at a time. For each feature:

- **What it does**: the business behaviour.
- **How it's built**: the components and the important implementation details.
- **Other options**: realistic alternatives on the Salesforce platform.
- **Why this one**: the reason for the choice, and the trade-off accepted.

Related docs: [user stories](../user-stories.md), [data model](../data-model.md), [decision log](../decisions.md)
(with dates and live checks), [interview stories](../stories.md).

## Start here

- [Why this application](00-why-this-application.md): the business problem, what changes, why Salesforce.
- [How it's used day to day](../usage/README.md): real scenarios, step by step.

## Features

1. [Data model](01-data-model.md)
2. [Trigger framework](02-trigger-framework.md)
3. [Error logging](03-error-logging.md)
4. [Appliance registration and warranty dates](04-appliance-registration-and-warranty-dates.md)
5. [Warranty eligibility engine](05-warranty-eligibility-engine.md)
6. [Claim assignment and SLA due date](06-claim-assignment-and-sla-due-date.md)
7. [Reassignment when a center leaves](07-reassignment-when-a-center-leaves.md)
8. [SLA escalation](08-sla-escalation.md)
9. [Work orders and the dispatch console](09-work-orders-and-the-dispatch-console.md)
10. [ERP integration: stock and part orders (outbound)](10-erp-integration-stock-and-part-orders-outbound.md)
11. [ERP integration: shipment updates (inbound)](11-erp-integration-shipment-updates-inbound.md)
12. [Customer portal](12-customer-portal.md)
13. [Partner portal and claim sharing](13-partner-portal-and-claim-sharing.md)
14. [Reimbursements and approvals](14-reimbursements-and-approvals.md)
15. [Paid repair quotes](15-paid-repair-quotes.md)
16. [Notifications](16-notifications.md)
17. [Defect detection](17-defect-detection.md)
18. [Reports and dashboard](18-reports-and-dashboard.md)
19. [Security and access model](19-security-and-access-model.md)
20. [Quality: tests, static analysis, CI](20-quality.md)
