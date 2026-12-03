# Interview stories

## Story: the duplicate check that depended on who was logged in
**Situation:** Claims are Private. The eligibility engine checks for an open claim on the same appliance in the last 30 days.
**Problem:** Run in user mode, an agent or portal customer can't see claims owned by others, so the duplicate check
would silently pass for them — the same claim would be paid twice depending on who submitted it.
**Action:** Ran the asset and claim lookups `WITH SYSTEM_MODE`, documented why, and wrote a `System.runAs` test where an
agent who cannot see the first claim still gets the second one rejected as Duplicate.
**Result:** Eligibility is consistent for every user; the decision logic stays in one place with 2 queries for any batch size.
