begin;

create function private.rental_match_text(value text)
returns text language sql immutable set search_path = ''
as $$
  select btrim(regexp_replace(
    translate(lower(normalize(coalesce(value, ''), NFC)), '০১২৩৪৫৬৭৮৯‌‍', '0123456789'),
    '[[:space:]/_,.،;():–—-]+', ' ', 'g'
  ));
$$;

create function private.rental_match_type(value text)
returns text language sql immutable set search_path = ''
as $$
  select case
    when name ~ '(^| )(room|roommate|sublet|hostel|mess|paying guest|রুম|সাবলেট|হোস্টেল|মেস)( |$)' then 'room'
    when name ~ '(^| )(flat|apartment|ফ্ল্যাট|অ্যাপার্টমেন্ট)( |$)' then 'flat'
    when name ~ '(^| )(house|villa|duplex|বাড়ি|বাড়ি|ভিলা|ডুপ্লেক্স)( |$)' then 'house'
    else name end
  from (select private.rental_match_text(value) as name) normalized;
$$;

create function private.rental_match_tenant(value text)
returns text language sql immutable set search_path = ''
as $$
  select case
    when name in ('any', 'anyone', 'যে কেউ', 'সবার জন্য') then ''
    when name ~ '(^| )(family|ফ্যামিলি|পরিবার)( |$)' then 'family'
    when name ~ '(^| )(bachelor|student|students|ব্যাচেলর|শিক্ষার্থী)( |$)' then 'bachelor'
    when name ~ '(^| )(couple|দম্পতি)( |$)' then 'couple'
    else name end
  from (select private.rental_match_text(value) as name) normalized;
$$;

create function private.rental_match_areas(value text)
returns text[] language sql immutable set search_path = ''
as $$
  select array(
    select canonical from (values
      ('mirpur', 'mirpur|mir pur|মিরপুর|মীরপুর'),
      ('dhanmondi', 'dhanmondi|dhanmandi|ধানমন্ডি|ধানমণ্ডি'),
      ('uttara', 'uttara|uttra|উত্তরা'), ('gulshan', 'gulshan|গুলশান'),
      ('banani', 'banani|বনানী|বনানি'), ('baridhara', 'baridhara|বারিধারা'),
      ('badda', 'badda|বাড্ডা'), ('bashundhara', 'bashundhara|basundhara|bashundora|বসুন্ধরা'),
      ('banasree', 'banasree|banasri|বনশ্রী'), ('rampura', 'rampura|রামপুরা'),
      ('mohammadpur', 'mohammadpur|mohammedpur|মোহাম্মদপুর|মুহাম্মদপুর'),
      ('lalmatia', 'lalmatia|লালমাটিয়া|লালমাটিয়া'), ('shyamoli', 'shyamoli|shamoli|শ্যামলী'),
      ('agargaon', 'agargaon|আগারগাঁও'), ('tejgaon', 'tejgaon|তেজগাঁও'),
      ('pallabi', 'pallabi|পল্লবী'), ('kalshi', 'kalshi|কালশী|কালশি'),
      ('shewrapara', 'shewrapara|শেওড়াপাড়া|শেওড়াপাড়া|sheorapara'), ('mohakhali', 'mohakhali|মহাখালী'),
      ('khilkhet', 'khilkhet|খিলক্ষেত'), ('malibagh', 'malibagh|malibag|মালিবাগ'),
      ('moghbazar', 'moghbazar|mogbazar|মগবাজার'), ('jatrabari', 'jatrabari|যাত্রাবাড়ী|যাত্রাবাড়ী'),
      ('savar', 'savar|সাভার'), ('agrabad', 'agrabad|আগ্রাবাদ'),
      ('panchlaish', 'panchlaish|পাঁচলাইশ|পাঁচলাইস'),
      ('halishahar', 'halishahar|হালিশহর'), ('kotwali', 'kotwali|কোতোয়ালি|কোতোয়ালি')
    ) aliases(canonical, pattern)
    where private.rental_match_text(value) ~ ('(^| )(' || pattern || ')( |$)')
    union
    select private.rental_match_text(part)
    from regexp_split_to_table(coalesce(value, ''), '[,،;\n]') as part
    where char_length(private.rental_match_text(part)) >= 3
      and private.rental_match_text(part) !~ '^[0-9 ]+$'
      and private.rental_match_text(part) !~ '(^| )(road|street|house|building|রোড|বাসা|বাড়ি|বাড়ি|সড়ক|গ্রাম)( |$)'
      and private.rental_match_text(part) not in (
        'dhaka', 'ঢাকা', 'bangladesh', 'বাংলাদেশ', 'chattogram', 'chittagong',
        'চট্টগ্রাম', 'sylhet', 'সিলেট', 'rajshahi', 'রাজশাহী', 'khulna', 'খুলনা',
        'barishal', 'বরিশাল', 'rangpur', 'রংপুর', 'mymensingh', 'ময়মনসিংহ',
        'gazipur', 'গাজীপুর', 'narayanganj', 'নারায়ণগঞ্জ', 'cumilla', 'কুমিল্লা'
      )
  );
