begin;

alter table public.looking_for_requests add column chat_enabled boolean not null default false;
alter table public.looking_for_requests
  alter column contact_phone drop not null,
  add constraint looking_for_contact_available check (contact_phone is not null or chat_enabled);
grant insert(chat_enabled) on public.looking_for_requests to authenticated;

create table public.chat_threads (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('booking', 'property', 'looking_for')),
  source_id uuid not null,
  starter_id uuid not null references public.profiles on delete cascade,
  other_id uuid not null references public.profiles on delete cascade,
  title text not null,
  last_message text,
  updated_at timestamptz not null default now(),
  starter_unread integer not null default 0 check (starter_unread >= 0),
  other_unread integer not null default 0 check (other_unread >= 0),
  check (starter_id <> other_id),
  unique (kind, source_id, starter_id, other_id)
);
create index chat_threads_starter_idx on public.chat_threads(starter_id, updated_at desc);
create index chat_threads_other_idx on public.chat_threads(other_id, updated_at desc);

create table public.chat_messages (
  id uuid primary key,
  sequence bigint generated always as identity unique,
  thread_id uuid not null references public.chat_threads on delete cascade,
  sender_id uuid not null,
  recipient_id uuid not null,
  body text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default clock_timestamp(),
  read_at timestamptz,
  check (sender_id <> recipient_id)
);
create index chat_messages_thread_idx on public.chat_messages(thread_id, sequence desc);
create index chat_messages_unread_thread_idx on public.chat_messages(thread_id, recipient_id, sequence)
  where read_at is null;
create index chat_messages_recipient_idx on public.chat_messages(recipient_id, created_at desc);

alter table public.chat_threads enable row level security;
alter table public.chat_messages enable row level security;
revoke all on public.chat_threads, public.chat_messages from public, anon, authenticated;
grant select on public.chat_threads, public.chat_messages to authenticated;
create policy chat_thread_participants on public.chat_threads for select to authenticated
  using ((select private.current_profile_id()) in (starter_id, other_id));
create policy chat_message_participants on public.chat_messages for select to authenticated
  using ((select private.current_profile_id()) in (sender_id, recipient_id));

create function private.chat_source(chat_kind text, source uuid, actor uuid)
returns table(starter uuid, counterpart uuid, subject text)
language sql stable set search_path='' as $$
  select b.customer_id,b.provider_id,b.service_title from public.service_bookings b
  where chat_kind='booking' and b.id=source and actor in (b.customer_id,b.provider_id)
    and b.status in ('accepted','scheduled','in_progress','completion_pending','completed')
  union all
  select actor,p.owner_profile_id,p.title from public.property_listings p
  where chat_kind='property' and p.id=source and p.status='active' and p.owner_profile_id<>actor
    and case
      when jsonb_typeof(p.contact->'methods')='array' then exists (
        select 1 from jsonb_array_elements_text(p.contact->'methods') method
        where lower(btrim(method)) in ('griyo chat','chat','message'))
      else true end
  union all
  select actor,r.owner_profile_id,r.title from public.looking_for_requests r
  where chat_kind='looking_for' and r.id=source and r.status='active' and r.chat_enabled
    and r.owner_profile_id<>actor;
$$;

