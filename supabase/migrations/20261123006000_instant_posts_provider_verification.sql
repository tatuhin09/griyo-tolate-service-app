begin;

alter table public.property_listings alter column moderation_status set default 'approved';

drop policy property_owner_insert on public.property_listings;
create policy property_owner_insert on public.property_listings for insert to authenticated
with check(owner_profile_id=(select private.current_profile_id()) and status='active' and moderation_status='approved'
  and not is_featured and not is_verified and save_count=0 and view_count=0
  and firebase_document_id is null and relisted_from is null);

create or replace function private.griyo_check_property_review() returns trigger
language plpgsql set search_path='' as $$
begin
  if new.status='active' and (new.moderation_status<>'approved' or exists (
    select 1 from public.property_listings source
    where source.id=new.relisted_from and source.moderation_status='rejected'
  )) then
    raise exception 'This post is restricted by moderation.' using errcode='G0001';
  end if;
  return new;
end;
$$;

-- Release the retired approval queue while respecting explicit removals and owner lifecycle states.
update public.property_listings p
set moderation_status='approved',
    status=case when p.status='paused' and not exists (
      select 1 from private.griyo_moderation_holds h
      where h.kind='property' and h.target_id in (p.id,p.relisted_from)
    ) and not exists (
      select 1 from public.property_listings src where src.id=p.relisted_from and src.moderation_status='rejected'
    ) then 'active' else p.status end
where p.moderation_status='pending';

drop function public.resubmit_griyo_property(uuid);
drop function private.resubmit_griyo_property(uuid);

-- Only a completed document review grants provider privileges.
update public.service_provider_profiles
set published=false,verification_status='pending',verification_note=null
where verification_status='approved' and not document_verified;

create or replace function private.griyo_check_provider_review() returns trigger
language plpgsql set search_path='' as $$
begin
  if new.published and (new.verification_status<>'approved' or not new.document_verified) then
    raise exception 'Provider identity verification is required.' using errcode='G0004';
  end if;
  return new;
end;
$$;

create function private.griyo_check_verified_service_provider() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if (tg_op='INSERT' or new.active) and not exists (
    select 1 from public.service_provider_profiles p
    where p.id=new.provider_id and p.verification_status='approved' and p.document_verified
    for share
  ) then
    raise exception 'Provider identity verification is required.' using errcode='G0004';
  end if;
  return new;
end;
$$;
create trigger griyo_service_provider_verified
before insert or update of active on public.service_listings
for each row execute function private.griyo_check_verified_service_provider();
revoke execute on function private.griyo_check_verified_service_provider() from public,anon,authenticated;

create or replace function private.griyo_admin_write(operation text, item text, data jsonb)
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
        published=next_state='approved' and not exists (
          select 1 from private.griyo_moderation_holds h
          where h.kind='service_provider' and h.target_id=p.id
        )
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
      where p.id=entity and (next_state='rejected' or p.moderation_status='rejected');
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
      when 'service' then update public.service_listings l set active=true
        where l.id=report.target_id and not l.active and exists(
          select 1 from public.service_provider_profiles p where p.id=l.provider_id
            and p.verification_status='approved' and p.document_verified
        );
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
do $$
declare relation text;
begin
  foreach relation in array array['property_listings','service_provider_profiles'] loop
    if not exists(select 1 from pg_publication_tables p where p.pubname='supabase_realtime'
      and p.schemaname='public' and p.tablename=relation) then
      execute format('alter publication supabase_realtime add table public.%I',relation);
    end if;
  end loop;
end;
$$;

commit;
