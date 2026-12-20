-- Shopping cart, parent orders, farmer fulfilment orders, items, and status history.

create type public.order_status as enum ('placed', 'processing', 'completed', 'cancelled', 'partially_cancelled');
create type public.fulfillment_status as enum (
  'pending', 'accepted', 'rejected', 'preparing', 'ready_for_pickup',
  'ready_for_delivery', 'out_for_delivery', 'delivered', 'completed',
  'cancelled', 'failed'
);
create type public.fulfillment_type as enum ('farmer_delivery', 'platform_delivery');
create type public.payment_method as enum ('cod', 'upi', 'online');
create type public.payment_status as enum ('pending', 'paid', 'failed', 'refunded', 'partially_refunded', 'cancelled');

create or replace function private.generate_order_number()
returns text
language sql
volatile
set search_path = ''
as $$
  select 'AG' || to_char(now(), 'YYMMDD')
    || upper(substr(md5(random()::text || clock_timestamp()::text || gen_random_uuid()::text), 1, 6));
$$;

revoke all on function private.generate_order_number() from public, anon, authenticated;
grant execute on function private.generate_order_number() to service_role;

create table public.cart_items (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles (id) on delete cascade,
  product_id uuid not null references public.products (id) on delete cascade,
  quantity numeric(12, 3) not null check (quantity > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (customer_id, product_id)
);

create index cart_items_customer_idx on public.cart_items (customer_id);

create trigger cart_items_set_updated_at
  before update on public.cart_items
  for each row execute function private.set_updated_at();

create table public.orders (
  id uuid primary key default gen_random_uuid(),
  order_number text not null unique default private.generate_order_number(),
  customer_id uuid not null references public.profiles (id) on delete restrict,
  status public.order_status not null default 'placed',
  subtotal numeric(12, 2) not null default 0 check (subtotal >= 0),
  delivery_charges numeric(12, 2) not null default 0 check (delivery_charges >= 0),
  discount_total numeric(12, 2) not null default 0 check (discount_total >= 0),
  tax_total numeric(12, 2) not null default 0 check (tax_total >= 0),
  grand_total numeric(12, 2) not null default 0 check (grand_total >= 0),
  payment_method public.payment_method not null,
  payment_status public.payment_status not null default 'pending',
  delivery_address jsonb not null check (jsonb_typeof(delivery_address) = 'object'),
  notes text check (notes is null or char_length(notes) <= 1000),
  placed_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, order_number),
  check (discount_total <= subtotal + delivery_charges + tax_total),
  check (grand_total = subtotal + delivery_charges + tax_total - discount_total)
);

create index orders_customer_idx on public.orders (customer_id, placed_at desc);
create index orders_status_idx on public.orders (status);
create index orders_payment_status_idx on public.orders (payment_status);
create index orders_placed_at_idx on public.orders (placed_at desc);

create trigger orders_set_updated_at
  before update on public.orders
  for each row execute function private.set_updated_at();

create table public.farmer_orders (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete cascade,
  order_number text not null,
  farmer_id uuid not null references public.farmer_profiles (id) on delete restrict,
  status public.fulfillment_status not null default 'pending',
  delivery_method public.fulfillment_type not null,
  subtotal numeric(12, 2) not null default 0 check (subtotal >= 0),
  delivery_charges numeric(12, 2) not null default 0 check (delivery_charges >= 0),
  discount_total numeric(12, 2) not null default 0 check (discount_total >= 0),
  tax_total numeric(12, 2) not null default 0 check (tax_total >= 0),
  total numeric(12, 2) not null default 0 check (total >= 0),
  commission_rate numeric(5, 2) not null default 0 check (commission_rate between 0 and 100),
  commission_amount numeric(12, 2) not null default 0 check (commission_amount >= 0),
  farmer_earnings numeric(12, 2) not null default 0 check (farmer_earnings >= 0),
  delivery_address jsonb not null check (jsonb_typeof(delivery_address) = 'object'),
  customer_name text not null,
  customer_phone text,
  cod_collected boolean not null default false,
  cancellation_reason text,
  accepted_at timestamptz,
  ready_at timestamptz,
  delivered_at timestamptz,
  completed_at timestamptz,
  cancelled_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (order_id, farmer_id),
  unique (id, order_id),
  foreign key (order_id, order_number) references public.orders (id, order_number) on update cascade on delete cascade,
  check (discount_total <= subtotal),
  check (commission_amount <= subtotal - discount_total),
  check (total = subtotal + delivery_charges + tax_total - discount_total),
  check (
    farmer_earnings = subtotal - discount_total - commission_amount
      + case when delivery_method = 'farmer_delivery' then delivery_charges else 0 end
  )
);

