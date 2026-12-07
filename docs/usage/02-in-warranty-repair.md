# 2. In-warranty repair, end to end

**Situation.** Priya Raman bought a VoltEdge Front Load Washer 7kg 5 months ago. Washers have a 24-month warranty.
She lives at postal code 600017 in Chennai. Today it stopped draining.

## Step by step

| #   | Who                   | Does                                                                                    | What happens in the background                                                                                                                                                                                                                      |
| --- | --------------------- | --------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | Priya                 | Logs in to the customer portal. Her washer is listed under her appliances.              | She only sees her own appliances and claims (sharing set).                                                                                                                                                                                          |
| 2   | Priya                 | **Raise a claim**: picks the washer, fault "Leakage", writes "water stays in the drum". | The form always uses her own account as the customer, whatever is sent.                                                                                                                                                                             |
| 3   | System                | (same save, well under a second)                                                        | **Eligibility**: the serial is hers, there's no open claim on this unit in the last 30 days, the warranty runs to month 24, and Leakage isn't excluded → **Approved**.                                                                              |
| 4   | System                | (same save)                                                                             | **Assignment**: 600017 is covered by Chennai Cool Repairs (capacity 20) and Chennai Express Service (capacity 5). The one with the lower load ratio wins: Chennai Cool Repairs. Status **Assigned**. Medium priority → **deadline in 48 hours**.    |
| 5   | System                | (same save)                                                                             | A **work order** is created, Unassigned. The claim is owned by the Claim Intake queue and **shared with Chennai Cool Repairs' partner users**.                                                                                                      |
| 6   | System                | (right after)                                                                           | Priya gets the **"claim assigned" email** naming the center and the deadline. Chennai's partner users get a **bell notification** on desktop and mobile.                                                                                            |
| 7   | Priya                 | Sees **My claims**: Assigned, Chennai Cool Repairs.                                     | No phone call needed.                                                                                                                                                                                                                               |
| 8   | Service manager       | Opens the **Dispatch Console**. The new work order is at the top of Chennai's queue.    | The queue refreshes by itself when work orders change (streaming events).                                                                                                                                                                           |
| 9   | Service manager       | Selects it. The technician panel lists Chennai's technicians.                           | Ravi Kumar (Washer, AC) is eligible. Arun Prakash (Refrigerator only) is flagged "no Washer skill". Each shows today's load out of 4.                                                                                                               |
| 10  | Service manager       | Checks stock for the **Drain Pump**: Chennai has it.                                    | Live call to the ERP, logged in Integration Log.                                                                                                                                                                                                    |
| 11  | Service manager       | Assigns **Ravi**.                                                                       | The server re-checks everything with a row lock: still unassigned, Ravi active, same center, has the skill, under 4 jobs. Work order → **Scheduled**. If another manager clicked at the same moment, only one wins; the other gets a clear message. |
| 12  | Ravi (partner portal) | Sees the work order with the appliance and serial. Visits Priya and replaces the pump.  | Partners see the appliance and serial through formula fields on the claim, without access to Priya's account.                                                                                                                                       |
| 13  | Ravi                  | Adds a **parts line** (Drain Pump) and sets the work order to **Completed**.            | The part's price (1,100) is copied onto the line and frozen. The work order's parts cost rolls up.                                                                                                                                                  |
| 14  | Service manager       | Moves the claim to **Resolved**, later **Closed**.                                      | (Manual step today.)                                                                                                                                                                                                                                |
| 15  | Chennai partner       | Creates a **reimbursement**: labour 800 + parts 1,100, status Submitted.                | Validation: the work order must be Completed, and the center must match the claim. Total 1,900 ≤ 5,000 → **Auto-Approved** on save.                                                                                                                 |
| 16  | Finance               | Pays it and sets **Paid**.                                                              | Shows in the dashboard's cost per claim.                                                                                                                                                                                                            |

## Timeline

```mermaid
sequenceDiagram
  actor Priya
  participant SF as Salesforce
  actor Mgr as Service manager
  participant ERP
  actor Ravi as Ravi (partner)
  Priya->>SF: Raise claim (portal)
  SF->>SF: Eligibility → Approved, assign Chennai, deadline +48h, work order
  SF-->>Priya: Email: assigned to Chennai Cool Repairs
  SF-->>Ravi: Bell: new claim for your center
  Mgr->>SF: Dispatch Console: pick Ravi
  Mgr->>ERP: Check Drain Pump stock
  ERP-->>Mgr: Chennai in stock
  Ravi->>SF: Parts used + Completed (partner portal)
  Ravi->>SF: Reimbursement 1,900
  SF->>SF: ≤ 5,000 → Auto-Approved
```

## What VoltEdge gains

- No one checked the warranty or picked a center by hand.
- The customer knew the center and the deadline within a minute.
- The technician went out with the right part.
- The bill was approved with no human step, because it was small.

---

[← A day at VoltEdge](01-a-day-at-voltedge.md) · [All scenarios](README.md) ·
[Out of warranty: paid repair quote →](03-out-of-warranty-paid-repair.md)
