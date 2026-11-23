begin;

alter table private.griyo_report_admins
  add column role text not null default 'admin' check(role in ('staff','admin')),
  add column is_owner boolean not null default false check(not is_owner or role='admin');
update private.griyo_report_admins set is_owner=true
where account_id=(select account_id from private.griyo_report_admins order by granted_at,account_id limit 1);
create unique index griyo_single_console_owner on private.griyo_report_admins(is_owner) where is_owner;

create function private.griyo_console_candidate()
returns boolean language sql stable security definer set search_path='' as $$
  select coalesce(private.is_griyo_supabase_jwt(),false) and exists (
    select 1 from auth.users u where u.id=auth.uid() and u.is_anonymous is not true
    and u.email_confirmed_at is not null and (
      exists(select 1 from private.griyo_report_admins a where a.account_id=u.id and a.role='admin') or
      (u.confirmation_sent_at is not null and u.email_confirmed_at>=u.confirmation_sent_at and
       exists(select 1 from private.pending_griyo_report_admins p where p.email=lower(u.email)))
    )
  );
$$;
create function private.griyo_console_mfa()
returns boolean language sql stable security definer set search_path='' as $$
  select coalesce(private.is_griyo_supabase_jwt(),false)
   and coalesce(auth.jwt()->>'aal','')='aal2'
   and exists(select 1 from auth.sessions s where s.user_id=auth.uid()
     and s.id::text=auth.jwt()->>'session_id' and s.aal='aal2'
     and (s.not_after is null or s.not_after>now()))
   and exists(select 1 from auth.mfa_factors f where f.user_id=auth.uid()
     and f.factor_type='totp' and f.status='verified');
$$;

create or replace function private.can_review_griyo_reports()
returns boolean language sql stable security definer set search_path='' as $$
  select private.griyo_console_mfa() and exists(
    select 1 from private.griyo_report_admins a join auth.users u on u.id=a.account_id
      where a.account_id=auth.uid() and a.role='admin'
        and u.email_confirmed_at is not null and u.is_anonymous is not true
        and (u.banned_until is null or u.banned_until<=now())
  );
$$;

create or replace function private.activate_griyo_report_admin()
returns boolean language plpgsql security definer set search_path='' as $$
declare account uuid := auth.uid(); confirmed_email text;
begin
  if private.can_review_griyo_reports() then return true; end if;
  if not private.griyo_console_mfa() then return false; end if;
  select lower(u.email) into confirmed_email from auth.users u
  where u.id=account and u.is_anonymous is not true and u.confirmation_sent_at is not null
    and u.email_confirmed_at>=u.confirmation_sent_at
    and (u.banned_until is null or u.banned_until<=now());
  if confirmed_email is null then return false; end if;
  perform pg_advisory_xact_lock(810734,3);
  delete from private.pending_griyo_report_admins a where a.email=confirmed_email;
  if found then
    insert into private.griyo_report_admins(account_id,role,is_owner)
    values(account,'admin',not exists(select 1 from private.griyo_report_admins where is_owner))
    on conflict(account_id) do update set role='admin';
    return true;
  end if;
  return private.can_review_griyo_reports();
end;
$$;
create function public.griyo_console_candidate()
returns boolean language sql stable set search_path='' as $$
  select private.griyo_console_candidate();
$$;

create table private.griyo_account_restrictions (
  profile_id uuid primary key references public.profiles on delete cascade,
  state text not null check(state in ('blocked','suspended')),
  ends_at timestamptz,
  reason text not null check(length(btrim(reason)) between 1 and 1000),
  check((state='suspended')=(ends_at is not null))
);
alter table private.griyo_account_restrictions enable row level security;
revoke all on private.griyo_account_restrictions from public,anon,authenticated;

create function private.griyo_account_allowed()
returns boolean language sql stable security definer set search_path='' as $$
  select not exists (
    select 1 from private.profile_identities i join private.griyo_account_restrictions r using(profile_id)
    where (r.ends_at is null or r.ends_at>now())
      and case
        when private.is_griyo_supabase_jwt() then i.supabase_user_id=auth.uid()
        when private.is_griyo_firebase_jwt() then i.firebase_uid=(select private.jwt_subject())
        else false end
  );
$$;
create function public.griyo_account_allowed()
returns boolean language sql stable set search_path='' as $$
  select private.griyo_account_allowed();
$$;
create or replace function private.current_profile_id()
returns uuid language plpgsql stable security definer set search_path='' as $$
declare subject text := private.jwt_subject(); resolved_profile_id uuid;
begin
  if subject is null or not private.griyo_account_allowed() then return null; end if;
  if private.is_griyo_firebase_jwt() then
    select i.profile_id into resolved_profile_id from private.profile_identities i where i.firebase_uid=subject;
  elsif private.is_griyo_supabase_jwt() then
    select i.profile_id into resolved_profile_id from private.profile_identities i where i.supabase_user_id=auth.uid();
  end if;
  return resolved_profile_id;
