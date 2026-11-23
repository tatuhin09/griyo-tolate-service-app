begin;

-- Client-generated keys let a timed-out publish be retried without duplicating
-- a listing. The existing INSERT policy still restricts ownership and status.
grant insert (id) on public.property_listings to authenticated;

create index if not exists property_listings_active_recent_idx
  on public.property_listings (created_at desc, id)
  where status = 'active';

create or replace function private.relist_property(source_property_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  viewer uuid := private.current_profile_id();
  source public.property_listings%rowtype;
  new_id uuid;
begin
  if viewer is null or not private.is_trusted_griyo_jwt() then
    raise exception 'A verified profile is required.' using errcode = '42501';
  end if;

  select * into source
  from public.property_listings
  where id = source_property_id and owner_profile_id = viewer
  for update;

  if not found then
    raise exception 'Listing unavailable.' using errcode = '42501';
  end if;
  if source.status not in ('rented', 'archived') then
    raise exception 'Only rented or archived listings can be relisted.' using errcode = '22023';
  end if;

  select id into new_id
  from public.property_listings
  where relisted_from = source.id and owner_profile_id = viewer and status = 'active'
  order by created_at desc, id
  limit 1;
  if new_id is not null then
    return new_id;
  end if;

  insert into public.property_listings (
    owner_profile_id, title, description, property_type, rent_amount,
    rent_period, advance_amount, service_charge, negotiation_mode,
    available_now, available_from, bedrooms, bathrooms, balconies,
    parking_spaces, area_value, area_unit, furnishing, preferred_tenant,
    amenities, features, house_rules, building_id, building_name,
    unit_number, floor_number, display_address, road, road_width, house,
    latitude, longitude, media, contact, relisted_from
  ) values (
    viewer, source.title, source.description, source.property_type,
    source.rent_amount, source.rent_period, source.advance_amount,
    source.service_charge, source.negotiation_mode, true, null,
    source.bedrooms, source.bathrooms, source.balconies, source.parking_spaces,
    source.area_value, source.area_unit, source.furnishing,
    source.preferred_tenant, source.amenities, source.features,
    source.house_rules, source.building_id, source.building_name, source.unit_number,
    source.floor_number, source.display_address, source.road, source.road_width,
    source.house, source.latitude, source.longitude, source.media, source.contact,
    source.id
  ) returning id into new_id;
  return new_id;
end;
$$;

revoke execute on function private.relist_property(uuid) from public, anon;
grant execute on function private.relist_property(uuid) to authenticated;

create or replace function public.relist_property(source_property_id uuid)
returns uuid
language sql
security invoker
set search_path = ''
as $$
  select private.relist_property(source_property_id);
$$;

revoke execute on function public.relist_property(uuid) from public, anon;
grant execute on function public.relist_property(uuid) to authenticated;

do $$
declare
  table_name text;
begin
  foreach table_name in array array['property_listings', 'saved_properties']
  loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public'
        and tablename = table_name
    ) then
      execute format('alter publication supabase_realtime add table public.%I', table_name);
    end if;
  end loop;
end;
$$;

commit;
