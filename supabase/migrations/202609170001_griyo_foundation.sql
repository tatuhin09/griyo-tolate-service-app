-- Griyo Supabase foundation reconciled for Firebase Third-Party Auth.
-- Firebase remains the active authentication provider during migration.
-- This migration intentionally does NOT create Storage buckets yet.
--
-- Auth strategy:
--   * Firebase Auth JWTs are trusted through Supabase Third-Party Auth.
--   * Firebase UID stays text and is mapped to an internal profile UUID.
--   * Supabase Auth UUID linking remains supported for a later cutover.
--
-- Server-owned property fields:
--   firebase_document_id, is_featured, is_verified, save_count, view_count,
--   created_at and updated_at are not writable by authenticated clients.
--
-- Server-owned private-account fields:
--   phone_verified, created_at and updated_at are not writable by clients.

begin;

-- ---------------------------------------------------------------------------
-- Guard against an accidental deploy over a conflicting custom schema.
-- ---------------------------------------------------------------------------

do $$
declare
  postgis_schema text;
begin
  select n.nspname
    into postgis_schema
  from pg_extension e
  join pg_namespace n on n.oid = e.extnamespace
  where e.extname = 'postgis';

  if postgis_schema is not null and postgis_schema <> 'extensions' then
    raise exception
      'Griyo guard: PostGIS is installed in schema %, expected extensions',
      postgis_schema;
  end if;

  if to_regclass('public.profiles') is not null
     or to_regclass('public.property_listings') is not null
     or to_regclass('public.saved_properties') is not null
     or to_regclass('public.profile_follows') is not null
     or to_regclass('public.user_private') is not null
     or to_regclass('private.profile_identities') is not null then
    raise exception
      'Griyo guard: reserved Griyo relations already exist; inspect the target before applying';
  end if;
end $$;

create schema if not exists extensions;
create extension if not exists postgis with schema extensions;

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- JWT / identity helpers
-- ---------------------------------------------------------------------------

create or replace function private.jwt_subject()
returns text
language sql
stable
set search_path = ''
as $$
  select nullif((select auth.jwt()->>'sub'), '');
$$;

create or replace function private.is_griyo_firebase_jwt()
returns boolean
language sql
stable
set search_path = ''
as $$
  select
    (select auth.jwt()->>'iss') = 'https://securetoken.google.com/tolet-app-724a3'
    and (select auth.jwt()->>'aud') = 'tolet-app-724a3';
$$;

create or replace function private.is_griyo_supabase_jwt()
returns boolean
language sql
stable
set search_path = ''
as $$
  select
    (select auth.jwt()->>'iss')
      = 'https://dxlwqqccspyhjvkjsazw.supabase.co/auth/v1';
$$;

create or replace function private.is_trusted_griyo_jwt()
returns boolean
language sql
stable
set search_path = ''
as $$
  select
    coalesce((select private.is_griyo_firebase_jwt()), false)
    or coalesce((select private.is_griyo_supabase_jwt()), false);
$$;

revoke all on function private.jwt_subject() from public;
revoke all on function private.is_griyo_firebase_jwt() from public;
revoke all on function private.is_griyo_supabase_jwt() from public;
revoke all on function private.is_trusted_griyo_jwt() from public;

grant execute on function private.jwt_subject()
  to authenticated, service_role;
grant execute on function private.is_griyo_firebase_jwt()
  to authenticated, service_role;
grant execute on function private.is_griyo_supabase_jwt()
  to authenticated, service_role;
grant execute on function private.is_trusted_griyo_jwt()
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Public profile + private identity mapping
-- ---------------------------------------------------------------------------

