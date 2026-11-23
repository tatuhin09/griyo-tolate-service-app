begin;

-- Griyo Step 4B-1
-- Property schema/security reconciliation for the Firebase -> Supabase cutover.
-- This migration changes no Flutter traffic. Firebase remains the live property
-- backend until the later repository/backfill/parity steps are explicitly enabled.

-- ---------------------------------------------------------------------------
-- Canonical property fields
-- ---------------------------------------------------------------------------

alter table public.property_listings
  add column negotiation_mode text not null default 'not_specified',
  add column area_value numeric(12,2),
  add column area_unit text,
  add column building_id text,
  add column building_name text,
  add column unit_number text,
  add column floor_number text,
  add column firebase_owner_uid text,
  add column relisted_from uuid references public.property_listings(id) on delete set null;

-- Preserve any pre-cutover rows if they exist. The production project is
-- expected to have zero property rows at this stage, but the migration remains
-- deterministic if a development row was inserted earlier.
update public.property_listings
set negotiation_mode = case
  when negotiable then 'negotiable'
  else 'not_specified'
end;

update public.property_listings
set
  area_value = area_sqft,
  area_unit = case when area_sqft is null then null else 'sq_ft' end;

update public.property_listings
set rent_period = case lower(btrim(rent_period))
  when 'month' then 'monthly'
  when 'monthly' then 'monthly'
  when 'week' then 'weekly'
  when 'weekly' then 'weekly'
  when 'day' then 'daily'
  when 'daily' then 'daily'
  else 'monthly'
end;

alter table public.property_listings
  alter column rent_period set default 'monthly';

alter table public.property_listings
  drop column negotiable,
  drop column area_sqft;

alter table public.property_listings
  add constraint property_rent_period_values
    check (rent_period in ('monthly', 'weekly', 'daily')),
  add constraint property_negotiation_mode_values
    check (negotiation_mode in ('not_specified', 'negotiable', 'fixed')),
  add constraint property_area_value_range
    check (
      area_value is null
      or (
        area_value <> 'NaN'::numeric
        and area_value > 0
        and area_value < 100000000
      )
    ),
  add constraint property_area_unit_values
    check (
      area_unit is null
      or area_unit in ('sq_ft', 'sq_m', 'katha', 'shotok', 'bigha')
    ),
  add constraint property_area_pair
    check (
      (area_value is null and area_unit is null)
      or (area_value is not null and area_unit is not null)
    ),
  add constraint property_building_id_length
    check (building_id is null or char_length(building_id) <= 160),
  add constraint property_building_name_length
    check (building_name is null or char_length(building_name) <= 180),
  add constraint property_unit_number_length
    check (unit_number is null or char_length(unit_number) <= 80),
  add constraint property_floor_number_length
    check (floor_number is null or char_length(floor_number) <= 80),
  add constraint property_firebase_owner_uid_length
    check (firebase_owner_uid is null or char_length(firebase_owner_uid) between 1 and 128),
  add constraint property_relisted_from_not_self
    check (relisted_from is null or relisted_from <> id);

create index if not exists property_listings_firebase_document_idx
  on public.property_listings(firebase_document_id)
  where firebase_document_id is not null;

create index if not exists property_listings_firebase_owner_idx
  on public.property_listings(firebase_owner_uid, created_at desc)
  where firebase_owner_uid is not null;

create index if not exists property_listings_relisted_from_idx
  on public.property_listings(relisted_from)
  where relisted_from is not null;

-- ---------------------------------------------------------------------------
-- Server-derived Firebase owner compatibility ID
-- ---------------------------------------------------------------------------

create or replace function private.sync_property_owner_compat()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  select i.firebase_uid
    into new.firebase_owner_uid
  from private.profile_identities as i
  where i.profile_id = new.owner_profile_id
  limit 1;

  return new;
end;
$$;

revoke all on function private.sync_property_owner_compat() from public;
revoke all on function private.sync_property_owner_compat() from anon, authenticated;

drop trigger if exists property_listings_sync_owner_compat
  on public.property_listings;
create trigger property_listings_sync_owner_compat
before insert or update of owner_profile_id
on public.property_listings
for each row execute function private.sync_property_owner_compat();

-- Backfill compatibility owner UIDs without exposing private.profile_identities
-- to clients.
update public.property_listings as p
set firebase_owner_uid = i.firebase_uid
from private.profile_identities as i
where i.profile_id = p.owner_profile_id
  and i.firebase_uid is not null
  and p.firebase_owner_uid is distinct from i.firebase_uid;

-- ---------------------------------------------------------------------------
-- Property lifecycle guard
-- ---------------------------------------------------------------------------

