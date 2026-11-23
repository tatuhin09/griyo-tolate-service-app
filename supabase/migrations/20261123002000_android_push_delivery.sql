begin;

create extension if not exists pg_cron;
create extension if not exists pg_net;

create table private.android_push_devices (
  installation uuid primary key,
  profile_id uuid not null references public.profiles on delete cascade,
  token text not null unique check (length(token) between 30 and 4096),
  language text not null check (language in ('bn','en')),
  updated_at timestamptz not null default now()
);
create index android_push_devices_profile_idx on private.android_push_devices(profile_id);
create table private.android_push_jobs (
  id bigint generated always as identity primary key,
  installation uuid not null references private.android_push_devices on delete cascade,
  recipient uuid not null,
  source text not null check(source in ('chat','service','rental')),
  event text not null,
  alert_id uuid not null,
  created_at timestamptz not null default now(),
  next_attempt timestamptz not null default now(),
  attempts smallint not null default 0,
  lease uuid,
  unique(installation,source,alert_id)
);
create index android_push_jobs_pending_idx on private.android_push_jobs(next_attempt,id);
create index android_push_jobs_installation_idx on private.android_push_jobs(installation);
revoke all on private.android_push_devices, private.android_push_jobs from public, anon, authenticated;

create function private.register_android_push(device uuid, fcm_token text, locale text)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid := private.service_actor();
begin
  if device is null or fcm_token is null or length(fcm_token) not between 30 and 4096 then
    raise exception 'Invalid device details.' using errcode='22023';
  end if;
  -- Serialize token transfers between installations, including reinstall and account changes.
  perform pg_advisory_xact_lock(810734, 2);
  delete from private.android_push_devices
    where (token=fcm_token and installation<>device)
       or (installation=device and profile_id<>actor);
  insert into private.android_push_devices(installation,profile_id,token,language)
  values(device,actor,fcm_token,case when locale='en' then 'en' else 'bn' end)
  on conflict(installation) do update set token=excluded.token,language=excluded.language,updated_at=now();
end;
$$;

create function private.unregister_android_push(device uuid)
returns void language sql security definer set search_path='' as $$
  delete from private.android_push_devices where installation=device and profile_id=private.service_actor();
$$;

create function public.register_android_push(device uuid, fcm_token text, locale text)
returns void language sql set search_path='' as $$
  select private.register_android_push(device,fcm_token,locale);
$$;
create function public.unregister_android_push(device uuid)
returns void language sql set search_path='' as $$
  select private.unregister_android_push(device);
$$;

create function private.enqueue_android_push() returns trigger
language plpgsql security definer set search_path='' as $$
declare target uuid; alert_source text; alert_event text;
begin
  if tg_table_name='chat_messages' then
    target := new.recipient_id; alert_source := 'chat'; alert_event := 'chat_message';
  else
    if new.read_at is not null then return new; end if;
    if tg_op='UPDATE' and new.created_at is not distinct from old.created_at then return new; end if;
    if tg_table_name='rental_match_alerts' then
      if new.retired_at is not null then return new; end if;
      alert_source := 'rental';
    else
      alert_source := 'service';
    end if;
    target := new.recipient_profile_id; alert_event := new.kind;
  end if;
  insert into private.android_push_jobs(installation,recipient,source,event,alert_id)
  select installation,target,alert_source,alert_event,new.id from private.android_push_devices
  where profile_id=target and updated_at>now()-interval '60 days'
  on conflict(installation,source,alert_id) do update set
    event=excluded.event,created_at=now(),next_attempt=now(),attempts=0,lease=null;
  return new;
end;
$$;

create trigger android_push_chat after insert on public.chat_messages
for each row execute function private.enqueue_android_push();
create trigger android_push_service after insert or update of created_at on public.service_alerts
for each row execute function private.enqueue_android_push();
create trigger android_push_rental after insert or update of created_at on public.rental_match_alerts
for each row execute function private.enqueue_android_push();

create function public.claim_android_pushes()
returns table(job_id bigint, claim uuid, token text, language text, recipient uuid, source text, event text, alert_id uuid)
language plpgsql security definer set search_path='' as $$
begin
  delete from private.android_push_jobs j where j.next_attempt<=now() and
    (j.attempts>=6 or j.created_at<now()-interval '1 day'
      or not case j.source
        when 'chat' then exists(select 1 from public.chat_messages m where m.id=j.alert_id and m.read_at is null)
        when 'service' then exists(select 1 from public.service_alerts a where a.id=j.alert_id and a.read_at is null)
        else exists(select 1 from public.rental_match_alerts a where a.id=j.alert_id and a.read_at is null and a.retired_at is null)
      end);

  return query
    with candidates as (
      select j.id from private.android_push_jobs j
      where j.next_attempt<=now()
      order by j.next_attempt,j.id limit 30 for update skip locked
    ), leased as (
      update private.android_push_jobs j
      set attempts=j.attempts+1,next_attempt=now()+interval '2 minutes',lease=gen_random_uuid()
      from candidates c where j.id=c.id returning j.*
    )
    select j.id,j.lease,d.token,d.language,j.recipient,j.source,j.event,j.alert_id
    from leased j join private.android_push_devices d
    on d.installation=j.installation and d.profile_id=j.recipient;
end;
$$;

create function public.finish_android_push(job bigint, claim uuid, sent_token text, result text)
returns void language plpgsql security definer set search_path='' as $$
declare device uuid;
begin
  if result='retry' then
    update private.android_push_jobs j
      set lease=null,next_attempt=now()+make_interval(mins=>least(30,1 << j.attempts))
      where j.id=job and j.lease=claim;
  elsif result in ('sent','discard','unregistered') then
    delete from private.android_push_jobs j where j.id=job and j.lease=claim
      returning j.installation into device;
    if result='unregistered' and device is not null then
      delete from private.android_push_devices d where d.installation=device and d.token=sent_token;
    end if;
  end if;
end;
$$;

create function private.dispatch_android_pushes() returns void
language plpgsql security definer set search_path='' as $$
declare endpoint text; worker_key text;
begin
  if not exists(select 1 from private.android_push_jobs j where j.next_attempt<=now()) then return; end if;
  select decrypted_secret into endpoint from vault.decrypted_secrets where name='griyo_android_push_url';
  select decrypted_secret into worker_key from vault.decrypted_secrets where name='griyo_android_push_worker_key';
  if endpoint is null or worker_key is null then return; end if;
  perform net.http_post(url=>endpoint,headers=>jsonb_build_object(
    'content-type','application/json','x-griyo-worker',worker_key
  ),body=>'{}'::jsonb,timeout_milliseconds=>60000);
end;
$$;

revoke execute on function private.register_android_push(uuid,text,text), private.unregister_android_push(uuid),
  public.register_android_push(uuid,text,text), public.unregister_android_push(uuid), private.enqueue_android_push(),
  private.dispatch_android_pushes(), public.claim_android_pushes(), public.finish_android_push(bigint,uuid,text,text)
from public,anon,authenticated;
grant execute on function private.register_android_push(uuid,text,text),private.unregister_android_push(uuid),
  public.register_android_push(uuid,text,text),public.unregister_android_push(uuid) to authenticated;
grant execute on function public.claim_android_pushes(),public.finish_android_push(bigint,uuid,text,text) to service_role;
select cron.schedule('griyo-android-push','* * * * *','select private.dispatch_android_pushes()');
commit;
