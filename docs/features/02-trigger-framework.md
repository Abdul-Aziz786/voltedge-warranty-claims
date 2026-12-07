# 2. Trigger framework

**What it does.** Gives every object one trigger and one handler class, with a loop guard and a way to switch
automation off for data loads.

**How it's built.**

- `TriggerHandler` is a virtual base class. Each trigger is one line (`new XTriggerHandler().run()`).
- The handler overrides only the events it needs (`beforeInsert`, `afterUpdate`, …), dispatched on
  `Trigger.operationType`.
- **Re-entry guard**: while a handler runs, DML it causes on the same object doesn't re-run it.
- **Bypass** two ways:
  - per handler in code: `TriggerHandler.bypass('ClaimTriggerHandler')`;
  - for everything via the `Bypass_Triggers` custom permission, granted only by the `VoltEdge_Data_Load`
    permission set.

**Other options.**

- Logic directly in triggers.
- Several triggers per object.
- An open-source framework (Kevin O'Hara's trigger handler, fflib Domain layer).
- Record-triggered Flows only.

**Why this one.**

- One trigger per object makes execution order predictable. Handlers are unit-testable, and the bypass is essential
  for migrations.
- A small in-house class has no dependency and shows the pattern clearly. fflib is powerful but heavy for an app
  this size.
- **Trade-off**: the re-entry guard is per handler, not per record. If a handler updates _other_ records of the same
  object, those don't get handler logic in that pass. Accepted, with a note to switch to a per-record guard if a real
  case appears.

---

[← Data model](01-data-model.md) · [All features](README.md) · [Error logging →](03-error-logging.md)