end;
$$;
-- Some legacy read policies allow signed-in users to browse without a profile.
do $$
declare relation text;
begin
  foreach relation in array array['profiles','property_listings','looking_for_requests','service_provider_profiles',
    'service_listings','service_reviews','service_provider_scores','service_bookings','griyo_reports'] loop
    execute format('create policy griyo_account_permitted on public.%I as restrictive for all to authenticated
      using ((select private.griyo_account_allowed())) with check ((select private.griyo_account_allowed()))',relation);
  end loop;
end;
$$;

alter table public.property_listings add column moderation_status text not null default 'approved'
  check(moderation_status in ('pending','approved','rejected'));
alter table public.property_listings add column moderation_note text;
alter table public.property_listings alter column moderation_status set default 'pending';
create index griyo_property_review_idx on public.property_listings(created_at desc) where moderation_status='pending';
grant select(moderation_status,moderation_note) on public.property_listings to authenticated;
drop policy property_owner_insert on public.property_listings;
create policy property_owner_insert on public.property_listings for insert to authenticated
with check(owner_profile_id=(select private.current_profile_id()) and status='paused' and moderation_status='pending'
  and not is_featured and not is_verified and save_count=0 and view_count=0
  and firebase_document_id is null and relisted_from is null);
create function private.griyo_check_property_review() returns trigger
language plpgsql set search_path='' as $$
begin
  if tg_op='INSERT' and new.moderation_status='pending' then
    new.status:='paused';
  elsif new.status='active' and new.moderation_status<>'approved' then
    raise exception 'Post approval is required.' using errcode='G0004';
  end if;
  return new;
end;
$$;
-- The hold check runs before the pending-status trigger on a relist.
create trigger zz_griyo_property_review before insert or update of status,moderation_status on public.property_listings
for each row execute function private.griyo_check_property_review();

alter table public.service_provider_profiles
  add column verification_status text not null default 'pending'
    check(verification_status in ('pending','in_review','approved','rejected')),
  add column verification_note text,
  add column document_verified boolean not null default false;
update public.service_provider_profiles set verification_status='approved' where published;
create index griyo_provider_review_idx on public.service_provider_profiles(created_at desc)
  where verification_status='in_review';

create table private.griyo_provider_documents(
  provider_id uuid primary key references public.service_provider_profiles on delete cascade,
  object_path text not null unique,
  submitted_at timestamptz not null default now()
);
alter table private.griyo_provider_documents enable row level security;
revoke all on private.griyo_provider_documents from public,anon,authenticated;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
 ('griyo-provider-documents','griyo-provider-documents',false,8388608,array['image/jpeg','image/png','image/webp']),
 ('griyo-banners','griyo-banners',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do nothing;
create policy griyo_provider_document_upload on storage.objects for insert to authenticated
with check(bucket_id='griyo-provider-documents' and (storage.foldername(name))[1]=(select private.current_profile_id())::text);
create policy griyo_provider_document_owner_read on storage.objects for select to authenticated
using(bucket_id='griyo-provider-documents' and ((storage.foldername(name))[1]=(select private.current_profile_id())::text
  or (select private.can_review_griyo_reports())));
create policy griyo_admin_banner_upload on storage.objects for insert to authenticated
with check(bucket_id='griyo-banners' and (select private.can_review_griyo_reports()));
create policy griyo_admin_banner_read on storage.objects for select to authenticated
using(bucket_id='griyo-banners' and (select private.can_review_griyo_reports()));

create function private.submit_griyo_provider_document(document_path text)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.service_actor();
begin
  if split_part(document_path,'/',1) is distinct from actor::text or not exists(
    select 1 from storage.objects o where o.bucket_id='griyo-provider-documents' and o.name=document_path
  ) then raise exception 'Document unavailable.' using errcode='42501'; end if;
  update public.service_provider_profiles set verification_status='in_review',verification_note=null,published=false
  where id=actor and (verification_status in ('pending','rejected') or (verification_status='approved' and not document_verified));
  if not found then raise exception 'Application unavailable.' using errcode='22023'; end if;
  insert into private.griyo_provider_documents(provider_id,object_path) values(actor,document_path)
  on conflict(provider_id) do update set object_path=excluded.object_path,submitted_at=now();
end;
$$;
create function public.submit_griyo_provider_document(document_path text)
returns void language sql set search_path='' as $$
  select private.submit_griyo_provider_document(document_path);
$$;
create function private.resubmit_griyo_property(post_key uuid)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.service_actor();
begin
  update public.property_listings set moderation_status='pending',moderation_note=null,status='paused'
  where id=post_key and owner_profile_id=actor and moderation_status='rejected' and status='paused';
  if not found then raise exception 'Post unavailable.' using errcode='22023'; end if;
end;
$$;
create function public.resubmit_griyo_property(post_key uuid)
returns void language sql set search_path='' as $$
  select private.resubmit_griyo_property(post_key);
$$;
revoke execute on function private.resubmit_griyo_property(uuid),public.resubmit_griyo_property(uuid)
from public,anon,authenticated;
grant execute on function private.resubmit_griyo_property(uuid),public.resubmit_griyo_property(uuid) to authenticated;

create function private.griyo_check_provider_review() returns trigger
language plpgsql set search_path='' as $$
begin
  if new.published and new.verification_status<>'approved' then
    raise exception 'Provider approval is required.' using errcode='G0004';
  end if;
  return new;
end;
$$;
create trigger griyo_provider_approval before insert or update of published,verification_status
on public.service_provider_profiles for each row execute function private.griyo_check_provider_review();

create table public.griyo_app_settings (
  id integer primary key default 1 check(id=1),
  maintenance boolean not null default false,
  min_android_build integer not null default 1 check(min_android_build>0),
  update_url text check(update_url is null or update_url like 'https://%'),
  support_phone text check(length(support_phone)<=50),
  terms_url text check(terms_url is null or terms_url like 'https://%'),
  privacy_url text check(privacy_url is null or privacy_url like 'https://%'),
  check(min_android_build=1 or update_url is not null)
);
insert into public.griyo_app_settings(id) values(1);

create table public.griyo_banners (
  id uuid primary key default gen_random_uuid(),
  title text not null check(length(btrim(title)) between 1 and 100),
  object_path text not null,
  enabled boolean not null default false,
  position integer not null default 0,
  starts_at timestamptz not null default now(),
  ends_at timestamptz,
  check(ends_at is null or ends_at>starts_at)
);

create table public.griyo_service_categories (
  id text primary key check(id~'^[a-z][a-z0-9_]{1,39}$'),
  label_en text not null check(length(btrim(label_en)) between 1 and 80),
  label_bn text not null check(length(btrim(label_bn)) between 1 and 80),
  enabled boolean not null default true,
  position integer not null default 0
);
insert into public.griyo_service_categories(id,label_en,label_bn,position) values
 ('home_repair','Home Repair','ঘর মেরামত',10),('painting','Painting','রং করা',20),('cleaning','Cleaning','পরিষ্কার',30),
 ('appliance_repair','Appliance Repair','যন্ত্রপাতি মেরামত',40),('electrical','Electrical','বিদ্যুৎ মেরামত',50),
 ('ac_repair','AC Repair','এসি মেরামত',60),('plumbing','Plumbing','প্লাম্বিং',70),
 ('appliance','Appliance','গৃহস্থালি যন্ত্রপাতি',80),('pest_control','Pest Control','পোকামাকড় নিয়ন্ত্রণ',90),
 ('shifting','Moving','বাসা বদল',100),('salon','Salon','সেলুন',110),('cooking','Cooking','রান্না',120);

create function private.griyo_check_service_category() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if tg_op='UPDATE' and new.category=old.category then return new; end if;
  if not exists(select 1 from public.griyo_service_categories c where c.id=new.category and c.enabled) then
    raise exception 'Service category is unavailable.' using errcode='22023';
  end if;
  return new;
end;
$$;
create trigger griyo_listing_category before insert or update of category on public.service_listings
for each row execute function private.griyo_check_service_category();
create trigger griyo_need_category before insert or update of category on public.service_needs
for each row execute function private.griyo_check_service_category();
revoke execute on function private.griyo_check_service_category() from public,anon,authenticated;

create table public.griyo_service_areas (
  id uuid primary key default gen_random_uuid(),
  city_en text not null check(length(btrim(city_en)) between 1 and 80),
  city_bn text not null check(length(btrim(city_bn)) between 1 and 80),
  area_en text not null check(length(btrim(area_en)) between 1 and 80),
  area_bn text not null check(length(btrim(area_bn)) between 1 and 80),
  enabled boolean not null default true,
  unique(city_en,area_en)
);
insert into public.griyo_service_areas(city_en,city_bn,area_en,area_bn) values
 ('Dhaka','ঢাকা','Mirpur','মিরপুর'),('Dhaka','ঢাকা','Uttara','উত্তরা'),
 ('Dhaka','ঢাকা','Dhanmondi','ধানমন্ডি'),('Chattogram','চট্টগ্রাম','Agrabad','আগ্রাবাদ');

alter table public.griyo_app_settings enable row level security;
alter table public.griyo_banners enable row level security;
alter table public.griyo_service_categories enable row level security;
alter table public.griyo_service_areas enable row level security;
revoke all on public.griyo_app_settings,public.griyo_banners,public.griyo_service_categories,public.griyo_service_areas from public,anon,authenticated;
grant select on public.griyo_app_settings to anon,authenticated;
grant select on public.griyo_banners,public.griyo_service_categories,public.griyo_service_areas to authenticated;
create policy griyo_settings_read on public.griyo_app_settings for select to anon,authenticated using(true);
create policy griyo_banners_read on public.griyo_banners for select to authenticated
  using(enabled and starts_at<=now() and (ends_at is null or ends_at>now()));
create policy griyo_category_read on public.griyo_service_categories for select to authenticated using(true);
create policy griyo_area_read on public.griyo_service_areas for select to authenticated using(enabled);

create table private.griyo_admin_audit (
  id bigint generated always as identity primary key,
  actor uuid references auth.users on delete set null,
  action text not null,
  target text not null,
  details jsonb not null default '{}'::jsonb,
  occurred_at timestamptz not null default clock_timestamp()
);
alter table private.griyo_admin_audit enable row level security;
revoke all on private.griyo_admin_audit from public,anon,authenticated;

create table public.griyo_announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null check(length(btrim(title)) between 1 and 90),
  body text not null check(length(btrim(body)) between 1 and 240),
  audience text not null check(audience in ('all','providers','customers')),
  devices integer not null default 0,
  created_at timestamptz not null default now()
);
create table private.griyo_announcement_recipients (
  announcement_id uuid references public.griyo_announcements on delete cascade,
  profile_id uuid references public.profiles on delete cascade,
  primary key(announcement_id,profile_id)
);
alter table public.griyo_announcements enable row level security;
alter table private.griyo_announcement_recipients enable row level security;
revoke all on public.griyo_announcements,private.griyo_announcement_recipients from public,anon,authenticated;
grant select on public.griyo_announcements to authenticated,service_role;
create function private.can_read_griyo_announcement(announcement uuid)
returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from private.griyo_announcement_recipients r
    where r.announcement_id=announcement and r.profile_id=(select private.current_profile_id()));
