begin;

-- Access is assigned to a confirmed Supabase account by the project owner.
create table private.griyo_report_admins (
  account_id uuid primary key references auth.users(id) on delete cascade,
  granted_at timestamptz not null default now()
);
alter table private.griyo_report_admins enable row level security;
revoke all on private.griyo_report_admins from public, anon, authenticated;

create function private.can_review_griyo_reports()
returns boolean language sql stable security definer set search_path='' as $$
  select coalesce((select private.is_griyo_supabase_jwt()),false)
    and coalesce(auth.jwt()->>'is_anonymous','false')<>'true'
    and exists (
      select 1 from private.griyo_report_admins a
      join auth.users u on u.id=a.account_id
      where a.account_id=(select auth.uid())
        and u.email_confirmed_at is not null and u.is_anonymous is not true
    );
$$;

create table public.griyo_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles on delete cascade,
  kind text not null check (kind in ('property','looking_for','service','service_provider','chat')),
  target_id uuid not null,
  message_id uuid,
  reason text not null check (reason in ('fraud','incorrect','spam','inappropriate','unavailable','other')),
  details text not null default '' check (length(details)<=1000),
  target_title text not null,
  status text not null default 'submitted' check (status in ('submitted','in_review','resolved','dismissed')),
  created_at timestamptz not null default clock_timestamp(),
  check (message_id is null or kind='chat'),
  unique nulls not distinct(reporter_id,kind,target_id,message_id)
);
create index griyo_reports_reporter_idx on public.griyo_reports(reporter_id,created_at desc,id desc);
create index griyo_reports_recent_idx on public.griyo_reports(created_at desc,id desc);
alter table public.griyo_reports enable row level security;
revoke all on public.griyo_reports from public, anon, authenticated;
grant select on public.griyo_reports to authenticated;
create policy griyo_report_summary_read on public.griyo_reports for select to authenticated
  using (reporter_id=(select private.current_profile_id()) or (select private.can_review_griyo_reports()));

create table private.griyo_report_evidence (
  report_id uuid primary key references public.griyo_reports on delete cascade,
  reported_profile_id uuid,
  snapshot jsonb not null
);
alter table private.griyo_report_evidence enable row level security;
revoke all on private.griyo_report_evidence from public, anon, authenticated;

create function private.submit_griyo_report(
  report_kind text, subject_id uuid, reason_code text, report_details text, selected_message uuid
) returns boolean language plpgsql security definer set search_path='' as $$
declare
  actor uuid := private.service_actor();
  reported uuid;
  report uuid;
  title text;
  snapshot jsonb;
  note text := btrim(coalesce(report_details,''), E' \n\r\t');
  selected_body text;
  selected_time timestamptz;