create index farmer_orders_farmer_idx on public.farmer_orders (farmer_id, created_at desc);
create index farmer_orders_order_idx on public.farmer_orders (order_id);
create index farmer_orders_status_idx on public.farmer_orders (status);

create trigger farmer_orders_set_updated_at
  before update on public.farmer_orders
  for each row execute function private.set_updated_at();

create table public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete cascade,
  farmer_order_id uuid not null,
  product_id uuid references public.products (id) on delete set null,
  farmer_id uuid not null references public.farmer_profiles (id) on delete restrict,
  product_name text not null,
  product_image_url text,
  unit public.selling_unit not null,
  unit_price numeric(12, 2) not null check (unit_price > 0),
  quantity numeric(12, 3) not null check (quantity > 0),
  line_total numeric(14, 2) not null check (line_total >= 0),
  created_at timestamptz not null default now(),
  foreign key (farmer_order_id, order_id) references public.farmer_orders (id, order_id) on delete cascade,
  check (line_total = round(unit_price * quantity, 2))
);

create index order_items_order_idx on public.order_items (order_id);
create index order_items_farmer_order_idx on public.order_items (farmer_order_id);
create index order_items_farmer_idx on public.order_items (farmer_id);
create index order_items_product_idx on public.order_items (product_id);

create table public.order_status_history (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete cascade,
  farmer_order_id uuid references public.farmer_orders (id) on delete cascade,
  status text not null,
  note text,
  changed_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);

create index order_status_history_order_idx on public.order_status_history (order_id, created_at);
create index order_status_history_farmer_order_idx on public.order_status_history (farmer_order_id, created_at);

-- ---------------------------------------------------------------------------
-- Order helpers and integrity triggers.
-- ---------------------------------------------------------------------------

create or replace function private.owns_order(p_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.orders o
    where o.id = p_order_id and o.customer_id = auth.uid()
  );
$$;

create or replace function private.farmer_has_order(p_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.farmer_orders fo
    where fo.order_id = p_order_id and fo.farmer_id = private.current_farmer_id()
  );
$$;

create or replace function private.farmer_owns_farmer_order(p_farmer_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.farmer_orders fo
    where fo.id = p_farmer_order_id and fo.farmer_id = private.current_farmer_id()
  );
$$;