$$;
create policy griyo_announcement_read on public.griyo_announcements for select to authenticated
  using(private.can_read_griyo_announcement(id));
alter table private.android_push_jobs drop constraint android_push_jobs_source_check;
alter table private.android_push_jobs add constraint android_push_jobs_source_check
check(source in ('chat','service','rental','announcement'));

create or replace function public.claim_android_pushes()
returns table(job_id bigint, claim uuid, token text, language text, recipient uuid, source text, event text, alert_id uuid)
language plpgsql security definer set search_path='' as $$
begin
  delete from private.android_push_jobs j where j.next_attempt<=now() and
    (j.attempts>=6 or j.created_at<now()-interval '1 day'
      or not case j.source
        when 'chat' then exists(select 1 from public.chat_messages m where m.id=j.alert_id and m.read_at is null)
        when 'service' then exists(select 1 from public.service_alerts a where a.id=j.alert_id and a.read_at is null)
        when 'announcement' then exists(select 1 from public.griyo_announcements a where a.id=j.alert_id)
        else exists(select 1 from public.rental_match_alerts a where a.id=j.alert_id and a.read_at is null and a.retired_at is null)
      end);
  return query with candidates as (
    select j.id from private.android_push_jobs j where j.next_attempt<=now()
    order by j.next_attempt,j.id limit 30 for update skip locked
  ), leased as (
    update private.android_push_jobs j set attempts=j.attempts+1,next_attempt=now()+interval '2 minutes',lease=gen_random_uuid()
    from candidates c where j.id=c.id returning j.*
  )
  select j.id,j.lease,d.token,d.language,j.recipient,j.source,j.event,j.alert_id
  from leased j join private.android_push_devices d on d.installation=j.installation and d.profile_id=j.recipient;
