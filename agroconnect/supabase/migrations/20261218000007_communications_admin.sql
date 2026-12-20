-- Reviews, notifications, support tickets, audit logs, and their triggers.

create type public.ticket_status as enum ('open', 'in_progress', 'resolved', 'closed');

create or replace function private.generate_ticket_number()
returns text
language sql
volatile
set search_path = ''
as $$
  select 'TKT' || to_char(now(), 'YYMMDD')
    || upper(substr(md5(random()::text || clock_timestamp()::text || gen_random_uuid()::text), 1, 6));
$$;

revoke all on function private.generate_ticket_number() from public, anon, authenticated;
grant execute on function private.generate_ticket_number() to authenticated, service_role;

create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products (id) on delete cascade,
  customer_id uuid not null references public.profiles (id) on delete cascade,
  rating integer not null check (rating between 1 and 5),
  title text check (title is null or char_length(title) <= 120),
  comment text check (comment is null or char_length(comment) <= 2000),
  is_visible boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (customer_id, product_id)
);

create index reviews_product_idx on public.reviews (product_id, created_at desc);
create index reviews_customer_idx on public.reviews (customer_id);
create index reviews_visible_idx on public.reviews (is_visible);

create trigger reviews_set_updated_at
  before update on public.reviews
  for each row execute function private.set_updated_at();

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 200),
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  type text not null,
  data jsonb not null default '{}'::jsonb,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index notifications_user_idx on public.notifications (user_id, is_read, created_at desc);

create table public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  ticket_number text not null unique default private.generate_ticket_number(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  order_id uuid references public.orders (id) on delete set null,
  subject text not null check (char_length(btrim(subject)) between 3 and 150),
  description text not null check (char_length(btrim(description)) between 10 and 4000),
  category text not null default 'general' check (char_length(btrim(category)) between 2 and 50),
  priority text not null default 'medium' check (priority in ('low', 'medium', 'high', 'urgent')),
  status public.ticket_status not null default 'open',
  assigned_to uuid references public.profiles (id) on delete set null,
  resolution text,
  resolved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index support_tickets_user_idx on public.support_tickets (user_id, created_at desc);
create index support_tickets_status_idx on public.support_tickets (status, created_at desc);
create index support_tickets_order_idx on public.support_tickets (order_id);

create trigger support_tickets_set_updated_at
  before update on public.support_tickets
  for each row execute function private.set_updated_at();

create table public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references public.profiles (id) on delete set null,
  actor_role text,
  action text not null,
  entity_type text not null,
  entity_id text,
  old_data jsonb,
  new_data jsonb,
  created_at timestamptz not null default now()
);

create index audit_logs_created_idx on public.audit_logs (created_at desc);
create index audit_logs_entity_idx on public.audit_logs (entity_type, entity_id);
create index audit_logs_actor_idx on public.audit_logs (actor_id);

-- ---------------------------------------------------------------------------
-- Helpers.
-- ---------------------------------------------------------------------------

create or replace function private.has_purchased_product(p_product_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.order_items oi
    join public.farmer_orders fo on fo.id = oi.farmer_order_id
    join public.orders o on o.id = fo.order_id
    where oi.product_id = p_product_id
      and o.customer_id = auth.uid()
      and fo.status in ('delivered', 'completed')
  );
$$;

revoke all on function private.has_purchased_product(uuid) from public, anon, authenticated;
grant execute on function private.has_purchased_product(uuid) to authenticated, service_role;

-- Reviews must be tied to the reviewer, and the reviewer must have received the product.
create or replace function private.protect_review_fields()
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
  if new.product_id is distinct from old.product_id
     or new.customer_id is distinct from old.customer_id
     or new.created_at is distinct from old.created_at then
    raise exception 'Review product and customer cannot be changed';
  end if;
  return new;
end;
$$;

revoke all on function private.protect_review_fields() from public, anon, authenticated;

create trigger reviews_protect_fields
  before update on public.reviews
  for each row execute function private.protect_review_fields();

create or replace function private.protect_notification_fields()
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
  if new.user_id is distinct from old.user_id
     or new.title is distinct from old.title
     or new.body is distinct from old.body
     or new.type is distinct from old.type
     or new.data is distinct from old.data
     or new.created_at is distinct from old.created_at then
    raise exception 'Only the read flag can be changed on a notification';
  end if;
  return new;
end;
$$;

revoke all on function private.protect_notification_fields() from public, anon, authenticated;

create trigger notifications_protect_fields
  before update on public.notifications
  for each row execute function private.protect_notification_fields();

