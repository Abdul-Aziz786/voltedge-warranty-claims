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
