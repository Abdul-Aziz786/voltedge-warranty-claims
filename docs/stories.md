# Interview stories

## Story: the duplicate check that depended on who was logged in

**Situation:** Claims are Private. The eligibility engine checks for an open claim on the same appliance in the last 30 days.
**Problem:** Run in user mode, an agent or portal customer can't see claims owned by others, so the duplicate check
would silently pass for them — the same claim would be paid twice depending on who submitted it.
**Action:** Ran the asset and claim lookups `WITH SYSTEM_MODE`, documented why, and wrote a `System.runAs` test where an
agent who cannot see the first claim still gets the second one rejected as Duplicate.
**Result:** Eligibility is consistent for every user; the decision logic stays in one place with 2 queries for any batch size.

## Story: the reassignment job that overfilled a service center

**Situation:** When a service center is deactivated, a Queueable moves its open claims to other centers by capacity.
**Problem:** A test showed a center with capacity 2 receiving 3 claims. The Queueable routed the claims, then the
update fired the Claim trigger, which routed them again — and in before-update, the capacity query still saw the old
centers, so the in-flight assignments were invisible.
**Action:** Made routing happen in exactly one place: the Queueable only resets claims to Approved/unassigned and the
trigger routes them in one bulk pass with in-memory load counting.
**Result:** Capacity is respected; one routing path to test and maintain.

## Story: retries that can never double-order

**Situation:** Part orders go from Salesforce to the ERP. Networks time out; a timeout doesn't tell you whether the ERP
received the order.
**Problem:** Blind retries could order the same compressor twice; no retries means lost orders.
**Action:** Every order gets a UUID `Order_Ref__c` before the first call. The ERP enforces it as a UNIQUE key and its
`place_part_order` function returns the existing order on a repeat. Salesforce retries only retryable failures
(timeouts, 429, 5xx) with exponential backoff via delayed Queueables, logs each attempt, and fails fast on 4xx.
**Result:** At-least-once delivery with exactly-once effect; every attempt is auditable in Integration Logs.

## Story: webhooks that arrive twice, late, or not at all

**Situation:** The ERP must tell Salesforce when a part ships and is delivered.
**Problem:** A plain webhook is fire-and-forget: if Salesforce is down the update is lost, and retries or races can
deliver "Shipped" after "Delivered".
**Action:** Supabase side: outbox columns on each shipment, an Edge Function rung by a trigger and by pg_cron every
5 minutes, retries only for retryable errors. Salesforce side: an Apex REST endpoint where status only moves forward,
repeats are no-ops (200) and stale events get 409, running as an API-only integration user with least privilege.
**Result:** Every shipment eventually lands exactly once, in order, with an audit log on both sides.

## Story: the console that worked for me but not for a manager

**Situation.** The dispatch console worked as admin. Its test, running as a Service Manager, saw the work orders but
zero technicians. **Task.** Find out why without opening the data up with `without sharing`. **Action.** Wrote a
throwaway test that printed the AccountShare rows and what the manager could count. Accounts and Contacts were Private, so
managers saw no service centers. I added a criteria-based sharing rule (Service Center record type → service ops roles)
and made Contact Controlled by Parent so technicians follow their center. Then I learned that criteria-based rules aren't
evaluated in Apex tests, so the test inserts the same share the rule would create. **Result.** The controller stays in user
mode, managers see exactly the centers and technicians they need, and the test proves it as a real manager.

## Story: the sharing that shared with nobody

**Situation.** Partner users must see only their service center's claims, so the plan was Apex managed sharing to the
center's partner role group. **Task.** Prove the design before building on it. **Action.** I wrote the contract tests
first and ran them against a quick throwaway implementation: zero shares. A debug test printed the partner user's role:
"Partner Person Account", with no link to the account. New orgs have _Account Role Optimization_ on — an account's
first partner user gets a per-user role, and account roles only appear with a second user. I turned it off in
`SharingSettings`, so every center has stable roles to share with. The same contract also caught a second bug: binding a
null center into `PortalAccountId IN :ids` matches every internal role. **Result.** The rule that "a center sees only
its claims" rests on a setting that's now in source control and on tests that fail if it breaks, not on how the
first test org happened to behave.