create or replace function private.guard_property_lifecycle()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Migration/service roles retain an emergency repair path. Normal app users
  -- must relist terminal listings as new rows instead of resurrecting them.
  if current_user not in ('postgres', 'service_role')
     and old.status in ('rented', 'archived')
     and new.status <> old.status then
    raise exception 'Terminal property status cannot be changed; relist as a new property.';
  end if;

  return new;
end;
$$;

revoke all on function private.guard_property_lifecycle() from public;
revoke all on function private.guard_property_lifecycle() from anon, authenticated;

drop trigger if exists property_listings_guard_lifecycle
  on public.property_listings;
create trigger property_listings_guard_lifecycle
before update of status
on public.property_listings
for each row execute function private.guard_property_lifecycle();

-- ---------------------------------------------------------------------------
-- updated_at should represent listing-content changes, not counter activity
-- ---------------------------------------------------------------------------

drop trigger if exists property_listings_set_updated_at
  on public.property_listings;
create trigger property_listings_set_updated_at
before update of
  title,
  description,
  status,
  property_type,
  rent_amount,
  rent_period,
  advance_amount,
  service_charge,
  negotiation_mode,
  available_now,
  available_from,
  bedrooms,
  bathrooms,
  balconies,
  parking_spaces,
  area_value,
  area_unit,
  furnishing,
  preferred_tenant,
  amenities,
  features,
  house_rules,
  building_id,
  building_name,
  unit_number,
  floor_number,
  display_address,
  road,
  road_width,
  house,
  latitude,
  longitude,
  media,
  contact
on public.property_listings
for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------
-- Saved-property counter: relationship is source of truth
-- ---------------------------------------------------------------------------

create or replace function private.refresh_property_save_count()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_property_id uuid;
begin
  if tg_op = 'DELETE' then
    target_property_id := old.property_id;
  else
    target_property_id := new.property_id;
  end if;

  update public.property_listings as p
  set save_count = (
    select count(*)::integer
    from public.saved_properties as s
    where s.property_id = target_property_id
  )
  where p.id = target_property_id;

  if tg_op = 'DELETE' then
    return old;
  end if;

  return new;
end;
$$;

revoke all on function private.refresh_property_save_count() from public;
revoke all on function private.refresh_property_save_count() from anon, authenticated;

drop trigger if exists property_save_count_after_insert
  on public.saved_properties;
create trigger property_save_count_after_insert
after insert on public.saved_properties
for each row execute function private.refresh_property_save_count();

drop trigger if exists property_save_count_after_delete
  on public.saved_properties;
create trigger property_save_count_after_delete
after delete on public.saved_properties
for each row execute function private.refresh_property_save_count();

-- Repair any existing counter drift before client cutover.
update public.property_listings as p
set save_count = (
  select count(*)::integer
  from public.saved_properties as s
  where s.property_id = p.id
);

-- ---------------------------------------------------------------------------
-- View counter RPC: authenticated/trusted users only; owners do not self-count
-- ---------------------------------------------------------------------------

create or replace function public.record_property_view(target_property_id uuid)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  viewer_profile_id uuid;
  resulting_count bigint;
begin
  if not private.is_trusted_griyo_jwt() then
    raise exception 'Untrusted authentication context.';
  end if;

  viewer_profile_id := private.current_profile_id();
  if viewer_profile_id is null then
    raise exception 'Griyo profile is not bootstrapped.';
  end if;

  update public.property_listings as p
  set view_count = p.view_count + 1
  where p.id = target_property_id
    and p.status = 'active'
    and p.owner_profile_id <> viewer_profile_id
  returning p.view_count into resulting_count;

  if resulting_count is not null then
    return resulting_count;
  end if;

  -- Owners may open their own listing without inflating the counter. Returning
  -- the existing count also makes the RPC idempotent from the caller's view.
  select p.view_count
    into resulting_count
  from public.property_listings as p
  where p.id = target_property_id
    and p.owner_profile_id = viewer_profile_id;

  return resulting_count;
end;
$$;

revoke all on function public.record_property_view(uuid) from public;
revoke all on function public.record_property_view(uuid) from anon;
grant execute on function public.record_property_view(uuid)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Authenticated property column grants
-- ---------------------------------------------------------------------------

-- Preserve least privilege: compatibility IDs, migration IDs, verification,
-- monetization flags and counters remain server-owned.
revoke select on table public.property_listings from anon;
revoke delete on table public.property_listings from authenticated;

grant select on table public.property_listings to authenticated;

grant insert (
  owner_profile_id,
  title,
  description,
  status,
  property_type,
  rent_amount,
  rent_period,
  advance_amount,
  service_charge,
  negotiation_mode,
  available_now,
  available_from,
  bedrooms,
  bathrooms,
  balconies,
  parking_spaces,
  area_value,
  area_unit,
  furnishing,
  preferred_tenant,
  amenities,
  features,
  house_rules,
  building_id,
  building_name,
  unit_number,
  floor_number,
  display_address,
  road,
  road_width,
  house,
  latitude,
  longitude,
  media,
  contact
) on table public.property_listings to authenticated;