$$;

create table public.looking_for_requests (
  id uuid primary key default gen_random_uuid(),
  owner_profile_id uuid not null references public.profiles(id) on delete restrict,
  title text not null check (char_length(btrim(title)) between 3 and 180),
  description text check (char_length(description) <= 1000),
  property_type text not null check (char_length(btrim(property_type)) between 1 and 80),
  preferred_area text not null check (char_length(btrim(preferred_area)) between 2 and 200),
  match_lat_e2 integer check (match_lat_e2 between -9000 and 9000),
  match_lng_e2 integer check (match_lng_e2 between -18000 and 18000),
  check ((match_lat_e2 is null) = (match_lng_e2 is null)),
  match_point extensions.geography(point, 4326) generated always as (
    extensions.st_setsrid(extensions.st_makepoint(match_lng_e2 / 100.0, match_lat_e2 / 100.0), 4326)::extensions.geography
  ) stored,
  min_budget numeric(12,2) check (min_budget >= 0 and min_budget < 1000000000),
  max_budget numeric(12,2) check (max_budget >= 0 and max_budget < 1000000000),
  check (min_budget <= max_budget),
  bedrooms integer check (bedrooms between 0 and 100),
  furnishing text check (char_length(furnishing) <= 80),
  preferred_tenant text check (char_length(preferred_tenant) <= 80),
  move_in text check (char_length(move_in) <= 80),
  features text[] not null default '{}' check (cardinality(features) <= 24),
  contact_phone text not null check (contact_phone ~ '^\+8801[3-9][0-9]{8}$'),
  status text not null default 'active' check (status in ('active', 'closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index looking_for_owner_idx on public.looking_for_requests (owner_profile_id, created_at desc);
create index looking_for_active_recent_idx on public.looking_for_requests (created_at desc, id) where status = 'active';
create index looking_for_match_type_idx on public.looking_for_requests (private.rental_match_type(property_type)) where status = 'active';
create index looking_for_match_point_idx on public.looking_for_requests using gist (match_point) where status = 'active';
create index property_listings_match_type_idx on public.property_listings (private.rental_match_type(property_type)) where status = 'active' and rent_period = 'monthly';

create trigger looking_for_updated_at before update on public.looking_for_requests
for each row execute function private.set_updated_at();

create table public.rental_match_alerts (
  id uuid primary key default gen_random_uuid(),
  recipient_profile_id uuid not null references public.profiles(id) on delete cascade,
  listing_id uuid not null references public.property_listings(id) on delete cascade,
  request_id uuid not null references public.looking_for_requests(id) on delete cascade,
  kind text not null check (kind in ('matching_home_request', 'matching_rental')),
  created_at timestamptz not null default now(),
  read_at timestamptz,
  retired_at timestamptz,
  unique (recipient_profile_id, listing_id, request_id)
);

create index rental_alerts_recipient_idx on public.rental_match_alerts (recipient_profile_id, created_at desc, id);
create index rental_alerts_listing_idx on public.rental_match_alerts (listing_id);
create index rental_alerts_request_idx on public.rental_match_alerts (request_id);

alter table public.looking_for_requests enable row level security;
alter table public.rental_match_alerts enable row level security;

revoke all on public.looking_for_requests, public.rental_match_alerts from public, anon, authenticated;
grant select on public.looking_for_requests, public.rental_match_alerts to authenticated;
grant insert (
  id, owner_profile_id, title, description, property_type, preferred_area, match_lat_e2,
  match_lng_e2, min_budget, max_budget, bedrooms, furnishing, preferred_tenant,
  move_in, features, contact_phone
) on public.looking_for_requests to authenticated;
grant update (status) on public.looking_for_requests to authenticated;
grant update (read_at) on public.rental_match_alerts to authenticated;

create policy looking_for_read on public.looking_for_requests
for select to authenticated using (
  (select private.is_trusted_griyo_jwt())
  and (status = 'active' or owner_profile_id = (select private.current_profile_id()))
);
create policy looking_for_insert on public.looking_for_requests
for insert to authenticated with check (
  (select private.is_trusted_griyo_jwt())
  and status = 'active' and owner_profile_id = (select private.current_profile_id())
);
create policy looking_for_manage on public.looking_for_requests
for update to authenticated using (
  (select private.is_trusted_griyo_jwt()) and owner_profile_id = (select private.current_profile_id())
) with check (
  (select private.is_trusted_griyo_jwt()) and owner_profile_id = (select private.current_profile_id())
);
create policy rental_alert_recipient_read on public.rental_match_alerts
for select to authenticated using (
  (select private.is_trusted_griyo_jwt()) and recipient_profile_id = (select private.current_profile_id())
);
create policy rental_alert_recipient_mark on public.rental_match_alerts
for update to authenticated using (
  (select private.is_trusted_griyo_jwt()) and recipient_profile_id = (select private.current_profile_id())
) with check (
  (select private.is_trusted_griyo_jwt()) and recipient_profile_id = (select private.current_profile_id())
);

-- The sender cannot choose who gets a match. Only triggers can change the alert pairs.
create function private.refresh_rental_matches(listing uuid, request uuid)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  -- Serialize publications so two matching posts published concurrently still
  -- see each other. This lock is shared only by these infrequent writes.
  perform pg_advisory_xact_lock(810734, 1);
  with desired as materialized (
    select p.id as listing_id, r.id as request_id, recipient.profile_id, recipient.kind
    from public.property_listings p
    join public.looking_for_requests r
      on private.rental_match_type(p.property_type) = private.rental_match_type(r.property_type)
    cross join lateral (values
      (p.owner_profile_id, 'matching_home_request'),
      (r.owner_profile_id, 'matching_rental')
    ) as recipient(profile_id, kind)
    where (listing is null or p.id = listing)
      and (request is null or r.id = request)
      and p.status = 'active' and r.status = 'active'
      and p.rent_period = 'monthly'
      and p.owner_profile_id <> r.owner_profile_id
      and (r.min_budget is null or p.rent_amount >= r.min_budget)
      and (r.max_budget is null or p.rent_amount <= r.max_budget)
      and coalesce(p.bedrooms, 0) >= coalesce(r.bedrooms, 0)
      and (
        private.rental_match_tenant(p.preferred_tenant) = ''
        or private.rental_match_tenant(r.preferred_tenant) = ''
        or private.rental_match_tenant(p.preferred_tenant) = private.rental_match_tenant(r.preferred_tenant)
      )
      and (
        (p.location is not null and r.match_point is not null
          and extensions.st_dwithin(p.location, r.match_point, 2000))
        or ((p.location is null or r.match_point is null)
          and private.rental_match_areas(p.display_address) && private.rental_match_areas(r.preferred_area))
      )
  ), stale as (
    update public.rental_match_alerts a
    set retired_at = statement_timestamp()
    where a.retired_at is null
      and (listing is null or a.listing_id = listing)
      and (request is null or a.request_id = request)
      and not exists (
        select 1 from desired d where d.listing_id = a.listing_id
          and d.request_id = a.request_id and d.profile_id = a.recipient_profile_id
      )
  )
  insert into public.rental_match_alerts (recipient_profile_id, listing_id, request_id, kind)
  select profile_id, listing_id, request_id, kind from desired
  on conflict (recipient_profile_id, listing_id, request_id)
  do update set retired_at = null, read_at = null, created_at = statement_timestamp()
  where public.rental_match_alerts.retired_at is not null;
end;
$$;

create function private.refresh_rental_listing_matches()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  perform private.refresh_rental_matches(new.id, null);
  return null;
end;
$$;

create function private.refresh_looking_for_matches()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  perform private.refresh_rental_matches(null, new.id);
  return null;
end;
$$;

revoke execute on function private.refresh_rental_matches(uuid, uuid),
  private.refresh_rental_listing_matches(), private.refresh_looking_for_matches()
  from public, anon, authenticated;
revoke execute on function private.rental_match_text(text), private.rental_match_type(text),
  private.rental_match_tenant(text), private.rental_match_areas(text) from public, anon;
grant execute on function private.rental_match_text(text), private.rental_match_type(text)
  to authenticated;

create trigger property_listing_matches
after insert or update of status, property_type, rent_amount, rent_period, preferred_tenant,
  bedrooms, latitude, longitude, display_address
on public.property_listings for each row execute function private.refresh_rental_listing_matches();
create trigger looking_for_request_matches
after insert or update of status on public.looking_for_requests
for each row execute function private.refresh_looking_for_matches();

alter publication supabase_realtime add table public.looking_for_requests, public.rental_match_alerts;

commit;
