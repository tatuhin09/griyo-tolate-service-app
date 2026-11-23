begin;

create function private.service_city_key(value text)
returns text language sql immutable set search_path = '' as $$
  select case normalized
    when 'ঢাকা' then 'dhaka'
    when 'চট্টগ্রাম' then 'chattogram'
    when 'chittagong' then 'chattogram'
    when 'সিলেট' then 'sylhet'
    when 'খুলনা' then 'khulna'
    when 'রাজশাহী' then 'rajshahi'
    when 'বরিশাল' then 'barishal'
    when 'barisal' then 'barishal'
    when 'রংপুর' then 'rangpur'
    when 'ময়মনসিংহ' then 'mymensingh'
    when 'ময়মনসিংহ' then 'mymensingh'
    when 'গাজীপুর' then 'gazipur'
    when 'নারায়ণগঞ্জ' then 'narayanganj'
    when 'নারায়ণগঞ্জ' then 'narayanganj'
    when 'কুমিল্লা' then 'cumilla'
    when 'comilla' then 'cumilla'
    else normalized end
  from (select private.rental_match_text(value) as normalized) n;
$$;

create function private.service_area_key(value text)
returns text language sql immutable set search_path = '' as $$
  select coalesce((
    select a from unnest(private.rental_match_areas(value)) a
    where a in (
      'mirpur','dhanmondi','uttara','gulshan','banani','baridhara','badda','bashundhara',
      'banasree','rampura','mohammadpur','lalmatia','shyamoli','agargaon','tejgaon',
      'pallabi','kalshi','shewrapara','mohakhali','khilkhet','malibagh','moghbazar',
      'jatrabari','savar','agrabad','panchlaish','halishahar','kotwali'
    ) order by a limit 1
  ), private.rental_match_text(value));
$$;

revoke execute on function private.service_city_key(text), private.service_area_key(text)
  from public, anon;
grant execute on function private.service_city_key(text), private.service_area_key(text),
  private.rental_match_areas(text) to authenticated;