end;
$$;

create function private.griyo_admin_read(section text, search text, state_filter text, page_offset integer)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb; pattern text := '%'||left(coalesce(search,''),120)||'%';
  skip integer := greatest(0,least(coalesce(page_offset,0),50000));
begin
  if not private.can_review_griyo_reports() then raise exception 'Admin access and 2FA required.' using errcode='42501'; end if;
  case section
    when 'overview' then
      return jsonb_build_object(
        'users',(select count(*) from auth.users where is_anonymous is not true),
        'staff',(select count(*) from private.griyo_report_admins where role='staff'),
        'properties',(select count(*) from public.property_listings),
        'bookings',(select count(*) from public.service_bookings),
        'signups_today',(select count(*) from auth.users where is_anonymous is not true
          and created_at>=date_trunc('day',now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka'),
        'pending_reports',(select count(*) from public.griyo_reports where status in ('submitted','in_review')),
        'pending_providers',(select count(*) from public.service_provider_profiles where verification_status='in_review'),
        'pending_properties',(select count(*) from public.property_listings where moderation_status='pending'),
        'owner',(select coalesce(bool_or(is_owner),false) from private.griyo_report_admins where account_id=auth.uid())
      );
    when 'users' then
      select jsonb_agg(to_jsonb(t)) into result from (
        select p.id, p.display_name,p.city,p.bio,u.email,i.supabase_user_id as account_id,
          coalesce(a.role,'user') as role,coalesce(a.is_owner,false) as owner,
          case when r.ends_at is null or r.ends_at>now() then coalesce(r.state,'active') else 'active' end as state,
          r.ends_at,r.reason,p.created_at,u.email_confirmed_at is not null as confirmed
        from public.profiles p left join private.profile_identities i on i.profile_id=p.id
        left join auth.users u on u.id=i.supabase_user_id
        left join private.griyo_report_admins a on a.account_id=u.id
        left join private.griyo_account_restrictions r on r.profile_id=p.id
        where p.display_name ilike pattern or u.email ilike pattern or p.id::text=search
        order by p.created_at desc,p.id limit 30 offset skip
      ) t;
    when 'providers' then
      select jsonb_agg(to_jsonb(t)) into result from (
        select s.id,p.display_name,s.headline,s.bio,s.city,s.service_area,s.published,s.verification_status,
          s.verification_note,d.submitted_at,d.object_path,sc.completed_jobs,sc.review_count,sc.average_rating
        from public.service_provider_profiles s join public.profiles p on p.id=s.id
        left join private.griyo_provider_documents d on d.provider_id=s.id
        left join public.service_provider_scores sc on sc.provider_id=s.id
        where (state_filter is null or s.verification_status=state_filter)
          and (p.display_name ilike pattern or s.headline ilike pattern or s.city ilike pattern)
        order by coalesce(d.submitted_at,s.created_at) desc,s.id limit 30 offset skip
      ) t;
    when 'reviews' then
      select jsonb_agg(to_jsonb(t)) into result from (
        select rating,comment,created_at from public.service_reviews
        where provider_id::text=search order by created_at desc,booking_id limit 30 offset skip
      ) t;
    when 'properties' then
      select jsonb_agg(to_jsonb(t)) into result from (
        select p.id,p.title,p.display_address,p.property_type,p.description,p.rent_amount,p.status,
          p.moderation_status,p.moderation_note,p.is_featured,p.created_at,owner.display_name,
          p.media->'imageUrls' as images,
          (select h.report_id from private.griyo_moderation_holds h where h.kind='property' and h.target_id=p.id) as held_by_report
        from public.property_listings p left join public.profiles owner on owner.id=p.owner_profile_id
        where (state_filter is null or p.moderation_status=state_filter)
          and (p.title ilike pattern or p.display_address ilike pattern or p.id::text=search)
        order by p.created_at desc,p.id limit 30 offset skip
      ) t;
    when 'reports' then
      select jsonb_agg(to_jsonb(t)) into result from (
        select r.* from public.griyo_reports r
        where (state_filter is null or r.status=state_filter) and (r.target_title ilike pattern or r.kind=search)
        order by created_at desc,id limit 30 offset skip
      ) t;
    when 'banners' then
      select jsonb_agg(to_jsonb(t)) into result from (
        select * from public.griyo_banners where title ilike pattern order by position, id limit 30 offset skip
      ) t;
    when 'categories' then
      select jsonb_agg(to_jsonb(t)) into result from (
        select * from public.griyo_service_categories where label_en ilike pattern or label_bn ilike pattern
        order by position,id limit 30 offset skip
      ) t;
    when 'areas' then
      select jsonb_agg(to_jsonb(t)) into result from (
        select * from public.griyo_service_areas where city_en ilike pattern or city_bn ilike pattern
        or area_en ilike pattern or area_bn ilike pattern order by city_en,area_en,id limit 30 offset skip
      ) t;
    when 'announcements' then
      select jsonb_agg(to_jsonb(t)) into result from (
        select * from public.griyo_announcements where title ilike pattern
        order by created_at desc,id limit 30 offset skip
      ) t;
    when 'settings' then
      return (select to_jsonb(s) from public.griyo_app_settings s where id=1);
    when 'audit' then
      select jsonb_agg(to_jsonb(t)) into result from (
        select l.action,l.target,l.details,l.occurred_at,u.email as actor from (
          select action,target,details,occurred_at,actor from private.griyo_admin_audit
          union all
          select 'report.'||action,report_id::text,jsonb_build_object('reason',public_note),created_at,moderator_id
          from private.griyo_report_decisions
        ) l left join auth.users u on u.id=l.actor
        where l.action ilike pattern or l.target ilike pattern or u.email ilike pattern
        order by l.occurred_at desc,l.target limit 30 offset skip
      ) t;
    else raise exception 'Unknown section.' using errcode='22023';
  end case;
  return coalesce(result,'[]'::jsonb);
end;
$$;

create function private.griyo_admin_write(operation text, item text, data jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  entity uuid;
  account uuid;
  reason text := btrim(coalesce(data->>'reason',''));
  role_name text := data->>'role';
  next_state text := data->>'state';
  path text := data->>'object_path';
  affected integer;
  details jsonb := '{}'::jsonb;
begin
  if not private.can_review_griyo_reports() then raise exception 'Admin access and 2FA required.' using errcode='42501'; end if;
  if operation in ('user_state','user_role','provider_decision','property_decision','property_featured') then entity:=item::uuid; end if;
  case operation
    when 'user_state' then
      if next_state is null or next_state not in ('blocked','active','suspended')
        or (next_state<>'active' and length(reason) not between 1 and 1000) then
        raise exception 'A valid restriction and reason are required.' using errcode='22023';
      end if;
      perform 1 from public.profiles where id=entity for update;
      if not found then raise exception 'User unavailable.' using errcode='22023'; end if;
      if exists(select 1 from private.profile_identities i join private.griyo_report_admins a on a.account_id=i.supabase_user_id
          where i.profile_id=entity and a.role='admin') then
        raise exception 'Admin accounts cannot be restricted here.' using errcode='42501';
      end if;
      if next_state='active' then
        delete from private.griyo_account_restrictions r where r.profile_id=entity;
      else
        if next_state='suspended' and (data->>'ends_at' is null or (data->>'ends_at')::timestamptz<=now()) then
          raise exception 'Choose a future suspension end.' using errcode='22023';
        end if;
        insert into private.griyo_account_restrictions(profile_id,state,ends_at,reason)
        values(entity,next_state,case when next_state='suspended' then (data->>'ends_at')::timestamptz end,reason)
        on conflict(profile_id) do update set state=excluded.state,ends_at=excluded.ends_at,reason=excluded.reason;
        delete from private.android_push_devices where profile_id=entity;
      end if;
      details:=jsonb_build_object('state',next_state,'reason',reason,'ends_at',data->>'ends_at');
    when 'user_role' then
      if not exists(select 1 from private.griyo_report_admins a where a.account_id=auth.uid() and a.is_owner) then
        raise exception 'Owner access is required to change roles.' using errcode='42501';
      end if;
      perform 1 from public.profiles where id=entity for update;
      select u.id into account from private.profile_identities i join auth.users u on u.id=i.supabase_user_id
      where i.profile_id=entity and u.email_confirmed_at is not null and u.is_anonymous is not true;
      if account is null or exists(select 1 from private.griyo_report_admins a where a.account_id=account and a.is_owner) then
        raise exception 'Role changes require an eligible confirmed account.' using errcode='22023';
      end if;
      if role_name='user' then
        delete from private.griyo_report_admins a where a.account_id=account;
      elsif role_name in ('staff','admin') then
        if exists(select 1 from private.griyo_account_restrictions r where r.profile_id=entity and (r.ends_at is null or r.ends_at>now())) then
          raise exception 'Remove the account restriction first.' using errcode='22023';
        end if;
        insert into private.griyo_report_admins(account_id,role) values(account,role_name)
        on conflict(account_id) do update set role=excluded.role;
      else raise exception 'Invalid role.' using errcode='22023';
      end if;
      details:=jsonb_build_object('role',role_name);
    when 'provider_decision' then
      if next_state is null or next_state not in ('approved','rejected') or length(reason) not between 1 and 1000 then
        raise exception 'A reason is required.' using errcode='22023';
      end if;
      update public.service_provider_profiles p
      set verification_status=next_state,verification_note=case when next_state='rejected' then reason end,
        document_verified=next_state='approved',
        published=case when next_state='rejected' then false else p.published end
      where p.id=entity and (next_state='rejected' or p.verification_status='in_review')
        and (next_state='rejected' or exists(select 1 from private.griyo_provider_documents d where d.provider_id=entity));
      if not found then raise exception 'No submitted application is available.' using errcode='22023'; end if;
      details:=jsonb_build_object('state',next_state,'reason',reason);
    when 'property_decision' then
      if next_state is null or next_state not in ('approved','rejected') or length(reason) not between 1 and 1000 then
        raise exception 'A reason is required.' using errcode='22023';
      end if;
      update public.property_listings p set moderation_status=next_state,moderation_note=case when next_state='rejected' then reason end,
        status=case when next_state='rejected' and p.status in ('active','paused') then 'paused'
          when next_state='approved' and p.status='paused' then 'active' else p.status end
      where p.id=entity;
      if not found then raise exception 'Post unavailable.' using errcode='22023'; end if;
      details:=jsonb_build_object('state',next_state,'reason',reason);
    when 'property_featured' then
      update public.property_listings p set is_featured=(data->>'enabled')::boolean
      where p.id=entity and (not (data->>'enabled')::boolean or (p.status='active' and p.moderation_status='approved'));
      if not found then raise exception 'Only active approved posts can be featured.' using errcode='22023'; end if;
      details:=jsonb_build_object('enabled',data->'enabled');
    when 'banner' then
      if not exists(select 1 from storage.objects where bucket_id='griyo-banners' and name=path) then
        raise exception 'Upload a banner image first.' using errcode='22023';
      end if;
      entity:=coalesce(nullif(item,'')::uuid,gen_random_uuid());
      insert into public.griyo_banners(id,title,object_path,enabled,position,starts_at,ends_at)
      values(entity,data->>'title',path,coalesce((data->>'enabled')::boolean,false),
        coalesce((data->>'position')::int,0),coalesce((data->>'starts_at')::timestamptz,now()),(data->>'ends_at')::timestamptz)
      on conflict(id) do update set title=excluded.title,object_path=excluded.object_path,enabled=excluded.enabled,
        position=excluded.position,starts_at=excluded.starts_at,ends_at=excluded.ends_at;
    when 'category' then
      insert into public.griyo_service_categories(id,label_en,label_bn,enabled,position)
      values(item,data->>'label_en',data->>'label_bn',coalesce((data->>'enabled')::boolean,true),coalesce((data->>'position')::int,0))
      on conflict(id) do update set label_en=excluded.label_en,label_bn=excluded.label_bn,
        enabled=excluded.enabled,position=excluded.position;
    when 'area' then
      entity:=coalesce(nullif(item,'')::uuid,gen_random_uuid());
      insert into public.griyo_service_areas(id,city_en,city_bn,area_en,area_bn,enabled)
      values(entity,data->>'city_en',data->>'city_bn',data->>'area_en',data->>'area_bn',coalesce((data->>'enabled')::boolean,true))
      on conflict(id) do update set city_en=excluded.city_en,city_bn=excluded.city_bn,area_en=excluded.area_en,
        area_bn=excluded.area_bn,enabled=excluded.enabled;
    when 'settings' then
      update public.griyo_app_settings set maintenance=coalesce((data->>'maintenance')::boolean,false),
        min_android_build=(data->>'min_android_build')::int,update_url=nullif(data->>'update_url',''),
        support_phone=nullif(data->>'support_phone',''),terms_url=nullif(data->>'terms_url',''),
        privacy_url=nullif(data->>'privacy_url','') where id=1;
      details:=data;
    when 'announce' then
      entity:=item::uuid;
      insert into public.griyo_announcements(id,title,body,audience)
        values(entity,btrim(data->>'title'),btrim(data->>'body'),data->>'audience') on conflict(id) do nothing;
      if not found then return (select jsonb_build_object('id',id,'devices',devices) from public.griyo_announcements where id=entity); end if;
      insert into private.griyo_announcement_recipients(announcement_id,profile_id)
      select distinct entity, d.profile_id from private.android_push_devices d
      left join public.service_provider_profiles p on p.id=d.profile_id and p.verification_status='approved'
      where d.updated_at>now()-interval '60 days'
        and case data->>'audience' when 'all' then true when 'providers' then p.id is not null else p.id is null end;
      insert into private.android_push_jobs(installation,recipient,source,event,alert_id)
      select d.installation,d.profile_id,'announcement','announcement',entity
      from private.android_push_devices d join private.griyo_announcement_recipients r on r.profile_id=d.profile_id
      where r.announcement_id=entity and d.updated_at>now()-interval '60 days';
      get diagnostics affected=row_count;
      update public.griyo_announcements set devices=affected where id=entity;
      details:=jsonb_build_object('audience',data->>'audience','devices',affected);
    else raise exception 'Unknown operation.' using errcode='22023';
  end case;
  insert into private.griyo_admin_audit(actor,action,target,details)
  values(auth.uid(),operation,coalesce(entity::text,nullif(item,''),'settings'),details);
  return jsonb_build_object('id',entity,'devices',affected);
end;
$$;
create function public.griyo_admin_read(section text, search text default '', state_filter text default null, page_offset integer default 0)
returns jsonb language sql stable set search_path='' as $$
  select private.griyo_admin_read(section,search,state_filter,page_offset);
$$;
create function public.griyo_admin_write(operation text, item text default '', data jsonb default '{}'::jsonb)
returns jsonb language sql set search_path='' as $$
  select private.griyo_admin_write(operation,item,data);
$$;

create or replace function private.decide_griyo_report(report_key uuid, expected_revision integer, review_action text, public_note text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  report public.griyo_reports%rowtype;
  note text := btrim(coalesce(public_note,''), E' \n\r\t');
  changed integer;
  next_status text;
begin
  if not private.can_review_griyo_reports() then
    raise exception 'Report review access required.' using errcode='42501';
  end if;
  select * into report from public.griyo_reports r where r.id=report_key for update;
  if not found then raise exception 'Report unavailable.' using errcode='P0002'; end if;
  if report.review_revision is distinct from expected_revision then
    raise exception 'Report has changed.' using errcode='G0002';
  end if;

  if review_action='start_review' and report.status='submitted' then
    next_status := 'in_review';
    note := null;
  elsif (report.status in ('submitted','in_review') and review_action in ('hide','dismiss','resolve'))
    or (report.status='resolved' and report.decision_action='hide' and review_action='restore') then
    if char_length(note) not between 1 and 1000 then
      raise exception 'A decision reason is required.' using errcode='22023';
    end if;
    next_status := case when review_action='dismiss' then 'dismissed' else 'resolved' end;
  else
    raise exception 'Decision is unavailable for this report.' using errcode='22023';
  end if;

  if review_action='hide' then
    case report.kind
      when 'property' then update public.property_listings set status='paused' where id=report.target_id and status='active';
      when 'looking_for' then update public.looking_for_requests set status='closed' where id=report.target_id and status='active';
      when 'service' then update public.service_listings set active=false where id=report.target_id and active;
      when 'service_provider' then update public.service_provider_profiles set published=false where id=report.target_id and published;
      else raise exception 'This kind of report cannot hide content.' using errcode='22023';
    end case;
    get diagnostics changed = row_count;
    if changed=0 then raise exception 'Content is already unavailable.' using errcode='G0003'; end if;
    insert into private.griyo_moderation_holds(kind,target_id,report_id)
    values(report.kind,report.target_id,report.id);
  elsif review_action='restore' then
    delete from private.griyo_moderation_holds h
      where h.kind=report.kind and h.target_id=report.target_id and h.report_id=report.id;
    if not found then raise exception 'Moderation hold is unavailable.' using errcode='G0003'; end if;
    case report.kind
      when 'property' then update public.property_listings set status='active' where id=report.target_id and status='paused' and moderation_status='approved';
      when 'looking_for' then update public.looking_for_requests set status='active' where id=report.target_id and status='closed';
      when 'service' then update public.service_listings set active=true where id=report.target_id and not active;
      when 'service_provider' then update public.service_provider_profiles set published=true where id=report.target_id and not published and verification_status='approved';
      else raise exception 'This kind of report cannot restore content.' using errcode='22023';
    end case;
  end if;

  update public.griyo_reports r
  set status=next_status,
      review_revision=r.review_revision+1,
      decision_action=case when review_action='start_review' then null else review_action end,
      decision_note=note,
      decided_at=case when review_action='start_review' then null else clock_timestamp() end
  where r.id=report.id returning r.* into report;

  insert into private.griyo_report_decisions(report_id,revision,moderator_id,action,public_note)
  values(report.id,report.review_revision,auth.uid(),review_action,note);
  return to_jsonb(report);
end;
$$;
revoke execute on function private.griyo_console_candidate(),private.griyo_console_mfa(),public.griyo_console_candidate(),
  private.griyo_account_allowed(),public.griyo_account_allowed(),
  private.submit_griyo_provider_document(text),public.submit_griyo_provider_document(text),
  private.griyo_admin_read(text,text,text,integer),public.griyo_admin_read(text,text,text,integer),
  private.griyo_admin_write(text,text,jsonb),public.griyo_admin_write(text,text,jsonb),
  private.can_read_griyo_announcement(uuid) from public,anon,authenticated;
grant execute on function private.griyo_console_candidate(),public.griyo_console_candidate(),
  private.griyo_account_allowed(),public.griyo_account_allowed(),
  private.submit_griyo_provider_document(text),public.submit_griyo_provider_document(text),
  private.griyo_admin_read(text,text,text,integer),public.griyo_admin_read(text,text,text,integer),
  private.griyo_admin_write(text,text,jsonb),public.griyo_admin_write(text,text,jsonb),
  private.can_read_griyo_announcement(uuid) to authenticated;

commit;