create or replace function private.protect_support_ticket_fields()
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
  if new.user_id is distinct from old.user_id
     or new.status is distinct from old.status
     or new.assigned_to is distinct from old.assigned_to
     or new.resolution is distinct from old.resolution
     or new.resolved_at is distinct from old.resolved_at
     or new.created_at is distinct from old.created_at then
    raise exception 'Only an administrator can change ticket status or assignment';
  end if;
  return new;
end;
$$;

revoke all on function private.protect_support_ticket_fields() from public, anon, authenticated;

create trigger support_tickets_protect_fields
  before update on public.support_tickets
  for each row execute function private.protect_support_ticket_fields();

-- Used by SECURITY DEFINER RPCs to record business actions.
create or replace function private.log_audit(
  p_action text,
  p_entity_type text,
  p_entity_id text,
  p_old_data jsonb default null,
  p_new_data jsonb default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.audit_logs (actor_id, actor_role, action, entity_type, entity_id, old_data, new_data)
  values (
    auth.uid(),
    private.current_user_role()::text,
    p_action,
    p_entity_type,
    p_entity_id,
    p_old_data,
    p_new_data
  );
end;
$$;

revoke all on function private.log_audit(text, text, text, jsonb, jsonb)
  from public, anon, authenticated;
grant execute on function private.log_audit(text, text, text, jsonb, jsonb) to service_role;

-- Direct admin changes made through the authenticated API are audited automatically.
create or replace function private.audit_admin_changes()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old jsonb;
  v_new jsonb;
  v_entity_id text;
begin
  if auth.uid() is null or not private.is_admin() then
    return null;
  end if;

  if tg_op = 'DELETE' then
    v_old := to_jsonb(old);
    v_new := null;
  elsif tg_op = 'UPDATE' then
    v_old := to_jsonb(old);
    v_new := to_jsonb(new);
  else
    v_old := null;
    v_new := to_jsonb(new);
  end if;

  v_entity_id := coalesce(
    v_new ->> 'id', v_old ->> 'id',
    v_new ->> 'user_id', v_old ->> 'user_id',
    v_new ->> 'key', v_old ->> 'key',
    v_new ->> 'pincode', v_old ->> 'pincode'
  );

  insert into public.audit_logs (actor_id, actor_role, action, entity_type, entity_id, old_data, new_data)
  values (auth.uid(), 'admin', lower(tg_op) || '_' || tg_table_name, tg_table_name, v_entity_id, v_old, v_new);

  return null;
end;
$$;

revoke all on function private.audit_admin_changes() from public, anon, authenticated;

-- Notify admins about new farmer registrations and notify farmers about decisions.
create or replace function private.notify_farmer_verification()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    insert into public.notifications (user_id, title, body, type, data)
    select
      p.id,
      'New farmer registration',
      new.farm_name || ' is waiting for verification.',
      'farmer_registered',
      jsonb_build_object('farmer_id', new.id, 'farm_name', new.farm_name)
    from public.profiles p
    where p.role = 'admin' and p.is_active;
    return null;
  end if;

  if new.verification_status is distinct from old.verification_status then
    insert into public.notifications (user_id, title, body, type, data)
    values (
      new.user_id,
      case new.verification_status
        when 'approved' then 'Farmer verification approved'
        when 'rejected' then 'Farmer verification rejected'
        else 'Farmer verification submitted'
      end,
      case new.verification_status
        when 'approved' then 'Your farm ' || new.farm_name || ' is approved. You can now publish products.'
        when 'rejected' then 'Your farm verification was rejected.' || coalesce(' Reason: ' || new.verification_note, '')
        else 'Your farm ' || new.farm_name || ' is waiting for verification.'
      end,
      'farmer_verification',
      jsonb_build_object(
        'farmer_id', new.id,
        'verification_status', new.verification_status::text,
        'verification_note', new.verification_note
      )
    );
  end if;

  return null;
end;
$$;

revoke all on function private.notify_farmer_verification() from public, anon, authenticated;

create trigger farmer_profiles_notify_verification
  after insert or update of verification_status on public.farmer_profiles
  for each row execute function private.notify_farmer_verification();

-- Attach audit triggers to tables that admins can change directly.
create trigger audit_admin_profiles after insert or update or delete on public.profiles
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_farmer_profiles after insert or update or delete on public.farmer_profiles
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_admin_profiles after insert or update or delete on public.admin_profiles
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_customer_addresses after insert or update or delete on public.customer_addresses
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_categories after insert or update or delete on public.categories
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_products after insert or update or delete on public.products
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_product_images after insert or update or delete on public.product_images
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_product_inventory after insert or update or delete on public.product_inventory
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_serviceable_pincodes after insert or update or delete on public.serviceable_pincodes
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_delivery_partners after insert or update or delete on public.delivery_partners
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_farmer_serviceable_pincodes
  after insert or update or delete on public.farmer_serviceable_pincodes
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_deliveries after insert or update or delete on public.deliveries
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_commission_settings after insert or update or delete on public.commission_settings
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_platform_settings after insert or update or delete on public.platform_settings
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_reviews after insert or update or delete on public.reviews
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_notifications after insert or update or delete on public.notifications
  for each row execute function private.audit_admin_changes();
create trigger audit_admin_support_tickets after insert or update or delete on public.support_tickets
  for each row execute function private.audit_admin_changes();

-- Public aggregate ratings. Views expose aggregates only, never reviewer identity.
create view public.product_ratings
with (security_barrier = true)
as
select
  r.product_id,
  round(avg(r.rating)::numeric, 2) as average_rating,
  count(*)::integer as review_count
from public.reviews r
where r.is_visible
group by r.product_id;

create view public.farmer_ratings
with (security_barrier = true)
as
select
  p.farmer_id,
  round(avg(r.rating)::numeric, 2) as average_rating,
  count(*)::integer as review_count
from public.reviews r
join public.products p on p.id = r.product_id
where r.is_visible
group by p.farmer_id;

revoke all on public.product_ratings, public.farmer_ratings from public, anon, authenticated;
grant select on public.product_ratings, public.farmer_ratings to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Privileges and RLS.
-- ---------------------------------------------------------------------------

revoke all on public.reviews, public.notifications, public.support_tickets, public.audit_logs
  from anon, authenticated;

grant select on public.reviews to anon, authenticated;
grant insert, update, delete on public.reviews to authenticated;

grant select, insert, update, delete on public.notifications to authenticated;

grant select, insert, update, delete on public.support_tickets to authenticated;

grant select on public.audit_logs to authenticated;

grant all on public.reviews, public.notifications, public.support_tickets, public.audit_logs
  to service_role;

alter table public.reviews enable row level security;
alter table public.notifications enable row level security;
alter table public.support_tickets enable row level security;
alter table public.audit_logs enable row level security;

create policy reviews_select_public on public.reviews
  for select to anon, authenticated
  using (is_visible and private.is_product_public(product_id));

create policy reviews_select_own_related on public.reviews
  for select to authenticated
  using (
    customer_id = auth.uid()
    or private.is_admin()
    or (is_visible and private.can_manage_product(product_id))
  );

create policy reviews_insert_purchaser on public.reviews
  for insert to authenticated
  with check (
    customer_id = auth.uid()
    and private.current_user_role() = 'customer'
    and private.has_purchased_product(product_id)
  );

create policy reviews_admin_insert on public.reviews
  for insert to authenticated
  with check (private.is_admin());

create policy reviews_update_own_or_admin on public.reviews
  for update to authenticated
  using (customer_id = auth.uid() or private.is_admin())
  with check (customer_id = auth.uid() or private.is_admin());

create policy reviews_delete_own_or_admin on public.reviews
  for delete to authenticated
  using (customer_id = auth.uid() or private.is_admin());

create policy notifications_select_own_or_admin on public.notifications
  for select to authenticated
  using (user_id = auth.uid() or private.is_admin());

create policy notifications_insert_admin on public.notifications
  for insert to authenticated
  with check (private.is_admin());

create policy notifications_update_own_or_admin on public.notifications
  for update to authenticated
  using (user_id = auth.uid() or private.is_admin())
  with check (user_id = auth.uid() or private.is_admin());

create policy notifications_delete_own_or_admin on public.notifications
  for delete to authenticated
  using (user_id = auth.uid() or private.is_admin());

create policy support_tickets_select_own_or_admin on public.support_tickets
  for select to authenticated
  using (user_id = auth.uid() or private.is_admin());

create policy support_tickets_insert_own_or_admin on public.support_tickets
  for insert to authenticated
  with check (
    (
      user_id = auth.uid()
      and status = 'open'
      and assigned_to is null
      and resolution is null
      and resolved_at is null
    )
    or private.is_admin()
  );

create policy support_tickets_update_own_or_admin on public.support_tickets
  for update to authenticated
  using (user_id = auth.uid() or private.is_admin())
  with check (user_id = auth.uid() or private.is_admin());

create policy support_tickets_delete_admin on public.support_tickets
  for delete to authenticated
  using (private.is_admin());

create policy audit_logs_select_admin on public.audit_logs
  for select to authenticated
  using (private.is_admin());
