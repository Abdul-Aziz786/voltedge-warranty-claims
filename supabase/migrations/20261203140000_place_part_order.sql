-- place_part_order: called by Salesforce via POST /rest/v1/rpc/place_part_order.
--  * Idempotent: a repeated order_ref returns the existing order with "replayed": true, never a second order.
--  * Atomic: stock is reserved and the order inserted in one transaction.
--  * The stock row is locked FOR UPDATE first, so concurrent orders for the same part/warehouse queue up
--    and can't both take the last unit; the replay check runs after the lock so it sees committed orders.
create or replace function public.place_part_order(
  p_order_ref         text,
  p_part_code         text,
  p_quantity          integer,
  p_warehouse         text,
  p_sf_work_order_id  text default null
)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_stock   public.stock;
  v_order   public.part_orders;
  v_status  text;
begin
  if coalesce(trim(p_order_ref), '') = '' then
    raise exception 'order_ref is required' using errcode = '22023';
  end if;
  if p_quantity is null or p_quantity <= 0 then
    raise exception 'quantity must be positive' using errcode = '22023';
  end if;

  select * into v_stock
  from public.stock
  where part_code = p_part_code and warehouse = p_warehouse
  for update;
  if not found then
    raise exception 'unknown part % in warehouse %', p_part_code, p_warehouse using errcode = '22023';
  end if;

  select * into v_order from public.part_orders where order_ref = p_order_ref;
  if found then
    return jsonb_build_object(
      'order_ref', v_order.order_ref, 'status', v_order.status, 'warehouse', v_order.warehouse,
      'available', v_stock.on_hand - v_stock.reserved, 'replayed', true);
  end if;

  if v_stock.on_hand - v_stock.reserved >= p_quantity then
    update public.stock
      set reserved = reserved + p_quantity
      where part_code = p_part_code and warehouse = p_warehouse
      returning * into v_stock;
    v_status := 'Confirmed';
  else
    v_status := 'Backordered';
  end if;

  insert into public.part_orders (order_ref, part_code, quantity, warehouse, status, sf_work_order_id)
  values (p_order_ref, p_part_code, p_quantity, p_warehouse, v_status, p_sf_work_order_id)
  returning * into v_order;

  return jsonb_build_object(
    'order_ref', v_order.order_ref, 'status', v_order.status, 'warehouse', v_order.warehouse,
    'available', v_stock.on_hand - v_stock.reserved, 'replayed', false);
end;
$$;

-- Only the server-side secret key (service_role) may call it; the public anon key may not.
revoke execute on function public.place_part_order(text, text, integer, text, text) from public, anon, authenticated;
grant execute on function public.place_part_order(text, text, integer, text, text) to service_role;
