-- Marketplace workflows: multi-farmer checkout, order status actions,
-- delivery assignment/status updates, farmer verification decisions, and
-- offline payout recording. All money and stock changes run in trusted RPCs.

alter table public.farmer_profiles
  add column if not exists delivery_mode public.fulfillment_type not null
    default 'platform_delivery';

-- ---------------------------------------------------------------------------
-- Internal: keep the parent order totals, status, and COD payment in sync with
-- its farmer fulfilment orders. Runs as owner, called only by trusted RPCs.
-- ---------------------------------------------------------------------------
create or replace function private.sync_parent_order(p_order_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_total_count integer;
  v_closed_count integer;
  v_active_count integer;
  v_delivered_count integer;
  v_pending_count integer;
  v_subtotal numeric(12, 2);
  v_delivery numeric(12, 2);
  v_tax numeric(12, 2);
  v_discount numeric(12, 2);
  v_grand numeric(12, 2);
  v_status public.order_status;
  v_payment_method public.payment_method;
begin
  select
    count(*),
    count(*) filter (where status in ('cancelled', 'rejected', 'failed')),
    count(*) filter (where status not in ('cancelled', 'rejected', 'failed')),
    count(*) filter (where status in ('delivered', 'completed')),
    count(*) filter (where status = 'pending')
  into v_total_count, v_closed_count, v_active_count, v_delivered_count, v_pending_count
  from public.farmer_orders
  where order_id = p_order_id;

  select
    coalesce(sum(subtotal), 0)::numeric(12, 2),
    coalesce(sum(delivery_charges), 0)::numeric(12, 2),
    coalesce(sum(tax_total), 0)::numeric(12, 2),
    coalesce(sum(discount_total), 0)::numeric(12, 2),
    coalesce(sum(total), 0)::numeric(12, 2)
  into v_subtotal, v_delivery, v_tax, v_discount, v_grand
  from public.farmer_orders
  where order_id = p_order_id
    and status not in ('cancelled', 'rejected', 'failed');

  if v_active_count = 0 then
    v_status := 'cancelled';
  elsif v_closed_count > 0 then
    v_status := 'partially_cancelled';
  elsif v_delivered_count = v_active_count then
    v_status := 'completed';
  elsif v_pending_count = v_active_count then
    v_status := 'placed';
  else
    v_status := 'processing';
  end if;

  update public.orders o
     set status = v_status,
         subtotal = v_subtotal,
         delivery_charges = v_delivery,
         tax_total = v_tax,
         discount_total = v_discount,
         grand_total = v_grand,
         payment_status = case
           when v_active_count = 0 and o.payment_method = 'cod' and o.payment_status = 'pending'
             then 'cancelled'::public.payment_status
           when v_active_count > 0 and v_delivered_count = v_active_count and o.payment_method = 'cod'
             then 'paid'::public.payment_status
           else o.payment_status
         end
   where o.id = p_order_id
  returning o.payment_method into v_payment_method;

  if v_active_count = 0 then
    update public.payments
       set status = 'cancelled'
     where order_id = p_order_id
       and status = 'pending';
  elsif v_delivered_count = v_active_count and v_payment_method = 'cod' then
    update public.payments
       set amount = v_grand,
           status = 'paid',
           paid_at = coalesce(paid_at, now())
     where order_id = p_order_id
       and method = 'cod'
       and status in ('pending', 'paid');
  elsif v_grand > 0 then
    update public.payments
       set amount = v_grand
     where order_id = p_order_id
       and method = 'cod'
       and status = 'pending';
  end if;
end;
$$;

revoke all on function private.sync_parent_order(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Customer checkout. Locks stock, validates visibility and pincode coverage,
-- recalculates prices and totals from database rows, splits by farmer, and
-- creates orders, farmer orders, items, deliveries, payments and history.
-- ---------------------------------------------------------------------------
create or replace function public.place_order(
  p_address_id uuid,
  p_payment_method text,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profile public.profiles;
  v_address public.customer_addresses;
  v_sp public.serviceable_pincodes;
  v_method_text text := lower(btrim(coalesce(p_payment_method, '')));
  v_method public.payment_method;
  v_cod_enabled boolean;
  v_base_fee numeric(12, 2);
  v_free_threshold numeric(12, 2);
  v_address_json jsonb;
  v_order public.orders;
  v_fo public.farmer_orders;
  v_row record;
  v_item record;
  v_items jsonb := '[]'::jsonb;
  v_farmer_ids uuid[] := array[]::uuid[];
  v_rate numeric(5, 2);
  v_stock numeric(12, 3);
  v_line_total numeric(14, 2);
  v_commission numeric(12, 2);
  v_subtotal numeric(12, 2);
  v_commission_amount numeric(12, 2);
  v_commission_rate numeric(5, 2);
  v_delivery numeric(12, 2);
  v_earnings numeric(12, 2);
  v_total numeric(12, 2);
  v_mode_text text;
  v_delivery_method public.fulfillment_type;
  v_first jsonb;
  v_pickup jsonb;
  v_farmer_id uuid;
  v_item_count integer;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  select * into v_profile from public.profiles where id = auth.uid();
  if not found or not v_profile.is_active or v_profile.role <> 'customer' then
    raise exception 'Only active customer accounts can place orders' using errcode = '42501';
  end if;

  select * into v_address
  from public.customer_addresses
  where id = p_address_id and customer_id = auth.uid();
  if not found then
    raise exception 'Delivery address not found';
  end if;

  if v_method_text not in ('cod', 'online', 'upi') then
    raise exception 'Invalid payment method';
  end if;
  if v_method_text <> 'cod' then
    raise exception 'Online payment is not enabled yet. Choose Cash on Delivery.';
  end if;
  v_method := v_method_text::public.payment_method;

  select * into v_sp
  from public.serviceable_pincodes
  where pincode = v_address.pincode and is_serviceable;
  if not found then
    raise exception 'Delivery is not available for pincode %', v_address.pincode;
  end if;

  select coalesce((value #>> '{}')::boolean, true) into v_cod_enabled
  from public.platform_settings where key = 'cod_enabled';
  if v_cod_enabled is null then v_cod_enabled := true; end if;
  if not v_cod_enabled or not v_sp.cod_available then
    raise exception 'Cash on Delivery is not available for this pincode';
  end if;

  select coalesce((value #>> '{}')::numeric, 40) into v_base_fee
  from public.platform_settings where key = 'delivery_base_fee';
  select coalesce((value #>> '{}')::numeric, 999) into v_free_threshold
  from public.platform_settings where key = 'free_delivery_threshold';
  if v_base_fee is null then v_base_fee := 40; end if;
  if v_free_threshold is null then v_free_threshold := 999; end if;

  if not exists (select 1 from public.cart_items where customer_id = auth.uid()) then
    raise exception 'Your cart is empty';
  end if;

  for v_row in
    select
      ci.product_id, ci.quantity, p.name, p.price, p.unit,
      p.min_order_quantity, p.max_order_quantity, p.is_active, p.is_available,
      p.delivery_available, p.farmer_id, p.category_id,
      c.is_active as category_active,
      f.verification_status, f.is_active as farmer_active, f.user_id as farmer_user_id,
      f.farm_name, f.district, f.city, f.pincode as farm_pincode,
      f.village, f.taluk, f.state as farm_state, f.delivery_mode
    from public.cart_items ci
    join public.products p on p.id = ci.product_id
    join public.categories c on c.id = p.category_id
    join public.farmer_profiles f on f.id = p.farmer_id
    where ci.customer_id = auth.uid()
    order by p.farmer_id, ci.created_at
  loop
    if not v_row.is_active
       or not v_row.is_available
       or not v_row.category_active
       or v_row.verification_status <> 'approved'
       or not v_row.farmer_active then
      raise exception 'Product % is no longer available', v_row.name;
    end if;
    if not v_row.delivery_available then
      raise exception 'Delivery is not available for %', v_row.name;
    end if;

    select quantity_available into v_stock
    from public.product_inventory
    where product_id = v_row.product_id
    for update;
    if v_stock is null then v_stock := 0; end if;

    if v_row.quantity < v_row.min_order_quantity then
      raise exception 'Minimum order quantity for % is %', v_row.name, v_row.min_order_quantity;
    end if;
    if v_row.quantity > v_row.max_order_quantity then
      raise exception 'Maximum order quantity for % is %', v_row.name, v_row.max_order_quantity;
    end if;
    if v_stock < v_row.quantity then
      raise exception 'Not enough stock for %', v_row.name;
    end if;

    if not exists (
      select 1 from public.farmer_serviceable_pincodes fsp
      where fsp.farmer_id = v_row.farmer_id
        and fsp.pincode = v_address.pincode
        and fsp.is_serviceable
    ) then
      raise exception 'Farmer % does not deliver to pincode %', v_row.farm_name, v_address.pincode;
    end if;

    v_line_total := round(v_row.price * v_row.quantity, 2);

    select cms.rate_percent into v_rate
    from public.commission_settings cms
    where cms.is_active
      and cms.effective_from <= now()
      and (cms.effective_to is null or cms.effective_to > now())
      and (cms.category_id = v_row.category_id or cms.category_id is null)
    order by (cms.category_id is not null) desc, cms.effective_from desc
    limit 1;
    if v_rate is null then v_rate := 0; end if;
    v_commission := round(v_line_total * v_rate / 100, 2);

    v_items := v_items || jsonb_build_array(jsonb_build_object(
      'product_id', v_row.product_id,
      'farmer_id', v_row.farmer_id,
      'farmer_user_id', v_row.farmer_user_id,
      'farm_name', v_row.farm_name,
      'farm_village', v_row.village,
      'farm_taluk', v_row.taluk,
      'farm_city', v_row.city,
      'farm_district', v_row.district,
      'farm_state', v_row.farm_state,
      'farm_pincode', v_row.farm_pincode,
      'delivery_mode', v_row.delivery_mode::text,
      'product_name', v_row.name,
      'unit', v_row.unit::text,
      'unit_price', v_row.price,
      'quantity', v_row.quantity,
      'line_total', v_line_total,
      'commission_amount', v_commission
    ));

    if not (v_row.farmer_id = any(v_farmer_ids)) then
      v_farmer_ids := array_append(v_farmer_ids, v_row.farmer_id);
    end if;
  end loop;

  v_address_json := jsonb_build_object(
    'address_id', v_address.id,
    'label', v_address.label,
    'recipient_name', v_address.recipient_name,
    'phone', v_address.phone,
    'line1', v_address.line1,
    'line2', v_address.line2,
    'city', v_address.city,
    'district', v_address.district,
    'state', v_address.state,
    'taluk', v_address.taluk,
    'village', v_address.village,
    'pincode', trim(v_address.pincode)
  );

  insert into public.orders (
    customer_id, payment_method, payment_status, delivery_address, notes
  )
  values (
    auth.uid(), v_method, 'pending', v_address_json,
    nullif(left(btrim(coalesce(p_notes, '')), 1000), '')
  )
  returning * into v_order;

  foreach v_farmer_id in array v_farmer_ids loop
    select
      coalesce(sum((it ->> 'line_total')::numeric), 0)::numeric(12, 2),
      coalesce(sum((it ->> 'commission_amount')::numeric), 0)::numeric(12, 2),
      count(*)::integer
    into v_subtotal, v_commission_amount, v_item_count
    from jsonb_array_elements(v_items) it
    where it ->> 'farmer_id' = v_farmer_id::text;

    select it into v_first
    from jsonb_array_elements(v_items) it
    where it ->> 'farmer_id' = v_farmer_id::text
    limit 1;

    v_mode_text := coalesce(v_first ->> 'delivery_mode', 'platform_delivery');
    v_delivery_method := v_mode_text::public.fulfillment_type;

    if v_subtotal >= v_free_threshold then
      v_delivery := 0;
    else
      v_delivery := case when v_sp.delivery_fee > 0 then v_sp.delivery_fee else v_base_fee end;
    end if;

    v_commission_rate := case
      when v_subtotal > 0 then least(100, round(v_commission_amount / v_subtotal * 100, 2))
      else 0
    end;
    v_earnings := v_subtotal - v_commission_amount
      + case when v_delivery_method = 'farmer_delivery' then v_delivery else 0 end;
    v_total := v_subtotal + v_delivery;

    insert into public.farmer_orders (
      order_id, order_number, farmer_id, status, delivery_method,
      subtotal, delivery_charges, discount_total, tax_total, total,
      commission_rate, commission_amount, farmer_earnings,
      delivery_address, customer_name, customer_phone
    )
    values (
      v_order.id, v_order.order_number, v_farmer_id, 'pending', v_delivery_method,
      v_subtotal, v_delivery, 0, 0, v_total,
      v_commission_rate, v_commission_amount, v_earnings,
      v_address_json, v_profile.full_name, coalesce(v_address.phone, v_profile.phone)
    )
    returning * into v_fo;

    insert into public.order_items (
      order_id, farmer_order_id, product_id, farmer_id,
      product_name, unit, unit_price, quantity, line_total
    )
    select
      v_order.id, v_fo.id, (it ->> 'product_id')::uuid, v_farmer_id,
      it ->> 'product_name', (it ->> 'unit')::public.selling_unit,
      (it ->> 'unit_price')::numeric, (it ->> 'quantity')::numeric,
      (it ->> 'line_total')::numeric
    from jsonb_array_elements(v_items) it
    where it ->> 'farmer_id' = v_farmer_id::text;

    update public.product_inventory pi
       set quantity_available = pi.quantity_available - (it ->> 'quantity')::numeric
      from jsonb_array_elements(v_items) it
     where it ->> 'farmer_id' = v_farmer_id::text
       and pi.product_id = (it ->> 'product_id')::uuid;

    if v_delivery_method = 'platform_delivery' then
      v_pickup := jsonb_build_object(
        'farm_name', v_first ->> 'farm_name',
        'village', v_first ->> 'farm_village',
        'taluk', v_first ->> 'farm_taluk',
        'city', v_first ->> 'farm_city',
        'district', v_first ->> 'farm_district',
        'state', v_first ->> 'farm_state',
        'pincode', trim(coalesce(v_first ->> 'farm_pincode', ''))
      );
      insert into public.deliveries (
        farmer_order_id, status, pickup_address, delivery_address, delivery_fee
      )
      values (v_fo.id, 'awaiting_assignment', v_pickup, v_address_json, v_delivery);
    end if;

    insert into public.order_status_history (order_id, farmer_order_id, status, note, changed_by)
    values (v_order.id, v_fo.id, 'pending', 'Order placed', auth.uid());

    insert into public.notifications (user_id, title, body, type, data)
    values (
      (v_first ->> 'farmer_user_id')::uuid,
      'New order received',
      'Order ' || v_order.order_number || ' has ' || v_item_count || ' item(s).',
      'order_placed',
      jsonb_build_object(
        'order_id', v_order.id,
        'farmer_order_id', v_fo.id,
        'order_number', v_order.order_number
      )
    );
  end loop;

  insert into public.order_status_history (order_id, status, note, changed_by)
  values (v_order.id, 'placed', 'Order placed', auth.uid());

  perform private.sync_parent_order(v_order.id);

  select * into v_order from public.orders where id = v_order.id;

  insert into public.payments (order_id, customer_id, amount, method, status, gateway, notes)
  values (
    v_order.id, auth.uid(), v_order.grand_total, v_method, 'pending', 'cod',
    jsonb_build_object('source', 'checkout', 'payment_method', v_method_text)
  );

  delete from public.cart_items where customer_id = auth.uid();

  insert into public.notifications (user_id, title, body, type, data)
  values (
    auth.uid(),
    'Order placed',
    'Order ' || v_order.order_number || ' was placed for ' || v_order.grand_total::text || ' INR.',
    'order_placed',
    jsonb_build_object('order_id', v_order.id, 'order_number', v_order.order_number)
  );

  return jsonb_build_object(
    'order_id', v_order.id,
    'order_number', v_order.order_number,
    'subtotal', v_order.subtotal,
    'delivery_charges', v_order.delivery_charges,
    'grand_total', v_order.grand_total,
    'farmer_order_count', cardinality(v_farmer_ids)
  );
end;
$$;

revoke all on function public.place_order(uuid, text, text) from public, anon, authenticated;
grant execute on function public.place_order(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Farmer (or admin) changes a farmer order status with actor rules,
-- stock restore on rejection/cancellation/failure, history, and notifications.
-- ---------------------------------------------------------------------------
create or replace function public.update_farmer_order_status(
  p_farmer_order_id uuid,
  p_new_status text,
  p_reason text default null
)
returns public.farmer_orders
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_fo public.farmer_orders;
  v_farmer public.farmer_profiles;
  v_order public.orders;
  v_new public.fulfillment_status;
  v_is_admin boolean;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
  v_item record;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  select * into v_fo from public.farmer_orders where id = p_farmer_order_id for update;
  if not found then
    raise exception 'Order not found';
  end if;

  select * into v_farmer from public.farmer_profiles where id = v_fo.farmer_id;
  v_is_admin := private.is_admin();
  if not v_is_admin and v_farmer.user_id is distinct from auth.uid() then
    raise exception 'You cannot update this order' using errcode = '42501';
  end if;

  begin
    v_new := p_new_status::public.fulfillment_status;
  exception when invalid_text_representation then
    raise exception 'Invalid order status: %', p_new_status;
  end;

  if v_new in ('rejected', 'cancelled', 'failed')
     and (v_reason is null or char_length(v_reason) < 3) then
    raise exception 'Please give a short reason';
  end if;

  if not v_is_admin then
    if v_fo.status = 'pending' and v_new not in ('accepted', 'rejected', 'cancelled') then
      raise exception 'Invalid status change for this order';
    elsif v_fo.status = 'accepted' and v_new not in ('preparing', 'cancelled') then
      raise exception 'Invalid status change for this order';
    elsif v_fo.status = 'preparing' and not (
      (v_fo.delivery_method = 'platform_delivery' and v_new = 'ready_for_pickup')
      or (v_fo.delivery_method = 'farmer_delivery' and v_new = 'ready_for_delivery')
      or v_new = 'cancelled'
    ) then
      raise exception 'Invalid status change for this order';
    elsif v_fo.status in ('ready_for_pickup', 'ready_for_delivery') and not (
      (v_fo.delivery_method = 'farmer_delivery' and v_new = 'out_for_delivery')
      or v_new = 'cancelled'
    ) then
      raise exception 'Only a delivery partner or admin can dispatch a platform delivery';
    elsif v_fo.status = 'out_for_delivery' and v_fo.delivery_method = 'farmer_delivery'
          and v_new not in ('delivered', 'failed') then
      raise exception 'Invalid status change for this order';
    elsif v_fo.status = 'delivered' and v_new <> 'completed' then
      raise exception 'Invalid status change for this order';
    elsif v_fo.status in ('completed', 'rejected', 'cancelled', 'failed') then
      raise exception 'This order is already closed';
    end if;
  end if;

  update public.farmer_orders
     set status = v_new,
         cancellation_reason = case
           when v_new in ('rejected', 'cancelled', 'failed') then v_reason
           else cancellation_reason
         end,
         cod_collected = case
           when v_new = 'delivered' and not cod_collected
             and (select o.payment_method = 'cod' from public.orders o where o.id = order_id)
             then true
           else cod_collected
         end
   where id = p_farmer_order_id
  returning * into v_fo;

  if v_new in ('rejected', 'cancelled', 'failed') then
    for v_item in
      select product_id, quantity from public.order_items
      where farmer_order_id = p_farmer_order_id and product_id is not null
    loop
      update public.product_inventory
         set quantity_available = quantity_available + v_item.quantity
       where product_id = v_item.product_id;
    end loop;
  end if;

  if v_new = 'failed' then
    update public.deliveries
       set status = 'failed', failure_reason = coalesce(v_reason, failure_reason)
     where farmer_order_id = p_farmer_order_id
       and status in ('assigned', 'picked_up', 'out_for_delivery');
  end if;

  insert into public.order_status_history (order_id, farmer_order_id, status, note, changed_by)
  values (
    v_fo.order_id, v_fo.id, v_new::text,
    case when v_reason is not null then v_reason else null end,
    auth.uid()
  );

  perform private.sync_parent_order(v_fo.order_id);

  select * into v_order from public.orders where id = v_fo.order_id;

  insert into public.notifications (user_id, title, body, type, data)
  values (
    v_order.customer_id,
    'Order update',
    'Order ' || v_order.order_number || ' is now ' || replace(v_new::text, '_', ' ') || '.',
    'order_status',
    jsonb_build_object(
      'order_id', v_order.id,
      'farmer_order_id', v_fo.id,
      'status', v_new::text
    )
  );

  return v_fo;
end;
$$;

revoke all on function public.update_farmer_order_status(uuid, text, text) from public, anon, authenticated;
grant execute on function public.update_farmer_order_status(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Customer confirms receipt of delivered farmer orders.
-- ---------------------------------------------------------------------------
create or replace function public.confirm_order_received(p_order_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_fo public.farmer_orders;
  v_count integer := 0;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  if not exists (
    select 1 from public.orders where id = p_order_id and customer_id = auth.uid()
  ) then
    raise exception 'Order not found' using errcode = '42501';
  end if;

  for v_fo in
    select * from public.farmer_orders
    where order_id = p_order_id and status = 'delivered'
    for update
  loop
    update public.farmer_orders set status = 'completed' where id = v_fo.id;
    insert into public.order_status_history (order_id, farmer_order_id, status, note, changed_by)
    values (p_order_id, v_fo.id, 'completed', 'Receipt confirmed by customer', auth.uid());
    v_count := v_count + 1;
  end loop;

  if v_count = 0 then
    raise exception 'No delivered orders are waiting for confirmation';
  end if;

  perform private.sync_parent_order(p_order_id);
  return jsonb_build_object('completed_count', v_count);
end;
$$;

revoke all on function public.confirm_order_received(uuid) from public, anon, authenticated;
grant execute on function public.confirm_order_received(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Customer cancels an order while every farmer order is still pending.
-- ---------------------------------------------------------------------------
create or replace function public.cancel_order(p_order_id uuid, p_reason text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.orders;
  v_fo public.farmer_orders;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
  v_item record;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  select * into v_order from public.orders where id = p_order_id for update;
  if not found or v_order.customer_id <> auth.uid() then
    raise exception 'Order not found' using errcode = '42501';
  end if;

  if exists (
    select 1 from public.farmer_orders
    where order_id = p_order_id and status <> 'pending'
  ) then
    raise exception 'This order can no longer be cancelled because a farmer has started it';
  end if;

  if v_reason is null or char_length(v_reason) < 3 then
    raise exception 'Please give a short reason';
  end if;

  for v_fo in
    select * from public.farmer_orders where order_id = p_order_id for update
  loop
    update public.farmer_orders
       set status = 'cancelled', cancellation_reason = v_reason
     where id = v_fo.id;
    update public.deliveries
       set status = 'cancelled', failure_reason = v_reason
     where farmer_order_id = v_fo.id and status = 'awaiting_assignment';
    for v_item in
      select product_id, quantity from public.order_items
      where farmer_order_id = v_fo.id and product_id is not null
    loop
      update public.product_inventory
         set quantity_available = quantity_available + v_item.quantity
       where product_id = v_item.product_id;
    end loop;
    insert into public.order_status_history (order_id, farmer_order_id, status, note, changed_by)
    values (p_order_id, v_fo.id, 'cancelled', v_reason, auth.uid());
  end loop;

  perform private.sync_parent_order(p_order_id);
  return jsonb_build_object('cancelled', true);
end;
$$;

revoke all on function public.cancel_order(uuid, text) from public, anon, authenticated;
grant execute on function public.cancel_order(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Admin assigns or reassigns a delivery partner to a platform delivery.
-- ---------------------------------------------------------------------------
create or replace function public.assign_delivery(p_delivery_id uuid, p_partner_id uuid)
returns public.deliveries
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_delivery public.deliveries;
  v_partner public.delivery_partners;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not private.is_admin() then
    raise exception 'Only an administrator can assign deliveries' using errcode = '42501';
  end if;

  select * into v_delivery from public.deliveries where id = p_delivery_id for update;
  if not found then
    raise exception 'Delivery not found';
  end if;
  if v_delivery.status not in ('awaiting_assignment', 'assigned', 'failed') then
    raise exception 'This delivery can no longer be assigned';
  end if;

  select * into v_partner from public.delivery_partners where id = p_partner_id and is_active;
  if not found then
    raise exception 'Active delivery partner not found';
  end if;

  update public.deliveries
     set delivery_partner_id = p_partner_id,
         status = 'assigned'
   where id = p_delivery_id
  returning * into v_delivery;

  insert into public.notifications (user_id, title, body, type, data)
  values (
    v_partner.user_id,
    'New delivery assigned',
    'A delivery is ready for you to accept.',
    'delivery_assigned',
    jsonb_build_object('delivery_id', v_delivery.id, 'farmer_order_id', v_delivery.farmer_order_id)
  );

  return v_delivery;
end;
$$;

revoke all on function public.assign_delivery(uuid, uuid) from public, anon, authenticated;
grant execute on function public.assign_delivery(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Delivery partner (or admin) moves a delivery through its allowed statuses.
-- Side effects sync the farmer order, stock, totals, COD payment, history.
-- ---------------------------------------------------------------------------
create or replace function public.update_delivery_status(
  p_delivery_id uuid,
  p_new_status text,
  p_reason text default null
)
returns public.deliveries
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_delivery public.deliveries;
  v_new public.delivery_status;
  v_is_admin boolean;
  v_is_partner boolean;
  v_fo public.farmer_orders;
  v_order public.orders;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
  v_item record;
  v_fo_changed boolean := false;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  select * into v_delivery from public.deliveries where id = p_delivery_id for update;
  if not found then
    raise exception 'Delivery not found';
  end if;

  v_is_admin := private.is_admin();
  select exists (
    select 1 from public.delivery_partners dp
    where dp.id = v_delivery.delivery_partner_id
      and dp.user_id = auth.uid()
      and dp.is_active
  ) into v_is_partner;

  if not v_is_admin and not v_is_partner then
    raise exception 'You cannot update this delivery' using errcode = '42501';
  end if;

  begin
    v_new := p_new_status::public.delivery_status;
  exception when invalid_text_representation then
    raise exception 'Invalid delivery status: %', p_new_status;
  end;

  if v_new = 'failed' and (v_reason is null or char_length(v_reason) < 3) then
    raise exception 'Please give a short reason';
  end if;

  if not v_is_admin then
    if v_delivery.status = 'assigned' and v_new not in ('picked_up', 'out_for_delivery', 'failed') then
      raise exception 'Invalid delivery status change';
    elsif v_delivery.status = 'picked_up' and v_new not in ('out_for_delivery', 'failed') then
      raise exception 'Invalid delivery status change';
    elsif v_delivery.status = 'out_for_delivery' and v_new not in ('delivered', 'failed') then
      raise exception 'Invalid delivery status change';
    elsif v_delivery.status in ('awaiting_assignment', 'delivered', 'failed', 'cancelled') then
      raise exception 'This delivery cannot be updated now';
    end if;
  end if;

  select * into v_fo from public.farmer_orders where id = v_delivery.farmer_order_id for update;
  if not found then
    raise exception 'Farmer order not found';
  end if;

  if v_new in ('picked_up', 'out_for_delivery', 'delivered')
     and v_fo.status not in ('ready_for_pickup', 'out_for_delivery') then
    raise exception 'The farmer has not marked this order ready for pickup yet';
  end if;

  update public.deliveries
     set status = v_new,
         delivery_partner_id = case
           when delivery_partner_id is null and v_is_partner then private.current_delivery_partner_id()
           else delivery_partner_id
         end,
         failure_reason = case when v_new = 'failed' then v_reason else failure_reason end
   where id = p_delivery_id
  returning * into v_delivery;

  if v_new = 'out_for_delivery' then
    if v_fo.status = 'ready_for_pickup' then
      update public.farmer_orders
         set status = 'out_for_delivery',
             cod_collected = case
               when (select o.payment_method = 'cod' from public.orders o where o.id = v_fo.order_id)
                 then cod_collected else cod_collected end
       where id = v_fo.id
      returning * into v_fo;
      v_fo_changed := true;
    end if;
  elsif v_new = 'delivered' then
    if v_fo.status = 'out_for_delivery' then
      update public.farmer_orders
         set status = 'delivered',
             cod_collected = case
               when (select o.payment_method = 'cod' from public.orders o where o.id = v_fo.order_id)
                 then true else cod_collected end
       where id = v_fo.id
      returning * into v_fo;
      v_fo_changed := true;
    end if;
  elsif v_new = 'failed' then
    if v_fo.status = 'out_for_delivery' then
      update public.farmer_orders
         set status = 'failed', cancellation_reason = v_reason
       where id = v_fo.id
      returning * into v_fo;
      v_fo_changed := true;
      for v_item in
        select product_id, quantity from public.order_items
        where farmer_order_id = v_fo.id and product_id is not null
      loop
        update public.product_inventory
           set quantity_available = quantity_available + v_item.quantity
         where product_id = v_item.product_id;
      end loop;
      perform private.sync_parent_order(v_fo.order_id);
    end if;
  end if;

  if v_fo_changed then
    insert into public.order_status_history (order_id, farmer_order_id, status, note, changed_by)
    values (v_fo.order_id, v_fo.id, v_fo.status::text, v_reason, auth.uid());
    select * into v_order from public.orders where id = v_fo.order_id;
    insert into public.notifications (user_id, title, body, type, data)
    values (
      v_order.customer_id,
      'Delivery update',
      'Order ' || v_order.order_number || ' is now ' || replace(v_fo.status::text, '_', ' ') || '.',
      'delivery_status',
      jsonb_build_object('order_id', v_order.id, 'farmer_order_id', v_fo.id, 'status', v_fo.status::text)
    );
  end if;

  return v_delivery;
end;
$$;

revoke all on function public.update_delivery_status(uuid, text, text) from public, anon, authenticated;
grant execute on function public.update_delivery_status(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Admin verification decision and farmer resubmission.
-- ---------------------------------------------------------------------------
create or replace function public.review_farmer_verification(
  p_farmer_id uuid,
  p_status text,
  p_note text default null
)
returns public.farmer_profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_farmer public.farmer_profiles;
  v_status public.verification_status;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not private.is_admin() then
    raise exception 'Only an administrator can review farmer verification' using errcode = '42501';
  end if;

  begin
    v_status := p_status::public.verification_status;
  exception when invalid_text_representation then
    raise exception 'Invalid verification status';
  end;

  if v_status not in ('approved', 'rejected') then
    raise exception 'Verification status must be approved or rejected';
  end if;
  if v_status = 'rejected' and (v_note is null or char_length(v_note) < 3) then
    raise exception 'Please give a short rejection reason';
  end if;

  update public.farmer_profiles
     set verification_status = v_status,
         verification_note = v_note,
         verified_at = now(),
         verified_by = auth.uid()
   where id = p_farmer_id
  returning * into v_farmer;

  if not found then
    raise exception 'Farmer profile not found';
  end if;

  return v_farmer;
end;
$$;

revoke all on function public.review_farmer_verification(uuid, text, text) from public, anon, authenticated;
grant execute on function public.review_farmer_verification(uuid, text, text) to authenticated;

create or replace function public.resubmit_farmer_verification()
returns public.farmer_profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_farmer public.farmer_profiles;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  select * into v_farmer from public.farmer_profiles
  where user_id = auth.uid()
  for update;
  if not found then
    raise exception 'Farmer profile not found';
  end if;
  if v_farmer.verification_status <> 'rejected' then
    raise exception 'Only a rejected farm can be resubmitted';
  end if;

  update public.farmer_profiles
     set verification_status = 'pending',
         verification_note = null,
         verified_at = null,
         verified_by = null
   where id = v_farmer.id
  returning * into v_farmer;

  insert into public.notifications (user_id, title, body, type, data)
  select
    p.id,
    'Farmer verification resubmitted',
    v_farmer.farm_name || ' was resubmitted for verification.',
    'farmer_resubmitted',
    jsonb_build_object('farmer_id', v_farmer.id, 'farm_name', v_farmer.farm_name)
  from public.profiles p
  where p.role = 'admin' and p.is_active;

  return v_farmer;
end;
$$;

revoke all on function public.resubmit_farmer_verification() from public, anon, authenticated;
grant execute on function public.resubmit_farmer_verification() to authenticated;

-- ---------------------------------------------------------------------------
-- Admin records an offline farmer payout (bank/UPI transfer done outside the
-- app). A gateway-backed payout run can replace this later.
-- ---------------------------------------------------------------------------
create or replace function public.admin_record_payout(
  p_farmer_id uuid,
  p_amount numeric,
  p_period_start date default null,
  p_period_end date default null,
  p_reference_no text default null,
  p_note text default null
)
returns public.farmer_payouts
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payout public.farmer_payouts;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not private.is_admin() then
    raise exception 'Only an administrator can record payouts' using errcode = '42501';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Payout amount must be more than zero';
  end if;
  if not exists (select 1 from public.farmer_profiles where id = p_farmer_id) then
    raise exception 'Farmer profile not found';
  end if;

  insert into public.farmer_payouts (
    farmer_id, amount, status, period_start, period_end,
    reference_no, note, processed_by, processed_at
  )
  values (
    p_farmer_id, round(p_amount, 2), 'paid', p_period_start, p_period_end,
    nullif(btrim(coalesce(p_reference_no, '')), ''),
    nullif(btrim(coalesce(p_note, '')), ''),
    auth.uid(), now()
  )
  returning * into v_payout;

  insert into public.notifications (user_id, title, body, type, data)
  select
    fp.user_id,
    'Payout recorded',
    'A payout of ' || v_payout.amount::text || ' INR was recorded for your farm.',
    'payout_recorded',
    jsonb_build_object('payout_id', v_payout.id, 'amount', v_payout.amount)
  from public.farmer_profiles fp
  where fp.id = p_farmer_id;

  return v_payout;
end;
$$;

revoke all on function public.admin_record_payout(uuid, numeric, date, date, text, text)
  from public, anon, authenticated;
grant execute on function public.admin_record_payout(uuid, numeric, date, date, text, text)
  to authenticated;