create table public.profiles (
  id uuid primary key default gen_random_uuid(),
  display_name text not null default 'Griyo User',
  photo_url text,
  bio text not null default '',
  city text,
  provider_mode_enabled boolean not null default false,
  active_mode text not null default 'customer'
    check (active_mode in ('customer', 'service_provider')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint profiles_display_name_length
    check (char_length(display_name) between 1 and 120),
  constraint profiles_bio_length
    check (char_length(bio) <= 1000),
  constraint profiles_provider_mode_consistency
    check (active_mode = 'customer' or provider_mode_enabled)
);

create table private.profile_identities (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  firebase_uid text unique,
  supabase_user_id uuid unique references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint profile_identities_firebase_uid_length check (
    firebase_uid is null or char_length(firebase_uid) between 1 and 128
  ),
  constraint profile_identities_has_identity check (
    firebase_uid is not null or supabase_user_id is not null
  )
);

create index profile_identities_firebase_uid_idx
  on private.profile_identities(firebase_uid)
  where firebase_uid is not null;

create index profile_identities_supabase_user_id_idx
  on private.profile_identities(supabase_user_id)
  where supabase_user_id is not null;

create table public.user_private (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  email text,
  phone text,
  phone_verified boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint user_private_email_length check (
    email is null or char_length(email) <= 320
  ),
  constraint user_private_phone_length check (
    phone is null or char_length(phone) <= 32
  )
);

alter table private.profile_identities enable row level security;
revoke all on table private.profile_identities from public, anon, authenticated;
grant all on table private.profile_identities to service_role;

create or replace function private.current_profile_id()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  subject text := private.jwt_subject();
  resolved_profile_id uuid;
begin
  if subject is null then
    return null;
  end if;

  if private.is_griyo_firebase_jwt() then
    select i.profile_id
      into resolved_profile_id
    from private.profile_identities i
    where i.firebase_uid = subject
    limit 1;

    return resolved_profile_id;
  end if;

  if private.is_griyo_supabase_jwt() then
    begin
      select i.profile_id
        into resolved_profile_id
      from private.profile_identities i
      where i.supabase_user_id = subject::uuid
      limit 1;
    exception when invalid_text_representation then
      return null;
    end;

    return resolved_profile_id;
  end if;

  return null;
end;
$$;

create or replace function private.owns_profile(target_profile_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    target_profile_id is not null
    and target_profile_id = (select private.current_profile_id());
$$;

revoke all on function private.current_profile_id() from public;
revoke all on function private.owns_profile(uuid) from public;
grant execute on function private.current_profile_id()
  to authenticated, service_role;
grant execute on function private.owns_profile(uuid)
  to authenticated, service_role;

-- Creates the domain profile for the current authenticated identity.
-- Firebase users are keyed by Firebase UID text.
-- Future Supabase Auth users are keyed by auth.users UUID.
create or replace function public.bootstrap_my_profile(
  requested_display_name text default 'Griyo User',
  requested_photo_url text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  subject text := private.jwt_subject();
  existing_profile_id uuid;
  created_profile_id uuid;
  clean_name text;
  firebase_identity boolean := private.is_griyo_firebase_jwt();
  supabase_identity boolean := private.is_griyo_supabase_jwt();
begin
  if subject is null or not (firebase_identity or supabase_identity) then
    raise exception 'A trusted Griyo identity is required.';
  end if;

  if firebase_identity then
    select i.profile_id
      into existing_profile_id
    from private.profile_identities i
    where i.firebase_uid = subject
    limit 1;
  else
    begin
      select i.profile_id
        into existing_profile_id
      from private.profile_identities i
      where i.supabase_user_id = subject::uuid
      limit 1;
    exception when invalid_text_representation then
      raise exception 'Invalid Supabase user subject.';
    end;
  end if;

  if existing_profile_id is not null then
    return existing_profile_id;
  end if;

  clean_name := nullif(btrim(coalesce(requested_display_name, '')), '');
  if clean_name is null then
    clean_name := 'Griyo User';
  end if;

  if char_length(clean_name) > 120 then
    raise exception 'Display name is too long.';
  end if;

  insert into public.profiles(display_name, photo_url)
  values (
    clean_name,
    nullif(btrim(coalesce(requested_photo_url, '')), '')
  )
  returning id into created_profile_id;

  begin
    if firebase_identity then
      insert into private.profile_identities(profile_id, firebase_uid)
      values (created_profile_id, subject);
    else
      insert into private.profile_identities(profile_id, supabase_user_id)
      values (created_profile_id, subject::uuid);
    end if;
  exception when unique_violation then
    delete from public.profiles where id = created_profile_id;

    if firebase_identity then
      select i.profile_id
        into existing_profile_id
      from private.profile_identities i
      where i.firebase_uid = subject
      limit 1;
    else
      select i.profile_id
        into existing_profile_id
      from private.profile_identities i
      where i.supabase_user_id = subject::uuid
      limit 1;
    end if;

    if existing_profile_id is null then
      raise;
    end if;

    return existing_profile_id;
  end;

  return created_profile_id;
end;
$$;

revoke all on function public.bootstrap_my_profile(text, text) from public;
grant execute on function public.bootstrap_my_profile(text, text)
  to authenticated;

-- ---------------------------------------------------------------------------
-- Property listings
-- ---------------------------------------------------------------------------

create table public.property_listings (
  id uuid primary key default gen_random_uuid(),
  firebase_document_id text unique,
  owner_profile_id uuid not null
    references public.profiles(id) on delete restrict,

  title text not null,
  description text,
  status text not null default 'active'
    check (status in ('active', 'paused', 'rented', 'archived')),
  property_type text not null,

  rent_amount numeric(14,2) not null,
  rent_period text not null default 'month',
  advance_amount numeric(14,2),
  service_charge numeric(14,2),
  negotiable boolean not null default false,

  available_now boolean not null default true,
  available_from date,

  bedrooms integer,
  bathrooms integer,
  balconies integer,
  parking_spaces integer,
  area_sqft numeric(12,2),
  furnishing text,
  preferred_tenant text,
  amenities text[] not null default '{}',
  features text[] not null default '{}',
  house_rules text[] not null default '{}',

  display_address text not null,
  road text,
  road_width text,
  house text,
  latitude double precision,
  longitude double precision,
  location extensions.geography(point, 4326),

  media jsonb not null default '{}'::jsonb,
  contact jsonb not null default '{}'::jsonb,

  is_featured boolean not null default false,
  is_verified boolean not null default false,
  save_count integer not null default 0,
  view_count bigint not null default 0,

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint property_title_length
    check (char_length(title) between 3 and 180),
  constraint property_description_length check (
    description is null or char_length(description) <= 5000
  ),
  constraint property_rent_range check (
    rent_amount <> 'NaN'::numeric
    and rent_amount >= 0
    and rent_amount < 1000000000
  ),
  constraint property_advance_range check (
    advance_amount is null
    or (
      advance_amount <> 'NaN'::numeric
      and advance_amount >= 0
      and advance_amount < 1000000000
    )
  ),
  constraint property_service_charge_range check (
    service_charge is null
    or (
      service_charge <> 'NaN'::numeric
      and service_charge >= 0
      and service_charge < 1000000000
    )
  ),
  constraint property_bedrooms_range
    check (bedrooms is null or bedrooms between 0 and 100),
  constraint property_bathrooms_range
    check (bathrooms is null or bathrooms between 0 and 100),
  constraint property_balconies_range
    check (balconies is null or balconies between 0 and 100),
  constraint property_parking_range
    check (parking_spaces is null or parking_spaces between 0 and 1000),
  constraint property_area_range check (
    area_sqft is null
    or (
      area_sqft <> 'NaN'::numeric
      and area_sqft > 0
      and area_sqft < 100000000
    )
  ),
  constraint property_latitude_range
    check (latitude is null or latitude between -90 and 90),
  constraint property_longitude_range
    check (longitude is null or longitude between -180 and 180),
  constraint property_coordinate_pair check (
    (latitude is null and longitude is null)
    or (latitude is not null and longitude is not null)
  ),
  constraint property_save_count_nonnegative check (save_count >= 0),
  constraint property_view_count_nonnegative check (view_count >= 0),
  constraint property_media_object check (jsonb_typeof(media) = 'object'),
  constraint property_contact_object check (jsonb_typeof(contact) = 'object')
);

create index property_listings_owner_idx
  on public.property_listings(owner_profile_id, updated_at desc);
create index property_listings_status_idx
  on public.property_listings(status, created_at desc);
create index property_listings_type_idx
  on public.property_listings(property_type, created_at desc);
create index property_listings_location_gist_idx
  on public.property_listings using gist(location);

create table public.saved_properties (
  profile_id uuid not null references public.profiles(id) on delete cascade,
  property_id uuid not null references public.property_listings(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (profile_id, property_id)
);

create index saved_properties_property_idx
  on public.saved_properties(property_id);

create table public.profile_follows (
  follower_profile_id uuid not null references public.profiles(id) on delete cascade,
  following_profile_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_profile_id, following_profile_id),

  constraint profile_follow_not_self
    check (follower_profile_id <> following_profile_id)
);

create index profile_follows_following_idx
  on public.profile_follows(following_profile_id, created_at desc);

-- ---------------------------------------------------------------------------
-- Server-owned timestamps and spatial synchronization
-- ---------------------------------------------------------------------------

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

create or replace function private.sync_property_location()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.latitude is null or new.longitude is null then
    new.location = null;
  else
    new.location = extensions.st_setsrid(
      extensions.st_makepoint(new.longitude, new.latitude),
      4326
    )::extensions.geography;
  end if;

  return new;
end;
$$;

revoke all on function private.set_updated_at() from public;
revoke all on function private.sync_property_location() from public;

create trigger profiles_set_updated_at
before update on public.profiles
for each row execute function private.set_updated_at();

create trigger profile_identities_set_updated_at
before update on private.profile_identities
for each row execute function private.set_updated_at();

create trigger user_private_set_updated_at
before update on public.user_private
for each row execute function private.set_updated_at();

create trigger property_listings_set_updated_at
before update on public.property_listings
for each row execute function private.set_updated_at();

create trigger property_listings_sync_location
before insert or update of latitude, longitude on public.property_listings
for each row execute function private.sync_property_location();

-- ---------------------------------------------------------------------------
-- RLS and least-privilege grants
-- ---------------------------------------------------------------------------

alter table public.profiles enable row level security;
alter table public.user_private enable row level security;
alter table public.property_listings enable row level security;
alter table public.saved_properties enable row level security;
alter table public.profile_follows enable row level security;

revoke all on table public.profiles from anon, authenticated;
revoke all on table public.user_private from anon, authenticated;
revoke all on table public.property_listings from anon, authenticated;
revoke all on table public.saved_properties from anon, authenticated;
revoke all on table public.profile_follows from anon, authenticated;

-- Profiles: publicly readable; owner can change only presentation/mode fields.
grant select on table public.profiles to anon, authenticated;
grant update (
  display_name,
  photo_url,
  bio,
  city,
  provider_mode_enabled,
  active_mode
) on table public.profiles to authenticated;

-- Private account data: owner may edit contact values, never verification state.
grant select on table public.user_private to authenticated;
grant insert (
  profile_id,
  email,
  phone
) on table public.user_private to authenticated;
grant update (
  email,
  phone
) on table public.user_private to authenticated;

-- Property fields writable by owners. Server/migration-only fields are omitted.
grant select on table public.property_listings to anon, authenticated;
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
  negotiable,
  available_now,
  available_from,
  bedrooms,
  bathrooms,
  balconies,
  parking_spaces,
  area_sqft,
  furnishing,
  preferred_tenant,
  amenities,
  features,
  house_rules,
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
  negotiable,
  available_now,
  available_from,
  bedrooms,
  bathrooms,
  balconies,
  parking_spaces,
  area_sqft,
  furnishing,
  preferred_tenant,
  amenities,
  features,
  house_rules,
  display_address,
  road,
  road_width,
  house,
  latitude,
  longitude,
  media,
  contact
) on table public.property_listings to authenticated;

grant delete on table public.property_listings to authenticated;

grant select, insert, delete
  on table public.saved_properties to authenticated;
grant select, insert, delete
  on table public.profile_follows to authenticated;

grant all on table public.profiles to service_role;
grant all on table private.profile_identities to service_role;
grant all on table public.user_private to service_role;
grant all on table public.property_listings to service_role;
grant all on table public.saved_properties to service_role;
grant all on table public.profile_follows to service_role;

-- Defense-in-depth for authenticated calls. Hosted Third-Party Auth already
-- validates the configured Firebase integration, but database policies also
-- require either this Griyo Firebase issuer or this Supabase project issuer.
create policy profiles_trusted_auth_restrict
on public.profiles
as restrictive
for all
to authenticated
using ((select private.is_trusted_griyo_jwt()))
with check ((select private.is_trusted_griyo_jwt()));

create policy user_private_trusted_auth_restrict
on public.user_private
as restrictive
for all
to authenticated
using ((select private.is_trusted_griyo_jwt()))
with check ((select private.is_trusted_griyo_jwt()));

create policy property_trusted_auth_restrict
on public.property_listings
as restrictive
for all
to authenticated
using ((select private.is_trusted_griyo_jwt()))
with check ((select private.is_trusted_griyo_jwt()));

create policy saved_properties_trusted_auth_restrict
on public.saved_properties
as restrictive
for all
to authenticated
using ((select private.is_trusted_griyo_jwt()))
with check ((select private.is_trusted_griyo_jwt()));

create policy profile_follows_trusted_auth_restrict
on public.profile_follows
as restrictive
for all
to authenticated
using ((select private.is_trusted_griyo_jwt()))
with check ((select private.is_trusted_griyo_jwt()));

create policy profiles_public_read
on public.profiles
for select
to anon, authenticated
using (true);

create policy profiles_self_update
on public.profiles
for update
to authenticated
using (id = (select private.current_profile_id()))
with check (id = (select private.current_profile_id()));

create policy user_private_self_read
on public.user_private
for select
to authenticated
using (profile_id = (select private.current_profile_id()));

create policy user_private_self_insert
on public.user_private
for insert
to authenticated
with check (profile_id = (select private.current_profile_id()));

create policy user_private_self_update
on public.user_private
for update
to authenticated
using (profile_id = (select private.current_profile_id()))
with check (profile_id = (select private.current_profile_id()));

create policy property_public_read_active
on public.property_listings
for select
to anon, authenticated
using (status = 'active');

create policy property_owner_read_all
on public.property_listings
for select
to authenticated
using (owner_profile_id = (select private.current_profile_id()));

create policy property_owner_insert
on public.property_listings
for insert
to authenticated
with check (owner_profile_id = (select private.current_profile_id()));

create policy property_owner_update
on public.property_listings
for update
to authenticated
using (owner_profile_id = (select private.current_profile_id()))
with check (owner_profile_id = (select private.current_profile_id()));

create policy property_owner_delete
on public.property_listings
for delete
to authenticated
using (owner_profile_id = (select private.current_profile_id()));

create policy saved_properties_self_read
on public.saved_properties
for select
to authenticated
using (profile_id = (select private.current_profile_id()));

create policy saved_properties_self_insert
on public.saved_properties
for insert
to authenticated
with check (profile_id = (select private.current_profile_id()));

create policy saved_properties_self_delete
on public.saved_properties
for delete
to authenticated
using (profile_id = (select private.current_profile_id()));

create policy profile_follows_authenticated_read
on public.profile_follows
for select
to authenticated
using (true);

create policy profile_follows_self_insert
on public.profile_follows
for insert
to authenticated
with check (follower_profile_id = (select private.current_profile_id()));

create policy profile_follows_self_delete
on public.profile_follows
for delete
to authenticated
using (follower_profile_id = (select private.current_profile_id()));

-- ---------------------------------------------------------------------------
-- Map query RPC. SECURITY INVOKER means property_listings RLS still applies.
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
  from public.property_listings p
  where
    lat between -90 and 90
    and lng between -180 and 180
    and radius_m between 1 and 100000
    and result_limit between 1 and 100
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

revoke all on function public.nearby_property_listings(
  double precision,
  double precision,
  integer,
  integer
) from public;

grant execute on function public.nearby_property_listings(
  double precision,
  double precision,
  integer,
  integer
) to anon, authenticated, service_role;

commit;
