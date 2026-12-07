# 9. A center leaves the network

**Situation.** Chennai Express Service ends its contract with VoltEdge. It still holds several claims: some just
assigned, one already being repaired.

## Step by step

| #   | Who / what | Does                                                                                                                     | Detail                                                                                                                                                                  |
| --- | ---------- | ------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | Admin      | Unticks **Active Partner** on the Chennai Express Service account.                                                       | The save is instant. The heavy work happens in the background.                                                                                                          |
| 2   | System     | A background job picks up the center's **Assigned** claims, in chunks.                                                   | Claims already **In Repair** stay where they are: the technician is already working on them.                                                                            |
| 3   | System     | Each claim goes back through normal assignment.                                                                          | It goes to the best remaining center for its postal code. For 600017, that's Chennai Cool Repairs. The original deadline is kept: the customer's promise doesn't reset. |
| 4   | System     | The claim's open work order returns to Unassigned under the new center.                                                  | The new center's dispatcher sees it in the Dispatch Console.                                                                                                            |
| 5   | System     | Sharing is updated: the old center loses access, the new one gains it.                                                   | Only the center shares are replaced. Any manual shares are left alone.                                                                                                  |
| 6   | System     | The customer gets a "claim assigned" email naming the new center, and the new center's partners get a bell notification. |                                                                                                                                                                         |

## Limits and safety

- **No center has room** (or none covers the postal code): the claim stays Approved and unassigned, for a
  dispatcher to place by hand. It never fails.
- The background job stops itself after 50 chunks and logs it, so a mistake can't run forever.
- If the job crashes on something unexpected, the failure is still logged with the job id.

---

[← Defective batch](08-defective-batch.md) · [All scenarios](README.md) ·
[When something fails →](10-when-something-fails.md)
