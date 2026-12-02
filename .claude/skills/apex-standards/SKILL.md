---
name: apex-standards
description: Rules for writing or reviewing any Apex class or trigger in this project.
---
- One trigger per object, logic-free: delegate to `<Object>TriggerHandler` → service classes.
- Bulkify: no SOQL/DML in loops; use Map/Set; design for 200+ records.
- `with sharing` by default (`inherited sharing` for utilities); `without sharing` only with a one-line why.
- Queries use `WITH USER_MODE`; DML uses `Database.insert(records, AccessLevel.USER_MODE)` unless system context is justified.
- No hardcoded IDs or magic values: Custom Metadata (`Warranty_Rule__mdt`, `SLA_Setting__mdt`), Custom Labels.
- Bind variables only; never build SOQL from user input.
- Errors: throw custom exceptions, log via `ErrorLogger`, never empty catch blocks. Use partial-success DML when one bad record must not fail the batch.
- Recursion guard in the handler framework; bypass via Custom Permission for data loads.
- Async: Queueable for chained/callout work, Batch for large volumes, Schedulable only to start a batch.
