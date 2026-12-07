# How VoltEdge is used day to day

These pages follow real situations from start to finish. Each one shows who does what, on which screen, and what
the system does by itself in the background.

The names are the demo org's seed data: customers such as Priya Raman and Anita Desai, and centers such as Chennai
Cool Repairs (technicians Ravi Kumar and Arun Prakash) and Delhi Appliance Care. So every scenario can be replayed in
the demo org.

How each feature is built, and why: [feature guide](../features/README.md).

## Who uses it, and where

| Person                 | Works in                                     | Typical day                                            |
| ---------------------- | -------------------------------------------- | ------------------------------------------------------ |
| Customer               | Customer portal (`/customers`), email        | Registers an appliance, raises a claim, checks status  |
| Support agent          | Salesforce app "VoltEdge Service"            | Works the Needs Review queue, offers paid repairs      |
| Service manager        | Dispatch Console tab, claims, dashboard      | Assigns technicians, orders parts, chases escalations  |
| Service center partner | Partner portal (`/partners`), bell, mobile   | Sees new claims, does the repair, records parts, bills |
| Regional manager       | Approval requests (email, bell, mobile)      | Approves large reimbursements                          |
| Finance                | Reimbursements, approval requests, dashboard | Final approval, marks reimbursements Paid              |
| Quality team           | Quality Alerts, dashboard                    | Investigates batches with a high failure rate          |
| ERP (Supabase)         | No screen, system to system                  | Reserves stock, confirms orders, pushes shipments back |
| Admin                  | Setup, Error Log and Integration Log tabs    | Checks logs, adds centers, postal codes and users      |

## Scenarios

1. [A day at VoltEdge](01-a-day-at-voltedge.md): what happens live and on a schedule, hour by hour.
2. [In-warranty repair, end to end](02-in-warranty-repair.md): from the customer's claim to the center being paid.
3. [Out of warranty: paid repair quote](03-out-of-warranty-paid-repair.md): a rejected claim turned into paid work.
4. [Claims that need a person](04-claims-that-need-review.md): duplicates, excluded faults, unclear faults.
5. [Missed repair deadline](05-missed-repair-deadline.md): how an SLA breach is caught and escalated.
6. [Part out of stock](06-part-out-of-stock.md): backorder, shipment, delivery.
7. [Large repair bill](07-large-repair-bill.md): the two-step approval.
8. [Defective batch](08-defective-batch.md): spotting a bad production run early.
9. [A center leaves the network](09-center-leaves-the-network.md): moving its claims to other centers.
10. [When something fails](10-when-something-fails.md): ERP down, email limits, missing access, and how it recovers.

## What is automatic and what is manual

| Automatic (no one clicks)                                    | Manual (a person decides)                         |
| ------------------------------------------------------------ | ------------------------------------------------- |
| Warranty check and Approved / Rejected / Needs Review        | Decisions on Needs Review claims                  |
| Choosing a center and setting the repair deadline            | Choosing the technician (in the Dispatch Console) |
| Creating the work order                                      | Ordering parts                                    |
| Sharing the claim with the center's portal users             | Doing the repair, updating the work order         |
| Customer emails and partner bell notifications               | Moving the claim to In Repair / Resolved / Closed |
| Sending part orders to the ERP, with retries                 | Offering a paid repair quote                      |
| Shipment updates coming back from the ERP                    | Submitting a reimbursement                        |
| Auto-approving small reimbursements, routing large ones      | Approving large reimbursements, marking them Paid |
| Hourly SLA escalation, nightly defect check, nightly sharing | Investigating quality alerts                      |
