-- Catalog: categories, products, images, and inventory.

create type public.selling_unit as enum ('kg', 'g500', 'gram', 'piece', 'dozen', 'bundle', 'bag', 'litre');

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (char_length(btrim(name)) between 2 and 100),
  name_ta text,
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  description text,
  icon text,
  image_url text,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index categories_active_sort_idx on public.categories (is_active, sort_order);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  farmer_id uuid not null references public.farmer_profiles (id) on delete cascade,
  category_id uuid not null references public.categories (id) on delete restrict,
  name text not null check (char_length(btrim(name)) between 2 and 150),
  name_ta text,
  description text not null check (char_length(btrim(description)) > 0),
  price numeric(12, 2) not null check (price > 0),
  unit public.selling_unit not null,
  min_order_quantity numeric(12, 3) not null default 1 check (min_order_quantity > 0),
  max_order_quantity numeric(12, 3) not null default 100 check (max_order_quantity > 0),
  harvest_date date,
  is_available boolean not null default true,
  delivery_available boolean not null default true,
  is_active boolean not null default true,
  search_vector tsvector generated always as (
    setweight(to_tsvector('simple', coalesce(name, '')), 'A')
    || setweight(to_tsvector('simple', coalesce(name_ta, '')), 'A')
    || setweight(to_tsvector('simple', coalesce(description, '')), 'B')
  ) stored,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (max_order_quantity >= min_order_quantity)
);

create index products_farmer_idx on public.products (farmer_id);
create index products_category_idx on public.products (category_id);
create index products_public_listing_idx on public.products (is_active, is_available, created_at desc);
create index products_price_idx on public.products (price);
create index products_search_idx on public.products using gin (search_vector);

create trigger products_set_updated_at
  before update on public.products
  for each row execute function private.set_updated_at();

create table public.product_images (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products (id) on delete cascade,
  storage_path text not null check (char_length(btrim(storage_path)) > 0),
  alt_text text,
  sort_order integer not null default 0,
  is_primary boolean not null default false,
  created_at timestamptz not null default now()
);

create index product_images_product_idx on public.product_images (product_id, sort_order);
create unique index product_images_one_primary_idx
  on public.product_images (product_id) where is_primary;
create unique index product_images_path_unique_idx
  on public.product_images (product_id, storage_path);

create table public.product_inventory (
  product_id uuid primary key references public.products (id) on delete cascade,
  quantity_available numeric(12, 3) not null default 0 check (quantity_available >= 0),
  low_stock_threshold numeric(12, 3) not null default 5 check (low_stock_threshold >= 0),
  updated_at timestamptz not null default now()
);

create trigger product_inventory_set_updated_at
  before update on public.product_inventory
  for each row execute function private.set_updated_at();

-- Catalog helpers. SECURITY DEFINER avoids recursive RLS between catalog tables.
create or replace function private.is_active_category(p_category_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.categories c
    where c.id = p_category_id and c.is_active
  );
$$;

create or replace function private.can_manage_product(p_product_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.is_admin() or exists (
    select 1 from public.products p
    where p.id = p_product_id
      and p.farmer_id = private.current_farmer_id()
  );
$$;

create or replace function private.is_product_public(p_product_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.products p
    join public.categories c on c.id = p.category_id
    join public.farmer_profiles f on f.id = p.farmer_id
    where p.id = p_product_id
      and p.is_active
      and p.is_available
      and c.is_active
      and f.verification_status = 'approved'
      and f.is_active
  );
$$;

revoke all on function private.is_active_category(uuid) from public, anon, authenticated;
revoke all on function private.can_manage_product(uuid) from public, anon, authenticated;
revoke all on function private.is_product_public(uuid) from public, anon, authenticated;
grant execute on function private.is_active_category(uuid) to anon, authenticated, service_role;
grant execute on function private.can_manage_product(uuid) to anon, authenticated, service_role;
grant execute on function private.is_product_public(uuid) to anon, authenticated, service_role;

-- Each product gets one inventory row. Stock starts at zero.
create or replace function private.create_product_inventory()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.product_inventory (product_id, quantity_available)
  values (new.id, 0)
  on conflict (product_id) do nothing;
  return new;
end;
$$;

revoke all on function private.create_product_inventory() from public, anon, authenticated;

create trigger products_create_inventory
  after insert on public.products
  for each row execute function private.create_product_inventory();

-- ---------------------------------------------------------------------------
-- Privileges and RLS.
-- ---------------------------------------------------------------------------

revoke all on public.categories, public.products, public.product_images, public.product_inventory
  from anon, authenticated;

grant select on public.categories to anon, authenticated;
grant insert, update, delete on public.categories to authenticated;

grant select on public.products to anon, authenticated;
grant insert, update, delete on public.products to authenticated;

grant select on public.product_images to anon, authenticated;
grant insert, update, delete on public.product_images to authenticated;

grant select on public.product_inventory to anon, authenticated;
grant update on public.product_inventory to authenticated;

grant all on public.categories, public.products, public.product_images, public.product_inventory
  to service_role;

alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.product_images enable row level security;
alter table public.product_inventory enable row level security;

create policy categories_select_active_or_admin on public.categories
  for select to anon, authenticated
  using (is_active or private.is_admin());

create policy categories_admin_insert on public.categories
  for insert to authenticated
  with check (private.is_admin());

create policy categories_admin_update on public.categories
  for update to authenticated
  using (private.is_admin())
  with check (private.is_admin());

create policy categories_admin_delete on public.categories
  for delete to authenticated
  using (private.is_admin());

create policy products_select_public_owner_admin on public.products
  for select to anon, authenticated
  using (
    private.is_admin()
    or farmer_id = private.current_farmer_id()
    or (
      is_active
      and is_available
      and private.is_active_category(category_id)
      and private.is_approved_farmer(farmer_id)
    )
  );

create policy products_insert_farmer_or_admin on public.products
  for insert to authenticated
  with check (farmer_id = private.current_farmer_id() or private.is_admin());

create policy products_update_owner_or_admin on public.products
  for update to authenticated
  using (farmer_id = private.current_farmer_id() or private.is_admin())
  with check (farmer_id = private.current_farmer_id() or private.is_admin());

create policy products_delete_owner_or_admin on public.products
  for delete to authenticated
  using (farmer_id = private.current_farmer_id() or private.is_admin());

create policy product_images_select_visible on public.product_images
  for select to anon, authenticated
  using (
    private.is_admin()
    or private.can_manage_product(product_id)
    or private.is_product_public(product_id)
  );

create policy product_images_insert_owner_or_admin on public.product_images
  for insert to authenticated
  with check (private.can_manage_product(product_id));

create policy product_images_update_owner_or_admin on public.product_images
  for update to authenticated
  using (private.can_manage_product(product_id))
  with check (private.can_manage_product(product_id));

create policy product_images_delete_owner_or_admin on public.product_images
  for delete to authenticated
  using (private.can_manage_product(product_id));

create policy product_inventory_select_visible on public.product_inventory
  for select to anon, authenticated
  using (
    private.is_admin()
    or private.can_manage_product(product_id)
    or private.is_product_public(product_id)
  );

create policy product_inventory_update_owner_or_admin on public.product_inventory
  for update to authenticated
  using (private.can_manage_product(product_id))
  with check (private.can_manage_product(product_id));
