begin;

create table private.pending_griyo_report_admins (
  email text primary key check(email=lower(btrim(email)) and position('@' in email)>1),
  reserved_at timestamptz not null default now()
);
alter table private.pending_griyo_report_admins enable row level security;
revoke all on private.pending_griyo_report_admins from public,anon,authenticated;

create function private.activate_griyo_report_admin()
returns boolean language plpgsql security definer set search_path='' as $$
declare account uuid := auth.uid(); confirmed_email text;
begin
  if private.can_review_griyo_reports() then return true; end if;
  if not coalesce(private.is_griyo_supabase_jwt(),false)
    or coalesce(auth.jwt()->>'is_anonymous','false')='true' then return false; end if;
  select lower(u.email) into confirmed_email from auth.users u
    where u.id=account and u.is_anonymous is not true
      and u.confirmation_sent_at is not null and u.email_confirmed_at>=u.confirmation_sent_at;
  if confirmed_email is null then return false; end if;

  delete from private.pending_griyo_report_admins a where a.email=confirmed_email;
  if found then
    insert into private.griyo_report_admins(account_id) values(account) on conflict do nothing;
    return true;
  end if;
  return private.can_review_griyo_reports();
end;
$$;
create function public.activate_griyo_report_admin()
returns boolean language sql set search_path='' as $$
  select private.activate_griyo_report_admin();
$$;

alter table public.griyo_reports
  add column review_revision integer not null default 0,
  add column decision_action text check(decision_action in ('hide','restore','dismiss','resolve')),
  add column decision_note text check(length(decision_note) between 1 and 1000),
  add column decided_at timestamptz;
create index griyo_reports_status_recent_idx on public.griyo_reports(status,created_at desc,id desc);

create table private.griyo_moderation_holds (
  kind text not null check(kind in ('property','looking_for','service','service_provider')),
  target_id uuid not null,
  report_id uuid references public.griyo_reports on delete set null,
  hidden_at timestamptz not null default now(),
  primary key(kind,target_id)
);
create index griyo_moderation_holds_report_idx on private.griyo_moderation_holds(report_id);

create table private.griyo_report_decisions (
  report_id uuid not null references public.griyo_reports on delete cascade,
  revision integer not null,
  moderator_id uuid references auth.users(id) on delete set null,
  action text not null check(action in ('start_review','hide','restore','dismiss','resolve')),
  public_note text,
  created_at timestamptz not null default now(),
  primary key(report_id,revision)
);
alter table private.griyo_moderation_holds enable row level security;
alter table private.griyo_report_decisions enable row level security;
revoke all on private.griyo_moderation_holds,private.griyo_report_decisions from public,anon,authenticated;

create function private.enforce_griyo_moderation_hold() returns trigger
language plpgsql security definer set search_path='' as $$
declare content_kind text; publishing boolean; prior_listing uuid;
begin
  case tg_table_name
    when 'property_listings' then
      content_kind := 'property'; publishing := new.status='active'; prior_listing := new.relisted_from;
    when 'looking_for_requests' then
      content_kind := 'looking_for'; publishing := new.status='active';
    when 'service_listings' then
      content_kind := 'service'; publishing := new.active;
    when 'service_provider_profiles' then
      content_kind := 'service_provider'; publishing := new.published;
  end case;
  if publishing and exists(select 1 from private.griyo_moderation_holds h
    where h.kind=content_kind and (h.target_id=new.id or h.target_id=prior_listing)) then
    raise exception 'This content is hidden by moderation.' using errcode='G0001';
  end if;
  return new;
end;
$$;
create trigger griyo_hold_property
before insert or update of status on public.property_listings
for each row execute function private.enforce_griyo_moderation_hold();
create trigger griyo_hold_looking_for
before update of status on public.looking_for_requests
for each row execute function private.enforce_griyo_moderation_hold();
create trigger griyo_hold_service
before update of active on public.service_listings
for each row execute function private.enforce_griyo_moderation_hold();
create trigger griyo_hold_provider
before update of published on public.service_provider_profiles
for each row execute function private.enforce_griyo_moderation_hold();

create function private.decide_griyo_report(report_key uuid, expected_revision integer, review_action text, public_note text)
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
      when 'property' then update public.property_listings set status='active' where id=report.target_id and status='paused';
      when 'looking_for' then update public.looking_for_requests set status='active' where id=report.target_id and status='closed';
      when 'service' then update public.service_listings set active=true where id=report.target_id and not active;
      when 'service_provider' then update public.service_provider_profiles set published=true where id=report.target_id and not published;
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
create function public.decide_griyo_report(report_key uuid, expected_revision integer, review_action text, public_note text default null)
returns jsonb language sql set search_path='' as $$
  select private.decide_griyo_report(report_key,expected_revision,review_action,public_note);
$$;

revoke execute on function private.activate_griyo_report_admin(),public.activate_griyo_report_admin(),
  private.decide_griyo_report(uuid,integer,text,text),public.decide_griyo_report(uuid,integer,text,text),
  private.enforce_griyo_moderation_hold() from public,anon,authenticated;
grant execute on function private.activate_griyo_report_admin(),public.activate_griyo_report_admin(),
  private.decide_griyo_report(uuid,integer,text,text),public.decide_griyo_report(uuid,integer,text,text) to authenticated;

alter publication supabase_realtime add table public.griyo_reports;
commit;
