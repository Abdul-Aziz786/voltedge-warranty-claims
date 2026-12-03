-- Shipment → Salesforce sync, outbox pattern.
--  * shipments rows carry their own sync state (sf_synced_at / sf_attempts / sf_last_error).
--  * Any insert or status change marks the row unsynced and "rings the doorbell": pg_net calls the
--    sync-shipments Edge Function. pg_cron rings it every 5 minutes as well, so a missed or failed
--    call is retried. The function ignores the request body and only processes unsynced rows.
--  * The doorbell carries a shared secret that is generated and kept inside the database (Vault);
--    the Edge Function verifies it through check_sync_secret(), so the secret never leaves Postgres.

create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron;

alter table public.shipments
  add column sf_synced_at   timestamptz,
  add column sf_attempts    integer not null default 0,
  add column sf_last_error  text;
create index shipments_unsynced_idx on public.shipments (updated_at) where sf_synced_at is null;

-- Doorbell secret, generated here and never printed.
select vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'sync_shipments_secret',
                           'Shared secret between pg_net/pg_cron and the sync-shipments Edge Function');

create or replace function public.check_sync_secret(p_secret text)
returns boolean
language sql
security definer
set search_path = ''
as $$
  select exists (
    select 1 from vault.decrypted_secrets
    where name = 'sync_shipments_secret' and decrypted_secret = p_secret
  );
$$;
revoke execute on function public.check_sync_secret(text) from public, anon, authenticated;
grant execute on function public.check_sync_secret(text) to service_role;

create or replace function public.ring_shipment_sync()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform net.http_post(
    url     := 'https://fmgugqojazihfeqmfbvy.supabase.co/functions/v1/sync-shipments',
    body    := '{}'::jsonb,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-sync-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'sync_shipments_secret'))
  );
end;
$$;
revoke execute on function public.ring_shipment_sync() from public, anon, authenticated;

-- A new shipment or a status change must be (re)sent to Salesforce.
create or replace function public.shipments_mark_unsynced()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' or new.status is distinct from old.status then
    new.sf_synced_at := null;
    new.sf_attempts := 0;
    new.sf_last_error := null;
  end if;
  return new;
end;
$$;
create trigger shipments_mark_unsynced
  before insert or update of status on public.shipments
  for each row execute function public.shipments_mark_unsynced();

create or replace function public.shipments_ring_sync()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform public.ring_shipment_sync();
  return null;
end;
$$;
create trigger shipments_ring_sync
  after insert or update of status on public.shipments
  for each statement execute function public.shipments_ring_sync();

select cron.schedule('sync-shipments', '*/5 * * * *', 'select public.ring_shipment_sync()');

-- ERP operations (simulate the warehouse). Service role only.
create or replace function public.ship_part_order(p_order_ref text, p_carrier text default 'BlueDart')
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_order     public.part_orders;
  v_tracking  text;
begin
  select * into v_order from public.part_orders where order_ref = p_order_ref for update;
  if not found then
    raise exception 'unknown order_ref %', p_order_ref using errcode = '22023';
  end if;
  if v_order.status <> 'Confirmed' then
    raise exception 'only Confirmed orders can ship; % is %', p_order_ref, v_order.status using errcode = '22023';
  end if;

  update public.stock
    set on_hand = on_hand - v_order.quantity, reserved = reserved - v_order.quantity
    where part_code = v_order.part_code and warehouse = v_order.warehouse;
  v_tracking := 'VE' || upper(substr(md5(gen_random_uuid()::text), 1, 10));
  insert into public.shipments (part_order_id, carrier, tracking_number) values (v_order.id, p_carrier, v_tracking);
  update public.part_orders set status = 'Shipped' where id = v_order.id;

  return jsonb_build_object('order_ref', p_order_ref, 'status', 'Shipped', 'tracking_number', v_tracking);
end;
$$;

create or replace function public.deliver_shipment(p_tracking_number text)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_order_id uuid;
begin
  update public.shipments
    set status = 'Delivered', delivered_at = now()
    where tracking_number = p_tracking_number and status = 'In Transit'
    returning part_order_id into v_order_id;
  if v_order_id is null then
    raise exception 'no in-transit shipment %', p_tracking_number using errcode = '22023';
  end if;
  update public.part_orders set status = 'Delivered' where id = v_order_id;
  return jsonb_build_object('tracking_number', p_tracking_number, 'status', 'Delivered');
end;
$$;

revoke execute on function public.ship_part_order(text, text) from public, anon, authenticated;
revoke execute on function public.deliver_shipment(text) from public, anon, authenticated;
grant execute on function public.ship_part_order(text, text) to service_role;
grant execute on function public.deliver_shipment(text) to service_role;
