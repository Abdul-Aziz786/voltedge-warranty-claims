-- VoltEdge mock ERP: spare parts catalog, warehouse stock, part orders from Salesforce, shipments.
-- RLS is enabled on every table with no policies: anon/authenticated keys get nothing.
-- Salesforce uses the secret (server-side) key, stored only in a Salesforce External Credential.

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- Parts catalog (mirrors Salesforce Part__c, keyed by ERP_Part_Code__c)
create table public.parts (
  part_code            text primary key,
  name                 text not null,
  unit_cost            numeric(12, 2) not null check (unit_cost >= 0),
  compatible_families  text[] not null default '{}',
  active               boolean not null default true,
  updated_at           timestamptz not null default now()
);

-- Stock per warehouse. reserved = allocated to confirmed orders, not yet shipped.
create table public.stock (
  part_code      text not null references public.parts (part_code),
  warehouse      text not null check (warehouse in ('CHN', 'DEL', 'MUM')),
  on_hand        integer not null default 0 check (on_hand >= 0),
  reserved       integer not null default 0 check (reserved >= 0),
  updated_at     timestamptz not null default now(),
  primary key (part_code, warehouse),
  check (reserved <= on_hand)
);

-- Orders placed by Salesforce. order_ref = Salesforce Part_Order__c.Order_Ref__c (idempotency key):
-- a retried request with the same order_ref must never create a second order.
create table public.part_orders (
  id                  uuid primary key default gen_random_uuid(),
  order_ref           text not null unique,
  part_code           text not null references public.parts (part_code),
  quantity            integer not null check (quantity > 0),
  warehouse           text not null check (warehouse in ('CHN', 'DEL', 'MUM')),
  status              text not null default 'Confirmed'
                        check (status in ('Confirmed', 'Backordered', 'Shipped', 'Delivered', 'Cancelled')),
  sf_work_order_id    text,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);
create index part_orders_part_code_idx on public.part_orders (part_code);
create index part_orders_status_idx on public.part_orders (status);

create table public.shipments (
  id               uuid primary key default gen_random_uuid(),
  part_order_id    uuid not null unique references public.part_orders (id),
  carrier          text not null,
  tracking_number  text not null unique,
  status           text not null default 'In Transit' check (status in ('In Transit', 'Delivered')),
  shipped_at       timestamptz not null default now(),
  delivered_at     timestamptz,
  updated_at       timestamptz not null default now()
);

create trigger parts_updated_at before update on public.parts
  for each row execute function public.set_updated_at();
create trigger stock_updated_at before update on public.stock
  for each row execute function public.set_updated_at();
create trigger part_orders_updated_at before update on public.part_orders
  for each row execute function public.set_updated_at();
create trigger shipments_updated_at before update on public.shipments
  for each row execute function public.set_updated_at();

alter table public.parts enable row level security;
alter table public.stock enable row level security;
alter table public.part_orders enable row level security;
alter table public.shipments enable row level security;