create function private.open_griyo_chat(chat_kind text, source uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid := private.service_actor(); thread uuid;
begin
  insert into public.chat_threads(kind,source_id,starter_id,other_id,title)
  select chat_kind,source,starter,counterpart,subject from private.chat_source(chat_kind,source,actor)
  on conflict(kind,source_id,starter_id,other_id) do update set title=excluded.title
  returning id into thread;
  if thread is null then raise exception 'Chat unavailable.' using errcode='42501'; end if;
  return thread;
end;
$$;

create function private.send_griyo_message(thread uuid, message_id uuid, message_text text)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid := private.service_actor(); conversation public.chat_threads%rowtype;
  recipient uuid; body_text text := btrim(message_text, E' \t\n\r');
begin
  select * into conversation from public.chat_threads t where t.id=thread
    and actor in (t.starter_id,t.other_id) for update;
  if not found then raise exception 'Chat unavailable.' using errcode='42501'; end if;
  if exists(select 1 from public.chat_messages m where m.id=message_id and m.thread_id=thread
    and m.sender_id=actor and m.body=body_text) then return; end if;
  if not exists(select 1 from private.chat_source(conversation.kind,conversation.source_id,conversation.starter_id) s
    where s.starter=conversation.starter_id and s.counterpart=conversation.other_id) then
    raise exception 'Chat is closed.' using errcode='42501';
  end if;
  recipient := case when actor=conversation.starter_id then conversation.other_id else conversation.starter_id end;
  insert into public.chat_messages(id,thread_id,sender_id,recipient_id,body)
  values(message_id,thread,actor,recipient,body_text);
  update public.chat_threads
  set last_message=body_text, updated_at=clock_timestamp(),
      starter_unread=starter_unread+(recipient=starter_id)::int,
      other_unread=other_unread+(recipient=other_id)::int
  where id=thread;
end;
$$;

create function private.read_griyo_messages(thread uuid, through_message uuid)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid := private.service_actor(); through_sequence bigint; newly_read integer;
begin
  perform 1 from public.chat_threads t where t.id=thread
    and actor in (t.starter_id,t.other_id) for update;
  if not found then raise exception 'Chat unavailable.' using errcode='42501'; end if;
  select m.sequence into through_sequence from public.chat_messages m
    where m.id=through_message and m.thread_id=thread and m.recipient_id=actor;
  if not found then return; end if;
  update public.chat_messages set read_at=clock_timestamp()
    where thread_id=thread and recipient_id=actor and sequence<=through_sequence and read_at is null;
  get diagnostics newly_read = row_count;
  if newly_read>0 then
    update public.chat_threads
    set starter_unread=starter_unread-case when starter_id=actor then newly_read else 0 end,
        other_unread=other_unread-case when other_id=actor then newly_read else 0 end
    where id=thread;
  end if;
end;
$$;

create function public.open_griyo_chat(chat_kind text, source uuid)
returns uuid language sql set search_path='' as $$
  select private.open_griyo_chat(chat_kind,source);
$$;
create function public.send_griyo_message(thread uuid, message_id uuid, message_text text)
returns void language sql set search_path='' as $$
  select private.send_griyo_message(thread,message_id,message_text);
$$;
create function public.read_griyo_messages(thread uuid, through_message uuid)
returns void language sql set search_path='' as $$
  select private.read_griyo_messages(thread,through_message);
$$;

create function public.griyo_inbox_counts()
returns jsonb language sql stable set search_path='' as $$
  with actor as (select private.current_profile_id() as id), notifications as (
    select read_at from public.rental_match_alerts,actor where recipient_profile_id=actor.id and retired_at is null
    union all
    select read_at from public.service_alerts,actor where recipient_profile_id=actor.id
  ), messages as (
    select read_at from public.chat_messages,actor where recipient_id=actor.id
  )
  select jsonb_build_object(
    'notifications', (select count(*) from notifications)+(select count(*) from messages),
    'unread_notifications', (select count(*) from notifications where read_at is null)
      +(select count(*) from messages where read_at is null),
    'messages', (select count(*) from messages),
    'unread_messages', (select count(*) from messages where read_at is null)
  );
$$;

revoke execute on function private.chat_source(text,uuid,uuid), private.open_griyo_chat(text,uuid),
  private.send_griyo_message(uuid,uuid,text),private.read_griyo_messages(uuid,uuid),
  public.open_griyo_chat(text,uuid),public.send_griyo_message(uuid,uuid,text),
  public.read_griyo_messages(uuid,uuid),public.griyo_inbox_counts() from public,anon,authenticated;
grant execute on function private.open_griyo_chat(text,uuid),private.send_griyo_message(uuid,uuid,text),
  private.read_griyo_messages(uuid,uuid),public.open_griyo_chat(text,uuid),
  public.send_griyo_message(uuid,uuid,text),public.read_griyo_messages(uuid,uuid),
  public.griyo_inbox_counts() to authenticated;

alter publication supabase_realtime add table public.chat_threads, public.chat_messages;
commit;
