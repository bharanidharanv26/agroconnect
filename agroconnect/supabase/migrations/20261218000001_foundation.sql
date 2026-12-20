-- AgroConnect foundation: private schema, shared triggers, and health check.
-- Migrations are ordered and must be applied in filename order.

create schema if not exists private;

revoke all on schema private from public;
grant usage on schema private to anon, authenticated, service_role;

-- Internal functions must be granted explicitly. Never expose them by default.
alter default privileges in schema private revoke execute on functions from public;

create or replace function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

revoke all on function private.set_updated_at() from public, anon, authenticated;
grant execute on function private.set_updated_at() to service_role;

-- Public, read-only readiness probe. Used by the app setup screen.
create or replace function public.health_check()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'status', 'ok',
    'service', 'agroconnect',
    'schema_version', 1,
    'server_time', now()
  );
$$;

revoke all on function public.health_check() from public, anon, authenticated;
grant execute on function public.health_check() to anon, authenticated, service_role;