-- Replaced in the delivery migration to add assigned delivery partners.
create or replace function private.can_view_order(p_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.is_admin()
    or private.owns_order(p_order_id)
    or private.farmer_has_order(p_order_id);
$$;

revoke all on function private.owns_order(uuid) from public, anon, authenticated;
revoke all on function private.farmer_has_order(uuid) from public, anon, authenticated;
revoke all on function private.farmer_owns_farmer_order(uuid) from public, anon, authenticated;
revoke all on function private.can_view_order(uuid) from public, anon, authenticated;
grant execute on function private.owns_order(uuid) to authenticated, service_role;
grant execute on function private.farmer_has_order(uuid) to authenticated, service_role;
grant execute on function private.farmer_owns_farmer_order(uuid) to authenticated, service_role;
grant execute on function private.can_view_order(uuid) to authenticated, service_role;

-- Financial, address, and ownership fields are immutable through the client API.
-- All trusted changes happen in SECURITY DEFINER RPCs or the service role.
create or replace function private.protect_farmer_order_fields()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user in ('postgres', 'supabase_admin', 'service_role') then
    return new;
  end if;
  if new.order_id is distinct from old.order_id
     or new.order_number is distinct from old.order_number
     or new.farmer_id is distinct from old.farmer_id
     or new.delivery_method is distinct from old.delivery_method
     or new.subtotal is distinct from old.subtotal
     or new.delivery_charges is distinct from old.delivery_charges
     or new.discount_total is distinct from old.discount_total
     or new.tax_total is distinct from old.tax_total
     or new.total is distinct from old.total
     or new.commission_rate is distinct from old.commission_rate
     or new.commission_amount is distinct from old.commission_amount
     or new.farmer_earnings is distinct from old.farmer_earnings
     or new.delivery_address is distinct from old.delivery_address
     or new.customer_name is distinct from old.customer_name
     or new.customer_phone is distinct from old.customer_phone
     or new.cod_collected is distinct from old.cod_collected
     or new.created_at is distinct from old.created_at then
    raise exception 'Order financial and delivery fields cannot be changed directly';
  end if;
  return new;
end;
$$;

revoke all on function private.protect_farmer_order_fields() from public, anon, authenticated;

create trigger farmer_orders_protect_fields
  before update on public.farmer_orders
  for each row execute function private.protect_farmer_order_fields();

create or replace function private.enforce_farmer_order_transition()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.status <> 'pending' then
      raise exception 'A farmer order must start as pending';
    end if;
    return new;
  end if;

  if new.status = old.status then
    return new;
  end if;

  if old.status = 'pending' and new.status in ('accepted', 'rejected', 'cancelled') then
    null;
  elsif old.status = 'accepted' and new.status in ('preparing', 'cancelled') then
    null;
  elsif old.status = 'preparing'
        and ((old.delivery_method = 'platform_delivery' and new.status = 'ready_for_pickup')
          or (old.delivery_method = 'farmer_delivery' and new.status = 'ready_for_delivery')
          or new.status = 'cancelled') then
    null;
  elsif old.status in ('ready_for_pickup', 'ready_for_delivery')
        and new.status in ('out_for_delivery', 'cancelled') then
    null;
  elsif old.status = 'out_for_delivery' and new.status in ('delivered', 'failed') then
    null;
  elsif old.status = 'delivered' and new.status = 'completed' then
    null;
  else
    raise exception 'Invalid farmer order status change: % -> %', old.status, new.status;
  end if;

  if new.status = 'accepted' and new.accepted_at is null then new.accepted_at := now(); end if;
  if new.status in ('ready_for_pickup', 'ready_for_delivery') and new.ready_at is null then new.ready_at := now(); end if;
  if new.status = 'delivered' and new.delivered_at is null then new.delivered_at := now(); end if;
  if new.status = 'completed' and new.completed_at is null then new.completed_at := now(); end if;
  if new.status in ('cancelled', 'rejected') and new.cancelled_at is null then new.cancelled_at := now(); end if;

  return new;
end;
$$;

revoke all on function private.enforce_farmer_order_transition() from public, anon, authenticated;

create trigger farmer_orders_enforce_transition
  before insert or update of status on public.farmer_orders
  for each row execute function private.enforce_farmer_order_transition();

-- ---------------------------------------------------------------------------
-- Privileges and RLS. Orders are created only by trusted RPCs (Phase 6).
-- ---------------------------------------------------------------------------

revoke all on public.cart_items, public.orders, public.farmer_orders, public.order_items,
  public.order_status_history from anon, authenticated;

grant select, insert, update, delete on public.cart_items to authenticated;
grant select on public.orders to authenticated;
grant select, update on public.farmer_orders to authenticated;
grant select on public.order_items to authenticated;
grant select on public.order_status_history to authenticated;

grant all on public.cart_items, public.orders, public.farmer_orders, public.order_items,
  public.order_status_history to service_role;

alter table public.cart_items enable row level security;
alter table public.orders enable row level security;
alter table public.farmer_orders enable row level security;
alter table public.order_items enable row level security;
alter table public.order_status_history enable row level security;

create policy cart_items_select_own on public.cart_items
  for select to authenticated
  using (customer_id = auth.uid());

create policy cart_items_insert_own on public.cart_items
  for insert to authenticated
  with check (
    customer_id = auth.uid()
    and private.current_user_role() = 'customer'
    and quantity > 0
    and private.is_product_public(product_id)
  );

create policy cart_items_update_own on public.cart_items
  for update to authenticated
  using (customer_id = auth.uid() and private.current_user_role() = 'customer')
  with check (
    customer_id = auth.uid()
    and private.current_user_role() = 'customer'
    and quantity > 0
    and private.is_product_public(product_id)
  );

create policy cart_items_delete_own on public.cart_items
  for delete to authenticated
  using (customer_id = auth.uid() and private.current_user_role() = 'customer');

-- Customers see their own parent orders. Farmers never read the parent order,
-- because it contains totals and addresses for other farmers in the same cart.
create policy orders_select_customer_or_admin on public.orders
  for select to authenticated
  using (customer_id = auth.uid() or private.is_admin());

create policy farmer_orders_select_own_or_admin on public.farmer_orders
  for select to authenticated
  using (farmer_id = private.current_farmer_id() or private.is_admin());

create policy farmer_orders_update_own_or_admin on public.farmer_orders
  for update to authenticated
  using (farmer_id = private.current_farmer_id() or private.is_admin())
  with check (farmer_id = private.current_farmer_id() or private.is_admin());

create policy order_items_select_related on public.order_items
  for select to authenticated
  using (
    private.is_admin()
    or private.owns_order(order_id)
    or private.farmer_owns_farmer_order(farmer_order_id)
  );

create policy order_status_history_select_related on public.order_status_history
  for select to authenticated
  using (
    private.is_admin()
    or private.owns_order(order_id)
    or (farmer_order_id is not null and private.farmer_owns_farmer_order(farmer_order_id))
    or (farmer_order_id is null and private.farmer_has_order(order_id))
  );
