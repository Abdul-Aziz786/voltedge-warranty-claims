// sync-shipments: pushes unsynced shipment rows to Salesforce (POST /services/apexrest/erp/shipment).
//
// Called by pg_net when a shipment changes and by pg_cron every 5 minutes (outbox pattern). The request
// body is ignored: the function only works from rows still marked unsynced, so it is safe to call any time.
// Auth in: x-sync-secret header, verified inside Postgres (the secret lives in Vault, never in this code).
// Auth out: Salesforce OAuth 2.0 client credentials flow, running as the dedicated ERP integration user.
//
// Required secrets (Dashboard → Edge Functions → Secrets): SF_DOMAIN, SF_CLIENT_ID, SF_CLIENT_SECRET.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const MAX_ATTEMPTS = 10;
const BATCH = 50;

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

type Token = { accessToken: string; instanceUrl: string };
let cachedToken: Token | null = null; // reused while the function instance stays warm

async function getToken(): Promise<Token> {
  if (cachedToken) return cachedToken;
  const res = await fetch(`${Deno.env.get("SF_DOMAIN")}/services/oauth2/token`, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "client_credentials",
      client_id: Deno.env.get("SF_CLIENT_ID")!,
      client_secret: Deno.env.get("SF_CLIENT_SECRET")!,
    }),
  });
  if (!res.ok) throw new Error(`Salesforce token request failed: ${res.status} ${await res.text()}`);
  const json = await res.json();
  cachedToken = { accessToken: json.access_token, instanceUrl: json.instance_url };
  return cachedToken;
}

async function postToSalesforce(payload: unknown): Promise<Response> {
  const send = async () => {
    const token = await getToken();
    return fetch(`${token.instanceUrl}/services/apexrest/erp/shipment`, {
      method: "POST",
      headers: { Authorization: `Bearer ${token.accessToken}`, "Content-Type": "application/json" },
      body: JSON.stringify(payload),
    });
  };
  let res = await send();
  if (res.status === 401) {
    cachedToken = null; // token expired or revoked: fetch a new one once
    res = await send();
  }
  return res;
}

Deno.serve(async (req) => {
  const { data: authorized, error: authError } = await db.rpc("check_sync_secret", {
    p_secret: req.headers.get("x-sync-secret") ?? "",
  });
  if (authError || authorized !== true) {
    return Response.json({ error: "unauthorized" }, { status: 401 });
  }
  for (const name of ["SF_DOMAIN", "SF_CLIENT_ID", "SF_CLIENT_SECRET"]) {
    if (!Deno.env.get(name)) return Response.json({ error: `missing secret ${name}` }, { status: 500 });
  }

  const { data: rows, error } = await db
    .from("shipments")
    .select("id, status, carrier, tracking_number, sf_attempts, part_orders(order_ref)")
    .is("sf_synced_at", null)
    .lt("sf_attempts", MAX_ATTEMPTS)
    .order("updated_at")
    .limit(BATCH);
  if (error) return Response.json({ error: error.message }, { status: 500 });

  const summary = { synced: 0, retry: 0, gaveUp: 0 };
  for (const row of rows ?? []) {
    const payload = {
      order_ref: (row.part_orders as { order_ref: string }).order_ref,
      status: row.status === "Delivered" ? "Delivered" : "Shipped",
      tracking_number: row.tracking_number,
      carrier: row.carrier,
    };
    let update: Record<string, unknown>;
    try {
      const res = await postToSalesforce(payload);
      const text = await res.text();
      if (res.ok || res.status === 409) {
        // 409 = Salesforce already has a later status; nothing left to send.
        update = { sf_synced_at: new Date().toISOString(), sf_last_error: null };
        summary.synced++;
      } else if (res.status === 400 || res.status === 404) {
        update = { sf_attempts: MAX_ATTEMPTS, sf_last_error: `${res.status} ${text}`.slice(0, 1000) }; // retrying won't help
        summary.gaveUp++;
      } else {
        update = { sf_attempts: row.sf_attempts + 1, sf_last_error: `${res.status} ${text}`.slice(0, 1000) };
        summary.retry++;
      }
    } catch (e) {
      update = { sf_attempts: row.sf_attempts + 1, sf_last_error: String(e).slice(0, 1000) };
      summary.retry++;
    }
    // Only sync bookkeeping columns change here, so the status-change triggers don't fire again.
    await db.from("shipments").update(update).eq("id", row.id);
  }
  return Response.json(summary);
});
