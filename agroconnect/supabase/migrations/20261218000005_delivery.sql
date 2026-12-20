-- Delivery: serviceable pincodes, farmer coverage, delivery partners, and deliveries.

create type public.delivery_status as enum (
  'awaiting_assignment', 'assigned', 'picked_up', 'out_for_delivery',
  'delivered', 'failed', 'cancelled'
);

create table public.serviceable_pincodes (
  pincode char(6) primary key check (pincode ~ '^[0-9]{6}$'),
  district text not null check (char_length(btrim(district)) between 2 and 100),
  state text not null default 'Tamil Nadu' check (char_length(btrim(state)) between 2 and 100),
  taluk text,
  city text,
  is_serviceable boolean not null default true,
  delivery_fee numeric(12, 2) not null default 0 check (delivery_fee >= 0),
  eta_min_days integer not null default 2 check (eta_min_days >= 0),
  eta_max_days integer not null default 4 check (eta_max_days >= eta_min_days),
  cod_available boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index serviceable_pincodes_district_idx on public.serviceable_pincodes (district);
create index serviceable_pincodes_serviceable_idx on public.serviceable_pincodes (is_serviceable);

create trigger serviceable_pincodes_set_updated_at
  before update on public.serviceable_pincodes
  for each row execute function private.set_updated_at();

create table public.delivery_partners (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles (id) on delete cascade,
  full_name text not null check (char_length(btrim(full_name)) between 2 and 120),
  phone text not null check (phone ~ '^[6-9][0-9]{9}$'),
  vehicle_type text,
  vehicle_number text,
  service_district text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index delivery_partners_active_idx on public.delivery_partners (is_active, service_district);

create trigger delivery_partners_set_updated_at
  before update on public.delivery_partners
  for each row execute function private.set_updated_at();

create table public.farmer_serviceable_pincodes (
  farmer_id uuid not null references public.farmer_profiles (id) on delete cascade,
  pincode char(6) not null references public.serviceable_pincodes (pincode) on delete cascade,
  is_serviceable boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (farmer_id, pincode)
);

create index farmer_serviceable_pincodes_pincode_idx on public.farmer_serviceable_pincodes (pincode);

create trigger farmer_serviceable_pincodes_set_updated_at
  before update on public.farmer_serviceable_pincodes
  for each row execute function private.set_updated_at();

create table public.deliveries (
  id uuid primary key default gen_random_uuid(),
  farmer_order_id uuid not null unique references public.farmer_orders (id) on delete cascade,
  delivery_partner_id uuid references public.delivery_partners (id) on delete set null,
  status public.delivery_status not null default 'awaiting_assignment',
  pickup_address jsonb not null default '{}'::jsonb check (jsonb_typeof(pickup_address) = 'object'),
  delivery_address jsonb not null check (jsonb_typeof(delivery_address) = 'object'),
  delivery_fee numeric(12, 2) not null default 0 check (delivery_fee >= 0),
  assigned_at timestamptz,
  picked_up_at timestamptz,
  delivered_at timestamptz,
  failed_at timestamptz,
  failure_reason text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index deliveries_partner_idx on public.deliveries (delivery_partner_id, status);
create index deliveries_status_idx on public.deliveries (status);

create trigger deliveries_set_updated_at
  before update on public.deliveries
  for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------
-- Delivery helpers.
-- ---------------------------------------------------------------------------

create or replace function private.current_delivery_partner_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select dp.id
  from public.delivery_partners dp
  where dp.user_id = auth.uid()
    and dp.is_active
  limit 1;
$$;

create or replace function private.is_delivery_partner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.current_delivery_partner_id() is not null;
$$;

create or replace function private.is_delivery_partner_for_order(p_farmer_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.deliveries d
    join public.delivery_partners dp on dp.id = d.delivery_partner_id
    where d.farmer_order_id = p_farmer_order_id
      and dp.user_id = auth.uid()
      and dp.is_active
  );
$$;

create or replace function private.can_view_farmer_order(p_farmer_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.is_admin()
    or private.farmer_owns_farmer_order(p_farmer_order_id)
    or exists (
      select 1 from public.farmer_orders fo
      where fo.id = p_farmer_order_id
        and private.owns_order(fo.order_id)
    )
    or private.is_delivery_partner_for_order(p_farmer_order_id);
$$;

-- Expanded version of the helper from the orders migration.
create or replace function private.can_view_order(p_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.is_admin()
    or private.owns_order(p_order_id)
    or private.farmer_has_order(p_order_id)
    or exists (
      select 1
      from public.farmer_orders fo
      join public.deliveries d on d.farmer_order_id = fo.id
      join public.delivery_partners dp on dp.id = d.delivery_partner_id
      where fo.order_id = p_order_id
        and dp.user_id = auth.uid()
        and dp.is_active
    );
$$;

revoke all on function private.current_delivery_partner_id() from public, anon, authenticated;
revoke all on function private.is_delivery_partner() from public, anon, authenticated;
revoke all on function private.is_delivery_partner_for_order(uuid) from public, anon, authenticated;
revoke all on function private.can_view_farmer_order(uuid) from public, anon, authenticated;
revoke all on function private.can_view_order(uuid) from public, anon, authenticated;
grant execute on function private.current_delivery_partner_id() to authenticated, service_role;
grant execute on function private.is_delivery_partner() to authenticated, service_role;
grant execute on function private.is_delivery_partner_for_order(uuid) to authenticated, service_role;
grant execute on function private.can_view_farmer_order(uuid) to authenticated, service_role;
grant execute on function private.can_view_order(uuid) to authenticated, service_role;

-- A delivery partner row must point to an account with the delivery_partner role.
create or replace function private.ensure_delivery_partner_role()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.profiles p
    where p.id = new.user_id and p.role = 'delivery_partner' and p.is_active
  ) then
    raise exception 'Delivery partner must be linked to an active delivery_partner account';
  end if;
  return new;
end;
$$;

revoke all on function private.ensure_delivery_partner_role() from public, anon, authenticated;

create trigger delivery_partners_require_role
  before insert or update of user_id on public.delivery_partners
  for each row execute function private.ensure_delivery_partner_role();

create or replace function private.protect_delivery_fields()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user in ('postgres', 'supabase_admin', 'service_role') then
    return new;
  end if;
  if private.is_admin() then
    return new;
  end if;
  if new.farmer_order_id is distinct from old.farmer_order_id
     or new.delivery_partner_id is distinct from old.delivery_partner_id
     or new.pickup_address is distinct from old.pickup_address
     or new.delivery_address is distinct from old.delivery_address
     or new.delivery_fee is distinct from old.delivery_fee
     or new.created_at is distinct from old.created_at then
    raise exception 'Only an administrator can change delivery assignment or fee fields';
  end if;
  return new;
end;
$$;

revoke all on function private.protect_delivery_fields() from public, anon, authenticated;

create trigger deliveries_protect_fields
  before update on public.deliveries
  for each row execute function private.protect_delivery_fields();

create or replace function private.enforce_delivery_transition()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.status <> 'awaiting_assignment' then
      raise exception 'A delivery must start as awaiting_assignment';
    end if;
    return new;
  end if;

  if new.status = old.status then
    return new;
  end if;

  if old.status = 'awaiting_assignment' and new.status in ('assigned', 'cancelled') then
    null;
  elsif old.status = 'assigned' and new.status in ('picked_up', 'failed', 'cancelled') then
    null;
  elsif old.status = 'picked_up' and new.status in ('out_for_delivery', 'failed') then
    null;
  elsif old.status = 'out_for_delivery' and new.status in ('delivered', 'failed') then
    null;
  elsif old.status = 'failed' and new.status = 'assigned' then
    null;
  else
    raise exception 'Invalid delivery status change: % -> %', old.status, new.status;
  end if;

  if new.status = 'assigned' and new.assigned_at is null then new.assigned_at := now(); end if;
  if new.status = 'picked_up' and new.picked_up_at is null then new.picked_up_at := now(); end if;
  if new.status = 'delivered' and new.delivered_at is null then new.delivered_at := now(); end if;
  if new.status = 'failed' and new.failed_at is null then new.failed_at := now(); end if;

  return new;
end;
$$;

revoke all on function private.enforce_delivery_transition() from public, anon, authenticated;

create trigger deliveries_enforce_transition
  before insert or update of status on public.deliveries
  for each row execute function private.enforce_delivery_transition();

-- ---------------------------------------------------------------------------
-- Privileges and RLS.
-- ---------------------------------------------------------------------------

revoke all on public.serviceable_pincodes, public.delivery_partners,
  public.farmer_serviceable_pincodes, public.deliveries from anon, authenticated;

grant select on public.serviceable_pincodes to anon, authenticated;
grant insert, update, delete on public.serviceable_pincodes to authenticated;

grant select on public.farmer_serviceable_pincodes to anon, authenticated;
grant insert, update, delete on public.farmer_serviceable_pincodes to authenticated;

grant select, insert, update, delete on public.delivery_partners to authenticated;

grant select, insert, update, delete on public.deliveries to authenticated;

grant all on public.serviceable_pincodes, public.delivery_partners,
  public.farmer_serviceable_pincodes, public.deliveries to service_role;

alter table public.serviceable_pincodes enable row level security;
alter table public.delivery_partners enable row level security;
alter table public.farmer_serviceable_pincodes enable row level security;
alter table public.deliveries enable row level security;

create policy serviceable_pincodes_select_public on public.serviceable_pincodes
  for select to anon, authenticated
  using (is_serviceable or private.is_admin());

create policy serviceable_pincodes_admin_insert on public.serviceable_pincodes
  for insert to authenticated
  with check (private.is_admin());

create policy serviceable_pincodes_admin_update on public.serviceable_pincodes
  for update to authenticated
  using (private.is_admin())
  with check (private.is_admin());

create policy serviceable_pincodes_admin_delete on public.serviceable_pincodes
  for delete to authenticated
  using (private.is_admin());

create policy delivery_partners_select_own_or_admin on public.delivery_partners
  for select to authenticated
  using (user_id = auth.uid() or private.is_admin());

create policy delivery_partners_admin_insert on public.delivery_partners
  for insert to authenticated
  with check (private.is_admin());

create policy delivery_partners_admin_update on public.delivery_partners
  for update to authenticated
  using (private.is_admin())
  with check (private.is_admin());

create policy delivery_partners_admin_delete on public.delivery_partners
  for delete to authenticated
  using (private.is_admin());

create policy farmer_serviceable_pincodes_select on public.farmer_serviceable_pincodes
  for select to anon, authenticated
  using (
    private.is_admin()
    or farmer_id = private.current_farmer_id()
    or private.is_approved_farmer(farmer_id)
  );

create policy farmer_serviceable_pincodes_insert_own on public.farmer_serviceable_pincodes
  for insert to authenticated
  with check (
    farmer_id = private.current_farmer_id()
    and is_serviceable
    and exists (
      select 1 from public.serviceable_pincodes sp
      where sp.pincode = pincode and sp.is_serviceable
    )
  );

create policy farmer_serviceable_pincodes_update_own on public.farmer_serviceable_pincodes
  for update to authenticated
  using (farmer_id = private.current_farmer_id() or private.is_admin())
  with check (
    (farmer_id = private.current_farmer_id() or private.is_admin())
    and exists (
      select 1 from public.serviceable_pincodes sp
      where sp.pincode = pincode and sp.is_serviceable
    )
  );

create policy farmer_serviceable_pincodes_delete_own on public.farmer_serviceable_pincodes
  for delete to authenticated
  using (farmer_id = private.current_farmer_id() or private.is_admin());

create policy deliveries_select_related on public.deliveries
  for select to authenticated
  using (private.can_view_farmer_order(farmer_order_id) or private.is_admin());

create policy deliveries_insert_admin on public.deliveries
  for insert to authenticated
  with check (private.is_admin());

create policy deliveries_update_admin_or_assigned on public.deliveries
  for update to authenticated
  using (private.is_admin() or private.is_delivery_partner_for_order(farmer_order_id))
  with check (private.is_admin() or private.is_delivery_partner_for_order(farmer_order_id));

create policy deliveries_delete_admin on public.deliveries
  for delete to authenticated
  using (private.is_admin());

-- Customers and assigned delivery partners can read their relevant farmer order.
create policy farmer_orders_select_related on public.farmer_orders
  for select to authenticated
  using (private.owns_order(order_id) or private.is_delivery_partner_for_order(id));

-- Assigned delivery partners can read items for their delivery only.
create policy order_items_select_delivery_partner on public.order_items
  for select to authenticated
  using (private.is_delivery_partner_for_order(farmer_order_id));

create policy order_status_history_select_delivery_partner on public.order_status_history
  for select to authenticated
  using (
    farmer_order_id is not null
    and private.is_delivery_partner_for_order(farmer_order_id)
  );