begin
  if not coalesce(private.is_griyo_supabase_jwt(),false) then
    raise exception 'Sign in with a Griyo account.' using errcode='42501';
  end if;
  if reason_code is null or reason_code not in ('fraud','incorrect','spam','inappropriate','unavailable','other')
      or (reason_code='unavailable' and report_kind in ('chat','service_provider'))
      or char_length(note)>1000 or (selected_message is not null and report_kind<>'chat')
      or ((reason_code='other' or (report_kind='chat' and selected_message is null)) and note='') then
    raise exception 'Invalid report details.' using errcode='22023';
  end if;

  -- A successful retry must remain idempotent even after the reported item closes.
  if exists(select 1 from public.griyo_reports r where r.reporter_id=actor and r.kind=report_kind
    and r.target_id=subject_id and r.message_id is not distinct from selected_message) then return true; end if;

  case report_kind
    when 'property' then
      select p.owner_profile_id,p.title,jsonb_build_object(
        'description',p.description,'area',p.display_address,'category',p.property_type,
        'rent',p.rent_amount,'rent_period',p.rent_period,
        'images',(select jsonb_agg(image) from (
          select image from jsonb_array_elements(
            case when jsonb_typeof(p.media->'imageUrls')='array' then p.media->'imageUrls' else '[]'::jsonb end
          ) as images(image) where jsonb_typeof(image)='string' limit 8
        ) chosen)
      ) into reported,title,snapshot
      from public.property_listings p where p.id=subject_id and p.status='active';
    when 'looking_for' then
      select r.owner_profile_id,r.title,jsonb_build_object(
        'description',r.description,'area',r.preferred_area,'category',r.property_type,
        'min_budget',r.min_budget,'max_budget',r.max_budget
      ) into reported,title,snapshot
      from public.looking_for_requests r where r.id=subject_id and r.status='active';
    when 'service' then
      select s.provider_id,s.title,jsonb_build_object(
        'description',s.description,'category',s.category,'area',p.service_area,'city',p.city
      ) into reported,title,snapshot
      from public.service_listings s join public.service_provider_profiles p on p.id=s.provider_id
      where s.id=subject_id and s.active and p.published;
    when 'service_provider' then
      select p.id,p.headline,jsonb_build_object(
        'description',p.bio,'area',p.service_area,'city',p.city
      ) into reported,title,snapshot
      from public.service_provider_profiles p where p.id=subject_id and p.published;
    when 'chat' then
      select case when t.starter_id=actor then t.other_id else t.starter_id end,t.title,
        jsonb_build_object('chat_kind',t.kind)
      into reported,title,snapshot
      from public.chat_threads t where t.id=subject_id and actor in (t.starter_id,t.other_id);

      if selected_message is not null and reported is not null then
        select m.body,m.created_at into selected_body,selected_time
        from public.chat_messages m where m.id=selected_message and m.thread_id=subject_id
          and m.sender_id=reported and m.recipient_id=actor;
        if not found then
          raise exception 'This message is unavailable.' using errcode='42501';
        end if;
        snapshot := snapshot || jsonb_build_object('message_text',selected_body,'message_time',selected_time);
      end if;
    else
      raise exception 'Unsupported report target.' using errcode='22023';
  end case;

  if reported is null or reported=actor then
    raise exception 'This content cannot be reported.' using errcode='42501';
  end if;

  insert into public.griyo_reports(reporter_id,kind,target_id,message_id,reason,details,target_title)
  values(actor,report_kind,subject_id,selected_message,reason_code,note,title)
  on conflict(reporter_id,kind,target_id,message_id) do nothing returning id into report;
  if report is null then return true; end if;

  insert into private.griyo_report_evidence(report_id,reported_profile_id,snapshot)
  values(report,reported,jsonb_strip_nulls(snapshot));
  return false;
end;
$$;

create function private.inspect_griyo_report(report_key uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
  if not private.can_review_griyo_reports() then
    raise exception 'Report review access required.' using errcode='42501';
  end if;
  select e.snapshot || jsonb_build_object(
    'reported_name',reported.display_name,
    'reporter_name',reporter.display_name,
    'reported_profile_id',e.reported_profile_id
  ) into result
  from private.griyo_report_evidence e
  join public.griyo_reports r on r.id=e.report_id
  left join public.profiles reported on reported.id=e.reported_profile_id
  left join public.profiles reporter on reporter.id=r.reporter_id
  where e.report_id=report_key;
  return result;
end;
$$;

create function public.can_review_griyo_reports()
returns boolean language sql stable set search_path='' as $$
  select private.can_review_griyo_reports();
$$;
create function public.submit_griyo_report(
  report_kind text, subject_id uuid, reason_code text, report_details text, selected_message uuid default null
) returns boolean language sql set search_path='' as $$
  select private.submit_griyo_report(report_kind,subject_id,reason_code,report_details,selected_message);
$$;
create function public.inspect_griyo_report(report_key uuid)
returns jsonb language sql stable set search_path='' as $$
  select private.inspect_griyo_report(report_key);
$$;

revoke execute on function private.can_review_griyo_reports(),private.submit_griyo_report(text,uuid,text,text,uuid),
  private.inspect_griyo_report(uuid),public.can_review_griyo_reports(),public.submit_griyo_report(text,uuid,text,text,uuid),
  public.inspect_griyo_report(uuid) from public, anon, authenticated;
grant execute on function private.can_review_griyo_reports(),private.submit_griyo_report(text,uuid,text,text,uuid),
  private.inspect_griyo_report(uuid),public.can_review_griyo_reports(),public.submit_griyo_report(text,uuid,text,text,uuid),
  public.inspect_griyo_report(uuid) to authenticated;

commit;