grant update (
  title,
  description,
  status,
  property_type,
  rent_amount,
  rent_period,
  advance_amount,
  service_charge,
  negotiation_mode,
  available_now,
  available_from,
  bedrooms,
  bathrooms,
  balconies,
  parking_spaces,
  area_value,
  area_unit,
  furnishing,
  preferred_tenant,
  amenities,
  features,
  house_rules,
  building_id,
  building_name,
  unit_number,
  floor_number,
  display_address,
  road,
  road_width,
  house,
  latitude,
  longitude,
  media,
  contact
) on table public.property_listings to authenticated;

-- ---------------------------------------------------------------------------
-- Row-level security
-- ---------------------------------------------------------------------------

drop policy if exists property_public_read_active
  on public.property_listings;

drop policy if exists property_authenticated_read_active
  on public.property_listings;
create policy property_authenticated_read_active
on public.property_listings
for select
to authenticated
using (status = 'active');

-- Owners keep read access to all lifecycle states.
drop policy if exists property_owner_read_all
  on public.property_listings;
create policy property_owner_read_all
on public.property_listings
for select
to authenticated
using (owner_profile_id = (select private.current_profile_id()));

-- New client-created listings always start clean and active. Relisting is a
-- later server-owned operation that creates a new row with relisted_from.
drop policy if exists property_owner_insert
  on public.property_listings;
create policy property_owner_insert
on public.property_listings
for insert
to authenticated
with check (
  owner_profile_id = (select private.current_profile_id())
  and status = 'active'
  and is_featured = false
  and is_verified = false
  and save_count = 0
  and view_count = 0
  and firebase_document_id is null
  and relisted_from is null
);

drop policy if exists property_owner_update
  on public.property_listings;
create policy property_owner_update
on public.property_listings
for update
to authenticated
using (owner_profile_id = (select private.current_profile_id()))
with check (owner_profile_id = (select private.current_profile_id()));

-- Hard-delete is intentionally unavailable to app clients. Listing lifecycle
-- is active -> paused/rented/archived, with relist represented by a new row.
drop policy if exists property_owner_delete
  on public.property_listings;

-- Saved listings are private and may only target a currently active listing.
drop policy if exists saved_properties_self_insert
  on public.saved_properties;
create policy saved_properties_self_insert
on public.saved_properties
for insert
to authenticated
with check (
  profile_id = (select private.current_profile_id())
  and exists (
    select 1
    from public.property_listings as p
    where p.id = property_id
      and p.status = 'active'
  )
);

-- ---------------------------------------------------------------------------
-- Nearby RPC remains SECURITY INVOKER, becomes authenticated-only, and returns
-- only active listings even for owners who can otherwise read inactive rows.
-- ---------------------------------------------------------------------------

create or replace function public.nearby_property_listings(
  lat double precision,
  lng double precision,
  radius_m integer default 5000,
  result_limit integer default 50
)
returns table (
  id uuid,
  title text,
  property_type text,
  rent_amount numeric,
  display_address text,
  latitude double precision,
  longitude double precision,
  distance_m double precision,
  media jsonb,
  is_featured boolean,
  is_verified boolean
)
language sql
stable
security invoker
set search_path = ''
as $$
  select
    p.id,
    p.title,
    p.property_type,
    p.rent_amount,
    p.display_address,
    p.latitude,
    p.longitude,
    extensions.st_distance(
      p.location,
      extensions.st_setsrid(
        extensions.st_makepoint(lng, lat),
        4326
      )::extensions.geography
    ) as distance_m,
    p.media,
    p.is_featured,
    p.is_verified
  from public.property_listings as p
  where
    lat between -90 and 90
    and lng between -180 and 180
    and radius_m between 1 and 100000
    and result_limit between 1 and 100
    and p.status = 'active'
    and p.location is not null
    and extensions.st_dwithin(
      p.location,
      extensions.st_setsrid(
        extensions.st_makepoint(lng, lat),
        4326
      )::extensions.geography,
      radius_m
    )
  order by p.location operator(extensions.<->)
    extensions.st_setsrid(
      extensions.st_makepoint(lng, lat),
      4326
    )::extensions.geography
  limit result_limit;
$$;

revoke execute on function public.nearby_property_listings(
  double precision,
  double precision,
  integer,
  integer
) from anon;

grant execute on function public.nearby_property_listings(
  double precision,
  double precision,
  integer,
  integer
) to authenticated, service_role;

commit;
