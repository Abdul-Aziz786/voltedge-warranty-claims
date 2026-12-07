# 3. Error logging

**What it does.** Records errors from any code path in `Error_Log__c`, even when the failing transaction rolls back.

**How it's built.**

- `ErrorLogger` publishes a `Log_Event__e` platform event with **Publish Immediately**. `LogEventTrigger` inserts
  the `Error_Log__c` rows in a separate transaction.
- It never throws. Past the Publish Immediately limit (150 per transaction), it writes to the debug log instead.
- Callers that may fail in bulk (notifications, the SLA batch) log **once per kind of failure**, with a count and up
  to 5 examples.
- `AsyncFailureFinalizer` is attached to queueables, so an uncaught exception (for example a governor limit) still
  leaves a log with the job id.

**Other options.**

- Insert `Error_Log__c` directly.
- Only `System.debug`.
- An external logging tool (for example Nebula Logger, or Splunk via callout).

**Why this one.**

- A direct insert is rolled back with the transaction that failed, so you lose the log exactly when you need it.
  Publish Immediately events survive the rollback (proven by `ErrorLoggerTest.log_transactionRolledBack_logStillSaved`).
- Debug logs aren't kept and aren't visible to admins.
- Nebula Logger uses the same idea and does much more. Writing a small version shows understanding of the
  mechanism.
- **Lesson built in**: logging one event per failed record hit "Too many Publish Immediate DML: 151" at 200
  records. Hence aggregate logging and the limit guard.

---

[← Trigger framework](02-trigger-framework.md) · [All features](README.md) · [Appliance registration and warranty dates →](04-appliance-registration-and-warranty-dates.md)
