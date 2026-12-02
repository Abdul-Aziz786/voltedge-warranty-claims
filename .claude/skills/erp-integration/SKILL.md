---
name: erp-integration
description: Rules for the Supabase ERP mock and Salesforce callouts/inbound REST.
---
- Outbound: `callout:Supabase_ERP/...` via Named Credential + External Credential (headers `apikey`, `Authorization`). No endpoints or keys in Apex.
- Inbound: `@RestResource(urlMapping='/erp/*')`, Connected App with OAuth Client Credentials; validate payload, return proper HTTP codes.
- Idempotency: every order carries `order_ref` (unique in Supabase, External Id in Salesforce); use upsert on both sides.
- Retries: Queueable with attempt counter (max 3); log each attempt to `Integration_Log__c` (request, response, status).
- Supabase: RLS on for every table; schema changes as migrations in `supabase/migrations`; `service_role` key only in Supabase secrets.
