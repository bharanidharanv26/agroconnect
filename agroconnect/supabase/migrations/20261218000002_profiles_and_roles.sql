-- Identity, roles, farmer profiles, admins, and customer addresses.

create type public.user_role as enum ('customer', 'farmer', 'delivery_partner', 'admin');
create type public.verification_status as enum ('pending', 'approved', 'rejected');

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  role public.user_role not null default 'customer',
  full_name text not null check (char_length(btrim(full_name)) between 2 and 120),
  phone text check (phone is null or phone ~ '^[6-9][0-9]{9}$'),
  email text,
  avatar_url text,
  preferred_language text not null default 'en' check (preferred_language in ('en', 'ta')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index profiles_phone_unique_idx on public.profiles (phone) where phone is not null;
create index profiles_role_idx on public.profiles (role);

create table public.farmer_profiles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles (id) on delete cascade,
  farm_name text not null check (char_length(btrim(farm_name)) between 2 and 150),
  description text check (description is null or char_length(description) <= 2000),
  state text not null default 'Tamil Nadu' check (char_length(btrim(state)) between 2 and 100),
  district text not null check (char_length(btrim(district)) between 2 and 100),
  taluk text,
  village text,
  city text,
  pincode char(6) check (pincode is null or pincode ~ '^[0-9]{6}$'),
  latitude double precision check (latitude is null or latitude between -90 and 90),
  longitude double precision check (longitude is null or longitude between -180 and 180),
  delivery_radius_km numeric(6, 2) not null default 15 check (delivery_radius_km between 0 and 500),
  verification_status public.verification_status not null default 'pending',
  verification_note text,
  verified_at timestamptz,
  verified_by uuid references public.profiles (id) on delete set null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index farmer_profiles_district_idx on public.farmer_profiles (district);
create index farmer_profiles_pincode_idx on public.farmer_profiles (pincode);
create index farmer_profiles_verification_idx on public.farmer_profiles (verification_status);

create table public.admin_profiles (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);

create table public.customer_addresses (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles (id) on delete cascade,
  label text not null default 'Home' check (char_length(btrim(label)) between 1 and 40),
  recipient_name text not null check (char_length(btrim(recipient_name)) between 2 and 120),
  phone text not null check (phone ~ '^[6-9][0-9]{9}$'),
  line1 text not null check (char_length(btrim(line1)) between 3 and 200),
  line2 text,
  city text not null check (char_length(btrim(city)) between 2 and 100),
  district text not null check (char_length(btrim(district)) between 2 and 100),
  state text not null default 'Tamil Nadu' check (char_length(btrim(state)) between 2 and 100),
  taluk text,
  village text,
  pincode char(6) not null check (pincode ~ '^[0-9]{6}$'),
  latitude double precision check (latitude is null or latitude between -90 and 90),
  longitude double precision check (longitude is null or longitude between -180 and 180),
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index customer_addresses_customer_idx on public.customer_addresses (customer_id);
create index customer_addresses_pincode_idx on public.customer_addresses (pincode);
create unique index customer_addresses_one_default_idx
  on public.customer_addresses (customer_id) where is_default;

-- ---------------------------------------------------------------------------
-- Role helpers. These are SECURITY DEFINER so policies can read role tables
-- without recursive RLS checks. Execute is granted only to helpers used by RLS.
-- ---------------------------------------------------------------------------

create or replace function private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role = 'admin'
      and p.is_active
  );
$$;

create or replace function private.current_user_role()
returns public.user_role
language sql
stable
security definer
set search_path = ''
as $$
  select p.role
  from public.profiles p
  where p.id = auth.uid()
  limit 1;
$$;

create or replace function private.current_farmer_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select f.id
  from public.farmer_profiles f
  where f.user_id = auth.uid()
  limit 1;
$$;

create or replace function private.is_approved_farmer(p_farmer_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.farmer_profiles f
    where f.id = p_farmer_id
      and f.verification_status = 'approved'
      and f.is_active
  );
$$;

revoke all on function private.is_admin() from public, anon, authenticated;
revoke all on function private.current_user_role() from public, anon, authenticated;
revoke all on function private.current_farmer_id() from public, anon, authenticated;
revoke all on function private.is_approved_farmer(uuid) from public, anon, authenticated;
grant execute on function private.is_admin() to anon, authenticated, service_role;
grant execute on function private.current_user_role() to anon, authenticated, service_role;
grant execute on function private.current_farmer_id() to anon, authenticated, service_role;
grant execute on function private.is_approved_farmer(uuid) to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Signup trigger: every new auth user starts as a customer.
-- Role must never come from user-controlled metadata.
-- ---------------------------------------------------------------------------

create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_full_name text;
  v_email text;
  v_phone text;
  v_clean_phone text;
begin
  v_email := nullif(btrim(coalesce(new.email, '')), '');
  v_full_name := btrim(coalesce(new.raw_user_meta_data ->> 'full_name', ''));
  if char_length(v_full_name) < 2 then
    v_full_name := coalesce(nullif(split_part(coalesce(v_email, ''), '@', 1), ''), 'Customer');
  end if;
  if char_length(v_full_name) < 2 then
    v_full_name := 'Customer';
  end if;

  v_phone := regexp_replace(coalesce(new.raw_user_meta_data ->> 'phone', new.phone, ''), '[^0-9]', '', 'g');
  if char_length(v_phone) >= 10 then
    v_phone := right(v_phone, 10);
  end if;
  if v_phone ~ '^[6-9][0-9]{9}$' then
    v_clean_phone := v_phone;
  else
    v_clean_phone := null;
  end if;

  begin
    insert into public.profiles (id, role, full_name, email, phone)
    values (new.id, 'customer', left(v_full_name, 120), v_email, v_clean_phone)
    on conflict (id) do nothing;
  exception
    when unique_violation then
      -- A duplicate phone must not block account creation. Keep the phone empty.
      insert into public.profiles (id, role, full_name, email, phone)
      values (new.id, 'customer', left(v_full_name, 120), v_email, null)
      on conflict (id) do nothing;
  end;

  return new;
end;
$$;

revoke all on function private.handle_new_user() from public, anon, authenticated;
grant execute on function private.handle_new_user() to service_role;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_user();

-- ---------------------------------------------------------------------------
-- Field protection and default-address triggers. These run as the invoker, so
-- current_user reflects the caller role. Service-role and SQL-editor changes
-- are trusted; RLS still decides which rows an authenticated user can change.
-- ---------------------------------------------------------------------------

create or replace function private.protect_profile_fields()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user in ('postgres', 'supabase_admin', 'service_role') then
    return new;
  end if;
  -- Admins can change roles and account status. Ordinary users cannot.
  if private.is_admin() then
    return new;
  end if;
  if new.id is distinct from old.id
     or new.role is distinct from old.role
     or new.is_active is distinct from old.is_active
     or new.email is distinct from old.email then
    raise exception 'Only an administrator can change role, email, or account status';
  end if;
  return new;
end;
$$;

revoke all on function private.protect_profile_fields() from public, anon, authenticated;

create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function private.set_updated_at();

create trigger profiles_protect_fields
  before update on public.profiles
  for each row execute function private.protect_profile_fields();

create or replace function private.protect_farmer_profile_fields()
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
  if new.id is distinct from old.id
     or new.user_id is distinct from old.user_id
     or new.verification_status is distinct from old.verification_status
     or new.verification_note is distinct from old.verification_note
     or new.verified_at is distinct from old.verified_at
     or new.verified_by is distinct from old.verified_by then
    raise exception 'Only an administrator can change farmer verification details';
  end if;
  return new;
end;
$$;

revoke all on function private.protect_farmer_profile_fields() from public, anon, authenticated;

create trigger farmer_profiles_set_updated_at
  before update on public.farmer_profiles
  for each row execute function private.set_updated_at();

create trigger farmer_profiles_protect_fields
  before update on public.farmer_profiles
  for each row execute function private.protect_farmer_profile_fields();

create or replace function private.ensure_single_default_address()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.is_default then
    update public.customer_addresses
       set is_default = false
     where customer_id = new.customer_id
       and id <> new.id
       and is_default;
  end if;
  return new;
end;
$$;

revoke all on function private.ensure_single_default_address() from public, anon, authenticated;

create trigger customer_addresses_set_updated_at
  before update on public.customer_addresses
  for each row execute function private.set_updated_at();

create trigger customer_addresses_single_default
  before insert or update of is_default on public.customer_addresses
  for each row execute function private.ensure_single_default_address();

-- ---------------------------------------------------------------------------
-- Farmer self-registration. Only a customer account can enroll once.
-- ---------------------------------------------------------------------------

create or replace function public.register_farmer(
  p_farm_name text,
  p_district text,
  p_state text default 'Tamil Nadu',
  p_taluk text default null,
  p_village text default null,
  p_city text default null,
  p_pincode text default null,
  p_description text default null
)
returns public.farmer_profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profile public.profiles;
  v_farmer public.farmer_profiles;
  v_pincode text;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  select * into v_profile
  from public.profiles
  where id = auth.uid()
  for update;

  if not found or not v_profile.is_active then
    raise exception 'Active account not found' using errcode = '42501';
  end if;

  if v_profile.role <> 'customer' then
    raise exception 'Only a customer account can register as a farmer' using errcode = '42501';
  end if;

  if exists (select 1 from public.farmer_profiles where user_id = auth.uid()) then
    raise exception 'A farmer profile already exists for this account' using errcode = '23505';
  end if;

  if p_farm_name is null or char_length(btrim(p_farm_name)) not between 2 and 150 then
    raise exception 'Farm name must be between 2 and 150 characters' using errcode = '22023';
  end if;
  if p_district is null or char_length(btrim(p_district)) not between 2 and 100 then
    raise exception 'District is required' using errcode = '22023';
  end if;

  v_pincode := nullif(btrim(coalesce(p_pincode, '')), '');
  if v_pincode is not null and v_pincode !~ '^[0-9]{6}$' then
    raise exception 'Pincode must have 6 digits' using errcode = '22023';
  end if;

  update public.profiles
     set role = 'farmer'
   where id = auth.uid();

  insert into public.farmer_profiles (
    user_id, farm_name, description, state, district, taluk, village, city, pincode
  )
  values (
    auth.uid(), btrim(p_farm_name), nullif(btrim(coalesce(p_description, '')), ''),
    btrim(p_state), btrim(p_district), nullif(btrim(coalesce(p_taluk, '')), ''),
    nullif(btrim(coalesce(p_village, '')), ''), nullif(btrim(coalesce(p_city, '')), ''),
    v_pincode
  )
  returning * into v_farmer;

  return v_farmer;
end;
$$;

revoke all on function public.register_farmer(text, text, text, text, text, text, text, text)
  from public, anon, authenticated;
grant execute on function public.register_farmer(text, text, text, text, text, text, text, text)
  to authenticated;

-- ---------------------------------------------------------------------------
-- Public farmer view. Exposes business details only for approved, active farms.
-- Runs with the view owner's rights so customer RLS on the base table stays tight.
-- ---------------------------------------------------------------------------

create view public.public_farmers
with (security_barrier = true)
as
select
  f.id,
  f.farm_name,
  f.description,
  f.state,
  f.district,
  f.taluk,
  f.village,
  f.city,
  f.pincode,
  f.latitude,
  f.longitude,
  f.delivery_radius_km,
  f.verification_status,
  f.verified_at,
  f.is_active,
  f.created_at
from public.farmer_profiles f
where f.verification_status = 'approved'
  and f.is_active;

revoke all on public.public_farmers from public, anon, authenticated;
grant select on public.public_farmers to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Privileges and row level security.
-- ---------------------------------------------------------------------------

revoke all on public.profiles, public.farmer_profiles, public.admin_profiles, public.customer_addresses
  from anon, authenticated;
grant select, update on public.profiles to authenticated;
grant select, update on public.farmer_profiles to authenticated;
grant select, insert, update, delete on public.admin_profiles to authenticated;
grant select, insert, update, delete on public.customer_addresses to authenticated;
grant all on public.profiles, public.farmer_profiles, public.admin_profiles, public.customer_addresses
  to service_role;

alter table public.profiles enable row level security;
alter table public.farmer_profiles enable row level security;
alter table public.admin_profiles enable row level security;
alter table public.customer_addresses enable row level security;

create policy profiles_select_own_or_admin on public.profiles
  for select to authenticated
  using (id = auth.uid() or private.is_admin());

create policy profiles_update_own_or_admin on public.profiles
  for update to authenticated
  using (id = auth.uid() or private.is_admin())
  with check (id = auth.uid() or private.is_admin());

create policy farmer_profiles_select_own_or_admin on public.farmer_profiles
  for select to authenticated
  using (user_id = auth.uid() or private.is_admin());

create policy farmer_profiles_update_own_or_admin on public.farmer_profiles
  for update to authenticated
  using (user_id = auth.uid() or private.is_admin())
  with check (user_id = auth.uid() or private.is_admin());

create policy admin_profiles_select_own_or_admin on public.admin_profiles
  for select to authenticated
  using (user_id = auth.uid() or private.is_admin());

create policy admin_profiles_insert_admin on public.admin_profiles
  for insert to authenticated
  with check (private.is_admin());

create policy admin_profiles_update_admin on public.admin_profiles
  for update to authenticated
  using (private.is_admin())
  with check (private.is_admin());

create policy admin_profiles_delete_admin on public.admin_profiles
  for delete to authenticated
  using (private.is_admin());

create policy customer_addresses_own_or_admin on public.customer_addresses
  for all to authenticated
  using (customer_id = auth.uid() or private.is_admin())
  with check (
    (customer_id = auth.uid() and private.current_user_role() = 'customer')
    or private.is_admin()
  );
