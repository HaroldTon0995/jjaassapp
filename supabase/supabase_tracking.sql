-- Run this once in the Supabase SQL editor to enable live delivery tracking.

create table if not exists public.driver_locations (
  order_id   text primary key,
  driver_id  text,
  lat        double precision not null,
  lng        double precision not null,
  updated_at timestamptz not null default now()
);

-- Enable Row Level Security (RLS).
-- Hardened policies are defined in supabase_security_hardening.sql.
alter table public.driver_locations enable row level security;

drop policy if exists "driver_locations read"   on public.driver_locations;
drop policy if exists "driver_locations insert" on public.driver_locations;
drop policy if exists "driver_locations update" on public.driver_locations;

-- Enable realtime so customers/admins see the driver and orders update instantly.
alter table public.orders add column if not exists "deliveryNote" text;
do $$
begin
  if exists (
    select 1 from pg_tables
    where schemaname = 'public'
      and tablename = 'driver_locations'
  ) and not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'driver_locations'
  ) then
    alter publication supabase_realtime add table public.driver_locations;
  end if;

  if exists (
    select 1 from pg_tables
    where schemaname = 'public'
      and tablename = 'orders'
  ) and not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'orders'
  ) then
    alter publication supabase_realtime add table public.orders;
  end if;
end
$$;