create table public.service_provider_profiles (
  id uuid primary key references public.profiles(id) on delete restrict,
  headline text not null check (char_length(btrim(headline)) between 3 and 100),
  bio text not null default '' check (char_length(bio) <= 800),
  service_area text not null check (char_length(btrim(service_area)) between 2 and 100),
  city text not null check (char_length(btrim(city)) between 2 and 100),
  country_code text not null default 'BD' check (country_code = 'BD'),
  city_key text generated always as (private.service_city_key(city)) stored,
  area_key text generated always as (private.service_area_key(service_area)) stored,
  lat_e2 integer check (lat_e2 between -9000 and 9000),
  lng_e2 integer check (lng_e2 between -18000 and 18000),
  check ((lat_e2 is null) = (lng_e2 is null)),
  point extensions.geography(point,4326) generated always as (
    extensions.st_setsrid(extensions.st_makepoint(lng_e2 / 100.0, lat_e2 / 100.0),4326)::extensions.geography
  ) stored,
  published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index service_provider_near_idx on public.service_provider_profiles using gist(point) where published;
create index service_provider_place_idx on public.service_provider_profiles(country_code, city_key, area_key) where published;
create trigger service_provider_update before update on public.service_provider_profiles
for each row execute function private.set_updated_at();

create table public.service_listings (
  id uuid primary key default gen_random_uuid(),
  provider_id uuid not null references public.service_provider_profiles(id) on delete restrict,
  title text not null check (char_length(btrim(title)) between 3 and 120),
  category text not null check (char_length(btrim(category)) between 2 and 80),
  description text not null check (char_length(btrim(description)) between 10 and 1500),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create index service_listings_provider_idx on public.service_listings(provider_id, active, created_at desc);
create index service_listings_category_idx on public.service_listings(category, provider_id) where active;

create table public.service_needs (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete restrict,
  title text not null check (char_length(btrim(title)) between 3 and 120),
  category text not null check (char_length(btrim(category)) between 2 and 80),
  area text not null check (char_length(btrim(area)) between 2 and 100),
  city text not null check (char_length(btrim(city)) between 2 and 100),
  description text not null check (char_length(btrim(description)) between 10 and 1500),
  status text not null default 'open' check (status in ('open','booked','closed')),
  created_at timestamptz not null default now()
);
create index service_needs_owner_idx on public.service_needs(customer_id, created_at desc);
create index service_needs_open_idx on public.service_needs(category, created_at desc) where status = 'open';

create table public.service_bookings (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete restrict,
  provider_id uuid not null references public.service_provider_profiles(id) on delete restrict,
  listing_id uuid not null references public.service_listings(id) on delete restrict,
  need_id uuid unique references public.service_needs(id) on delete restrict,
  service_title text not null,
  area text not null check (char_length(btrim(area)) between 2 and 202),
  details text not null check (char_length(btrim(details)) between 5 and 1500),
  status text not null default 'pending' check (status in (
    'pending','accepted','scheduled','in_progress','completion_pending','completed','cancelled','rejected'
  )),
  scheduled_at timestamptz,
  status_note text check (char_length(status_note) <= 600),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (customer_id <> provider_id)
);
create index service_bookings_customer_idx on public.service_bookings(customer_id, updated_at desc);
create index service_bookings_provider_idx on public.service_bookings(provider_id, updated_at desc);

create table public.service_offers (
  id uuid primary key default gen_random_uuid(),
  need_id uuid not null references public.service_needs(id) on delete restrict,
  provider_id uuid not null references public.service_provider_profiles(id) on delete restrict,
  listing_id uuid not null references public.service_listings(id) on delete restrict,
  message text not null check (char_length(btrim(message)) between 5 and 600),
  status text not null default 'active' check (status in ('active','selected','not_selected','withdrawn')),
  created_at timestamptz not null default now(),
  unique (need_id, provider_id)
);
create index service_offers_provider_idx on public.service_offers(provider_id, created_at desc);

create table public.service_reviews (
  booking_id uuid primary key references public.service_bookings(id) on delete restrict,
  provider_id uuid not null references public.service_provider_profiles(id) on delete restrict,
  rating integer not null check (rating between 1 and 5),
  comment text not null default '' check (char_length(comment) <= 800),
  created_at timestamptz not null default now()
);
create index service_reviews_provider_idx on public.service_reviews(provider_id, created_at desc);

-- Counters are updated only by the functions that verify completion/review.
create table public.service_provider_scores (
  provider_id uuid primary key references public.service_provider_profiles(id) on delete cascade,
  completed_jobs integer not null default 0 check (completed_jobs >= 0),
  review_count integer not null default 0 check (review_count >= 0),
  rating_total integer not null default 0 check (rating_total >= 0),
  average_rating numeric generated always as (
    case when review_count = 0 then 0 else round(rating_total::numeric / review_count, 2) end
  ) stored
);
create index service_score_order_idx on public.service_provider_scores(completed_jobs desc, average_rating desc, review_count desc)
  where completed_jobs > 0;

alter table public.service_provider_profiles enable row level security;
alter table public.service_listings enable row level security;
alter table public.service_bookings enable row level security;
alter table public.service_needs enable row level security;
alter table public.service_offers enable row level security;
alter table public.service_reviews enable row level security;
alter table public.service_provider_scores enable row level security;

revoke all on public.service_provider_profiles, public.service_listings, public.service_bookings,
  public.service_needs, public.service_offers, public.service_reviews, public.service_provider_scores
  from public, anon, authenticated;
grant select on public.service_provider_profiles, public.service_listings, public.service_bookings,
  public.service_needs, public.service_offers, public.service_reviews, public.service_provider_scores
  to authenticated;
-- All status changes and money-free booking writes go through the checked RPCs.
grant insert(id, headline, bio, service_area, city, lat_e2, lng_e2) on public.service_provider_profiles to authenticated;
grant update(headline, bio, service_area, city, lat_e2, lng_e2, published) on public.service_provider_profiles to authenticated;
grant insert(provider_id, title, category, description) on public.service_listings to authenticated;
grant update(title, category, description, active) on public.service_listings to authenticated;
grant insert(customer_id, title, category, area, city, description) on public.service_needs to authenticated;

create policy service_provider_read on public.service_provider_profiles for select to authenticated
using ((select private.current_profile_id()) is not null and (published or id = (select private.current_profile_id())));
create policy service_provider_create on public.service_provider_profiles for insert to authenticated
with check (id = (select private.current_profile_id()));
create policy service_provider_edit on public.service_provider_profiles for update to authenticated
using (id = (select private.current_profile_id())) with check (id = (select private.current_profile_id()));

create policy service_listing_read on public.service_listings for select to authenticated
using ((select private.current_profile_id()) is not null and (
  provider_id = (select private.current_profile_id())
  or (active and exists (select 1 from public.service_provider_profiles p where p.id = provider_id and p.published))
));
create policy service_listing_create on public.service_listings for insert to authenticated
with check (provider_id = (select private.current_profile_id()) and active);
create policy service_listing_edit on public.service_listings for update to authenticated
using (provider_id = (select private.current_profile_id())) with check (provider_id = (select private.current_profile_id()));

create policy service_booking_participants on public.service_bookings for select to authenticated
using ((select private.current_profile_id()) in (customer_id, provider_id));
create policy service_need_read on public.service_needs for select to authenticated
using (customer_id = (select private.current_profile_id()) or (
  status = 'open' and exists (
    select 1 from public.service_provider_profiles p
    where p.id = (select private.current_profile_id()) and p.published
      and p.city_key=private.service_city_key(service_needs.city)
  )
));
create policy service_need_create on public.service_needs for insert to authenticated
with check (customer_id = (select private.current_profile_id()) and status = 'open');
create policy service_offer_participants on public.service_offers for select to authenticated
using (provider_id = (select private.current_profile_id()) or exists (
  select 1 from public.service_needs n where n.id = need_id and n.customer_id = (select private.current_profile_id())
));
create policy service_review_read on public.service_reviews for select to authenticated
using ((select private.current_profile_id()) is not null);
create policy service_score_read on public.service_provider_scores for select to authenticated
using ((select private.current_profile_id()) is not null);

create function private.service_actor()
returns uuid language plpgsql stable set search_path = '' as $$
declare user_id uuid := private.current_profile_id();
begin
  if user_id is null or coalesce((select auth.jwt()->>'is_anonymous'), 'false') = 'true' then
    raise exception 'Sign in to continue.' using errcode='42501';
  end if;
  return user_id;
end;
$$;

create function private.create_service_booking(
  booking_id uuid, service_id uuid, service_area text, job_details text
) returns uuid language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.service_actor();
begin
  insert into public.service_bookings(id, customer_id, provider_id, listing_id, service_title, area, details)
  select booking_id, actor, s.provider_id, s.id, s.title, btrim(create_service_booking.service_area), btrim(job_details)
  from public.service_listings s join public.service_provider_profiles p on p.id=s.provider_id
  where s.id=service_id and s.active and p.published and p.id<>actor
  on conflict(id) do nothing;
  if not exists (
    select 1 from public.service_bookings b where b.id=booking_id and b.customer_id=actor and b.listing_id=service_id
  ) then raise exception 'This service is not available.' using errcode='22023'; end if;
  return booking_id;
end;
$$;

create function private.advance_service_booking(
  booking_id uuid, action text, appointment timestamptz, note text
) returns text language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.service_actor(); job public.service_bookings%rowtype; next_status text;
begin
  select * into job from public.service_bookings where id=booking_id
    and actor in (customer_id, provider_id) for update;
  if not found then raise exception 'Booking unavailable.' using errcode='42501'; end if;
  next_status := case
    when action='accept' and actor=job.provider_id and job.status='pending' then 'accepted'
    when action='reject' and actor=job.provider_id and job.status='pending' then 'rejected'
    when action='schedule' and actor=job.provider_id and job.status='accepted' and appointment > now() then 'scheduled'
    when action='start' and actor=job.provider_id and job.status='scheduled' then 'in_progress'
    when action='finish' and actor=job.provider_id and job.status='in_progress' then 'completion_pending'
    when action='confirm' and actor=job.customer_id and job.status='completion_pending' then 'completed'
    when action='cancel' and job.status in ('pending','accepted','scheduled') then 'cancelled'
  end;
  if next_status is null then raise exception 'This action is not available for the booking.' using errcode='22023'; end if;
  update public.service_bookings
    set status=next_status, scheduled_at=case when action='schedule' then appointment else job.scheduled_at end,
        status_note=coalesce(nullif(btrim(note),''),job.status_note), updated_at=now()
    where id=booking_id;
  if next_status='completed' then
    insert into public.service_provider_scores(provider_id,completed_jobs) values(job.provider_id,1)
    on conflict(provider_id) do update set completed_jobs=service_provider_scores.completed_jobs+1;
  end if;
  return next_status;
end;
$$;

create function private.review_service_booking(booking_id uuid, stars integer, review_text text)
returns void language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.service_actor(); job public.service_bookings%rowtype;
begin
  select * into job from public.service_bookings where id=booking_id and customer_id=actor and status='completed';
  if not found then raise exception 'Only the customer can review completed work.' using errcode='42501'; end if;
  insert into public.service_reviews(booking_id,provider_id,rating,comment)
    values(booking_id,job.provider_id,stars,coalesce(btrim(review_text),''))
    on conflict on constraint service_reviews_pkey do nothing;
  if found then
    update public.service_provider_scores
      set review_count=review_count+1, rating_total=rating_total+stars where provider_id=job.provider_id;
  end if;
end;
$$;

create function private.reply_to_service_need(need_id uuid, service_id uuid, reply text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.service_actor(); need public.service_needs%rowtype; offer_id uuid;
begin
  select * into need from public.service_needs where id=need_id and status='open' and customer_id<>actor for update;
  if not found or not exists (
    select 1 from public.service_listings s join public.service_provider_profiles p on p.id=s.provider_id
    where s.id=service_id and p.id=actor and s.active and p.published and s.category=need.category
      and p.city_key=private.service_city_key(need.city)
  ) then raise exception 'A published service in this category is required.' using errcode='22023'; end if;
  insert into public.service_offers(need_id,provider_id,listing_id,message)
  values(need.id,actor,service_id,btrim(reply))
  on conflict on constraint service_offers_need_id_provider_id_key
  do update set message=excluded.message, listing_id=excluded.listing_id, status='active'
  where service_offers.status in ('active','withdrawn')
  returning id into offer_id;
  return offer_id;
end;
$$;

create function private.book_service_offer(offer_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.service_actor(); offer public.service_offers%rowtype;
  need public.service_needs%rowtype; result uuid;
begin
  select * into offer from public.service_offers where id=offer_id;
  select * into need from public.service_needs where id=offer.need_id and customer_id=actor for update;
  if not found then raise exception 'This offer is unavailable.' using errcode='42501'; end if;
  -- Re-read under the same need lock used by replies.
  select * into offer from public.service_offers where id=offer_id;
  if need.status='booked' and offer.status='selected' then
    select id into result from public.service_bookings where need_id=need.id;
    return result;
  end if;
  if need.status <> 'open' or offer.status <> 'active' then
    raise exception 'This offer is unavailable.' using errcode='22023';
  end if;
  insert into public.service_bookings(customer_id,provider_id,listing_id,need_id,service_title,area,details,status)
  select actor,p.id,s.id,need.id,s.title,need.area || ', ' || need.city,need.description,'accepted'
  from public.service_listings s join public.service_provider_profiles p on p.id=s.provider_id
  where s.id=offer.listing_id and p.id=offer.provider_id and p.id<>actor and p.published and s.active
    and s.category=need.category and p.city_key=private.service_city_key(need.city)
  returning id into result;
  if result is null then raise exception 'This provider is unavailable.' using errcode='22023'; end if;
  update public.service_needs set status='booked' where id=need.id;
  update public.service_offers set status=case when id=offer_id then 'selected' else 'not_selected' end
    where need_id=need.id and status='active';
  return result;
end;
$$;

create function private.close_service_need(need_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.service_actor();
begin
  update public.service_needs set status='closed'
    where id=need_id and customer_id=actor and status='open';
  if not found then raise exception 'This request cannot be closed.' using errcode='22023'; end if;
  update public.service_offers o set status='not_selected'
    where o.need_id=close_service_need.need_id and o.status='active';
end;
$$;

revoke execute on function private.service_actor(), private.create_service_booking(uuid,uuid,text,text),
  private.advance_service_booking(uuid,text,timestamptz,text), private.review_service_booking(uuid,integer,text),
  private.reply_to_service_need(uuid,uuid,text), private.book_service_offer(uuid), private.close_service_need(uuid)
  from public, anon;
grant execute on function private.create_service_booking(uuid,uuid,text,text),
  private.advance_service_booking(uuid,text,timestamptz,text), private.review_service_booking(uuid,integer,text),
  private.reply_to_service_need(uuid,uuid,text), private.book_service_offer(uuid), private.close_service_need(uuid)
  to authenticated;

create function public.create_service_booking(booking_id uuid, service_id uuid, service_area text, job_details text)
returns uuid language sql security invoker set search_path='' as $$
  select private.create_service_booking(booking_id,service_id,service_area,job_details);
$$;
create function public.advance_service_booking(booking_id uuid, action text, appointment timestamptz default null, note text default null)
returns text language sql security invoker set search_path='' as $$
  select private.advance_service_booking(booking_id,action,appointment,note);
$$;
create function public.review_service_booking(booking_id uuid, stars integer, review_text text default '')
returns void language sql security invoker set search_path='' as $$
  select private.review_service_booking(booking_id,stars,review_text);
$$;
create function public.reply_to_service_need(need_id uuid, service_id uuid, reply text)
returns uuid language sql security invoker set search_path='' as $$
  select private.reply_to_service_need(need_id,service_id,reply);
$$;
create function public.book_service_offer(offer_id uuid)
returns uuid language sql security invoker set search_path='' as $$ select private.book_service_offer(offer_id); $$;
create function public.close_service_need(need_id uuid)
returns void language sql security invoker set search_path='' as $$ select private.close_service_need(need_id); $$;

revoke execute on function public.create_service_booking(uuid,uuid,text,text),
  public.advance_service_booking(uuid,text,timestamptz,text), public.review_service_booking(uuid,integer,text),
  public.reply_to_service_need(uuid,uuid,text), public.book_service_offer(uuid), public.close_service_need(uuid)
  from public, anon;
grant execute on function public.create_service_booking(uuid,uuid,text,text),
  public.advance_service_booking(uuid,text,timestamptz,text), public.review_service_booking(uuid,integer,text),
  public.reply_to_service_need(uuid,uuid,text), public.book_service_offer(uuid), public.close_service_need(uuid)
  to authenticated;

-- Browse by coverage point. Only rounded provider coordinates are stored.
create function public.find_service_providers(near_lat integer default null, near_lng integer default null, category_filter text default null)
returns table(provider_id uuid, display_name text, headline text, service_area text, city text,
  completed_jobs integer, review_count integer, average_rating numeric, distance_km numeric)
language sql stable security invoker set search_path='' as $$
  with origin as (select case when near_lat between -9000 and 9000 and near_lng between -18000 and 18000
    then extensions.st_setsrid(extensions.st_makepoint(near_lng/100.0,near_lat/100.0),4326)::extensions.geography end as point)
  select p.id, u.display_name, p.headline, p.service_area, p.city,
    coalesce(s.completed_jobs,0), coalesce(s.review_count,0), coalesce(s.average_rating,0),
    round((extensions.st_distance(p.point, o.point)/1000)::numeric,1)
  from public.service_provider_profiles p
  join public.profiles u on u.id=p.id
  left join public.service_provider_scores s on s.provider_id=p.id cross join origin o
  where p.published
    and ((near_lat is null and near_lng is null) or extensions.st_dwithin(p.point,o.point,5000))
    and exists(select 1 from public.service_listings l where l.provider_id=p.id and l.active
      and (category_filter is null or l.category=category_filter))
  order by 9 nulls last, 6 desc, 8 desc, p.id
  limit 100;
$$;

create function public.service_leaderboard(
  rank_scope text, scope_city text default null, scope_area text default null,
  near_lat integer default null, near_lng integer default null
)
returns table(provider_id uuid, display_name text, headline text, service_area text, city text,
  completed_jobs integer, review_count integer, average_rating numeric, rank_position bigint)
language sql stable security invoker set search_path='' as $$
  with origin as (select case when near_lat between -9000 and 9000 and near_lng between -18000 and 18000
    then extensions.st_setsrid(extensions.st_makepoint(near_lng/100.0,near_lat/100.0),4326)::extensions.geography end as point)
  select p.id, u.display_name, p.headline, p.service_area, p.city,
    s.completed_jobs, s.review_count, s.average_rating,
    rank() over(order by s.completed_jobs desc, s.average_rating desc, s.review_count desc)
  from public.service_provider_profiles p join public.profiles u on u.id=p.id
  join public.service_provider_scores s on s.provider_id=p.id cross join origin o
  where p.published and p.country_code='BD' and s.completed_jobs>0 and (
    rank_scope='country' or
    (rank_scope='city' and p.city_key=private.service_city_key(scope_city)) or
    (rank_scope='area' and p.city_key=private.service_city_key(scope_city)
      and p.area_key=private.service_area_key(scope_area)) or
    (rank_scope='nearby' and extensions.st_dwithin(p.point,o.point,5000))
  )
  order by 9, p.id limit 100;
$$;

create function public.service_provider_rank(p_id uuid, near_lat integer default null, near_lng integer default null)
returns jsonb language sql stable security invoker set search_path='' as $$
  with own as (
    select p.city_key, p.area_key, p.country_code, p.point, s.completed_jobs, s.average_rating, s.review_count
    from public.service_provider_profiles p join public.service_provider_scores s on s.provider_id=p.id
    where p.id=p_id and p.published and s.completed_jobs>0
  ), origin as (select case when near_lat between -9000 and 9000 and near_lng between -18000 and 18000
    then extensions.st_setsrid(extensions.st_makepoint(near_lng/100.0,near_lat/100.0),4326)::extensions.geography end as point)
  select coalesce((
    select jsonb_build_object(
      'country', 1 + count(*) filter(where p.id is not null),
      'city', 1 + count(*) filter(where p.city_key=t.city_key),
      'area', 1 + count(*) filter(where p.city_key=t.city_key and p.area_key=t.area_key),
      'nearby', case when extensions.st_dwithin(t.point,o.point,5000) then
        1 + count(*) filter(where extensions.st_dwithin(p.point,o.point,5000)) end
    )
    from own t cross join origin o
    left join (public.service_provider_profiles p join public.service_provider_scores s on s.provider_id=p.id)
      on p.published and p.country_code=t.country_code and (s.completed_jobs,s.average_rating,s.review_count)
        > (t.completed_jobs,t.average_rating,t.review_count)
    group by t.point,o.point
  ),'{}'::jsonb);
$$;

revoke execute on function public.find_service_providers(integer,integer,text),
  public.service_leaderboard(text,text,text,integer,integer), public.service_provider_rank(uuid,integer,integer)
  from public, anon;
grant execute on function public.find_service_providers(integer,integer,text),
  public.service_leaderboard(text,text,text,integer,integer), public.service_provider_rank(uuid,integer,integer)
  to authenticated;

alter publication supabase_realtime add table public.service_bookings, public.service_offers;

commit;
