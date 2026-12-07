# 12. Customer portal

**What it does.** Customers log in to register appliances, raise claims, follow their claims, and answer paid repair
quotes.

**How it's built.**

- Experience Cloud **Aura site** "VoltEdge Customers" (Customer Service template), login only. Self-registration and
  guest access are off.
- Customer Community licence (high volume, no roles). Access comes from the **sharing set** `Customer_Own_Records`
  (Account and claims where `Customer__c` is the user's account). Asset is Controlled by Parent, because sharing sets
  can't target Asset.
- LWCs: `registerAppliance`, `raiseClaim`, `myClaims` (via `CustomerPortalController`, user mode).
- **The customer is never taken from the form**: `raiseClaim` overwrites `Customer__c` with the logged-in user's
  account, and eligibility still rejects a claim on someone else's appliance.
- Claims raised by portal users are owned by the `Claim_Intake` queue. The customer keeps access through the sharing
  set.

**Other options.**

- LWR site.
- Customer Community Plus (roles, sharing rules).
- A separate web app calling Salesforce APIs.
- Self-registration.

**Why this one.**

- **Aura** templates bring ready-made object list and record pages. Only three custom LWCs were needed. LWR is
  faster, but more of the pages would have to be built by hand.
- **High-volume licences with sharing sets** are the cheapest, most scalable option for many customers who only see
  their own records. Plus licences are pricier and need roles you don't need here.
- **Defence in depth**: never trust a client-supplied customer id.
- **Queue ownership**: a high-volume portal user can't own a record that takes Apex shares. Found by a probe test.

---

[← ERP integration: shipment updates (inbound)](11-erp-integration-shipment-updates-inbound.md) · [All features](README.md) · [Partner portal and claim sharing →](13-partner-portal-and-claim-sharing.md)
