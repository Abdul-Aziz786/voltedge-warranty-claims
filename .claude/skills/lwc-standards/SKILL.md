---
name: lwc-standards
description: Rules for building Lightning Web Components in this project.
---
- Prefer Lightning Data Service (`lightning-record-form`, `getRecord`, `updateRecord`) before custom Apex.
- Read-only Apex is `@AuraEnabled(cacheable=true)` and used with `@wire`; writes are imperative, then `refreshApex`/`notifyRecordUpdateAvailable`.
- Parent→child via `@api`; child→parent via CustomEvent; unrelated components via Lightning Message Service.
- Always render loading (`lightning-spinner`) and error states; surface errors with toast.
- SLDS classes and base components only; labels from Custom Labels; keyboard and screen-reader accessible.
- Jest test per component in `__tests__`.
