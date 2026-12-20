-- Payments, refunds, commission configuration, farmer payouts, and platform settings.
-- Client applications never insert or update payment records directly.

create type public.refund_status as enum ('requested', 'processing', 'completed', 'rejected', 'failed');
create type public.payout_status as enum ('pending', 'processing', 'paid', 'failed');

create table public.commission_settings (
  id uuid primary key default gen_random_uuid(),
  category_id uuid references public.categories (id) on delete cascade,
  rate_percent numeric(5, 2) not null check (rate_percent between 0 and 100),
  effective_from timestamptz not null default now(),
  effective_to timestamptz,
  is_active boolean not null default true,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (effective_to is null or effective_to > effective_from)
);

-- At most one active commission row for the default (null category) and one per category.
create unique index commission_settings_one_active_idx
  on public.commission_settings ((coalesce(category_id, '00000000-0000-0000-0000-000000000000'::uuid)))
  where is_active;

create trigger commission_settings_set_updated_at
  before update on public.commission_settings
  for each row execute function private.set_updated_at();

create table public.platform_settings (
  key text primary key check (key ~ '^[a-z][a-z0-9_]{1,60}$'),
  value jsonb not null,
  description text,
  is_public boolean not null default false,
  updated_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger platform_settings_set_updated_at
  before update on public.platform_settings
  for each row execute function private.set_updated_at();

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete restrict,
  customer_id uuid not null references public.profiles (id) on delete restrict,
  amount numeric(12, 2) not null check (amount > 0),
  method public.payment_method not null,
  status public.payment_status not null default 'pending',
  gateway text,
  gateway_order_id text,
  gateway_payment_id text,
  gateway_signature_verified boolean not null default false,
  idempotency_key text,
  failure_reason text,
  notes jsonb not null default '{}'::jsonb,
  paid_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index payments_idempotency_key_unique_idx
  on public.payments (idempotency_key) where idempotency_key is not null;
create unique index payments_gateway_order_unique_idx
  on public.payments (gateway, gateway_order_id) where gateway_order_id is not null;
create unique index payments_gateway_payment_unique_idx
  on public.payments (gateway, gateway_payment_id) where gateway_payment_id is not null;
create index payments_order_idx on public.payments (order_id);
create index payments_customer_idx on public.payments (customer_id, created_at desc);
create index payments_status_idx on public.payments (status);

create trigger payments_set_updated_at
  before update on public.payments
  for each row execute function private.set_updated_at();

create table public.refunds (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.payments (id) on delete restrict,
  order_id uuid not null references public.orders (id) on delete restrict,
  farmer_order_id uuid references public.farmer_orders (id) on delete set null,
  amount numeric(12, 2) not null check (amount > 0),
  status public.refund_status not null default 'requested',
  reason text,
  gateway_refund_id text,
  requested_by uuid references public.profiles (id) on delete set null,
  approved_by uuid references public.profiles (id) on delete set null,
  processed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index refunds_gateway_refund_unique_idx
  on public.refunds (gateway_refund_id) where gateway_refund_id is not null;
create index refunds_order_idx on public.refunds (order_id);
create index refunds_farmer_order_idx on public.refunds (farmer_order_id);
create index refunds_payment_idx on public.refunds (payment_id);
create index refunds_status_idx on public.refunds (status);

create trigger refunds_set_updated_at
  before update on public.refunds
  for each row execute function private.set_updated_at();

create table public.farmer_payouts (
  id uuid primary key default gen_random_uuid(),
  farmer_id uuid not null references public.farmer_profiles (id) on delete restrict,
  amount numeric(12, 2) not null check (amount > 0),
  status public.payout_status not null default 'pending',
  period_start date,
  period_end date,
  reference_no text,
  note text,
  processed_by uuid references public.profiles (id) on delete set null,
  processed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (period_start is null or period_end is null or period_end >= period_start)
);

create index farmer_payouts_farmer_idx on public.farmer_payouts (farmer_id, created_at desc);
create index farmer_payouts_status_idx on public.farmer_payouts (status);

create trigger farmer_payouts_set_updated_at
  before update on public.farmer_payouts
  for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------
-- Privileges and RLS. Writes happen through backend functions and webhooks.
-- ---------------------------------------------------------------------------

revoke all on public.commission_settings, public.platform_settings, public.payments,
  public.refunds, public.farmer_payouts from anon, authenticated;

grant select on public.commission_settings to authenticated;
grant insert, update, delete on public.commission_settings to authenticated;

grant select on public.platform_settings to anon, authenticated;
grant insert, update, delete on public.platform_settings to authenticated;

grant select on public.payments to authenticated;
grant select on public.refunds to authenticated;
grant select on public.farmer_payouts to authenticated;

grant all on public.commission_settings, public.platform_settings, public.payments,
  public.refunds, public.farmer_payouts to service_role;

alter table public.commission_settings enable row level security;
alter table public.platform_settings enable row level security;
alter table public.payments enable row level security;
alter table public.refunds enable row level security;
alter table public.farmer_payouts enable row level security;

create policy commission_settings_select on public.commission_settings
  for select to authenticated
  using (is_active or private.is_admin());

create policy commission_settings_admin_insert on public.commission_settings
  for insert to authenticated
  with check (private.is_admin());

create policy commission_settings_admin_update on public.commission_settings
  for update to authenticated
  using (private.is_admin())
  with check (private.is_admin());

create policy commission_settings_admin_delete on public.commission_settings
  for delete to authenticated
  using (private.is_admin());

create policy platform_settings_select on public.platform_settings
  for select to anon, authenticated
  using (is_public or private.is_admin());

create policy platform_settings_admin_insert on public.platform_settings
  for insert to authenticated
  with check (private.is_admin());

create policy platform_settings_admin_update on public.platform_settings
  for update to authenticated
  using (private.is_admin())
  with check (private.is_admin());

create policy platform_settings_admin_delete on public.platform_settings
  for delete to authenticated
  using (private.is_admin());

create policy payments_select_own_or_admin on public.payments
  for select to authenticated
  using (customer_id = auth.uid() or private.is_admin());

create policy refunds_select_related on public.refunds
  for select to authenticated
  using (
    private.is_admin()
    or private.owns_order(order_id)
    or (farmer_order_id is not null and private.farmer_owns_farmer_order(farmer_order_id))
  );

create policy farmer_payouts_select_own_or_admin on public.farmer_payouts
  for select to authenticated
  using (farmer_id = private.current_farmer_id() or private.is_admin());
