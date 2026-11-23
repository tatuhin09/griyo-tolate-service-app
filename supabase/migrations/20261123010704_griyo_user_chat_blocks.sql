begin;

create table private.griyo_chat_blocks (
  blocker_id uuid not null references public.profiles on delete cascade,
  blocked_id uuid not null references public.profiles on delete cascade,
  created_at timestamptz not null default clock_timestamp(),
  primary key(blocker_id,blocked_id),
  check(blocker_id<>blocked_id)
);
alter table private.griyo_chat_blocks enable row level security;
revoke all on private.griyo_chat_blocks from public,anon,authenticated;
create index griyo_chat_blocks_recent on private.griyo_chat_blocks(blocker_id,created_at desc,blocked_id);

create function private.griyo_chat_pair_blocked(first_profile uuid, second_profile uuid)
returns boolean language sql stable set search_path='' as $$
  select exists (
    select 1 from private.griyo_chat_blocks b
    where (b.blocker_id,b.blocked_id) in ((first_profile,second_profile),(second_profile,first_profile))
  );
$$;

-- Use the same pair lock in chat creation, sending, and block changes.
create function private.lock_griyo_chat_pair(first_profile uuid, second_profile uuid)
returns void language sql set search_path='' as $$
  select pg_advisory_xact_lock(hashtextextended(
    'griyo-chat:'||least(first_profile,second_profile)::text||':'||greatest(first_profile,second_profile)::text,0));
$$;

create function private.block_griyo_chat_contact(thread uuid)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.service_actor(); peer uuid;
begin
  select case when t.starter_id=actor then t.other_id else t.starter_id end into peer
  from public.chat_threads t where t.id=thread and actor in (t.starter_id,t.other_id);
  if not found then raise exception 'Chat unavailable.' using errcode='42501'; end if;
  perform private.lock_griyo_chat_pair(actor,peer);
  insert into private.griyo_chat_blocks(blocker_id,blocked_id) values(actor,peer) on conflict do nothing;
  delete from private.android_push_jobs j using public.chat_messages m
  where j.source='chat' and j.alert_id=m.id
    and j.installation in (select d.installation from private.android_push_devices d where d.profile_id in (actor,peer))
    and (m.sender_id,m.recipient_id) in ((actor,peer),(peer,actor));
end;
$$;

create function private.unblock_griyo_chat_contact(profile_key uuid)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.service_actor();
begin
  if profile_key is null or profile_key=actor then
    raise exception 'Invalid contact.' using errcode='22023';
  end if;
  perform private.lock_griyo_chat_pair(actor,profile_key);
  delete from private.griyo_chat_blocks b where b.blocker_id=actor and b.blocked_id=profile_key;
end;
$$;

create function private.griyo_chat_access(thread uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=private.service_actor(); conversation public.chat_threads%rowtype; peer uuid;
begin
  select * into conversation from public.chat_threads t where t.id=thread
    and actor in (t.starter_id,t.other_id);
  if not found then raise exception 'Chat unavailable.' using errcode='42501'; end if;
  peer:=case when conversation.starter_id=actor then conversation.other_id else conversation.starter_id end;
  return jsonb_build_object(
    'blocked_by_me',exists(select 1 from private.griyo_chat_blocks b where b.blocker_id=actor and b.blocked_id=peer),
    'can_send',not private.griyo_chat_pair_blocked(actor,peer) and exists(
      select 1 from private.chat_source(conversation.kind,conversation.source_id,conversation.starter_id) s
      where s.starter=conversation.starter_id and s.counterpart=conversation.other_id
    )
  );
end;
$$;

create function private.griyo_blocked_chat_contacts(page_offset integer)
returns jsonb language sql stable security definer set search_path='' as $$
  select coalesce(jsonb_agg(to_jsonb(contacts)),'[]'::jsonb) from (
    select b.blocked_id,p.display_name,b.created_at
    from private.griyo_chat_blocks b join public.profiles p on p.id=b.blocked_id
    where b.blocker_id=(select private.service_actor())
    order by b.created_at desc,b.blocked_id
    limit 40 offset greatest(0,coalesce(page_offset,0))
  ) contacts;
$$;

create or replace function private.open_griyo_chat(chat_kind text, source uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.service_actor(); destination record; thread uuid;
begin
  select * into destination from private.chat_source(chat_kind,source,actor);
  if not found then raise exception 'Chat unavailable.' using errcode='42501'; end if;
  perform private.lock_griyo_chat_pair(destination.starter,destination.counterpart);
  if private.griyo_chat_pair_blocked(destination.starter,destination.counterpart) then
    raise exception 'Chat unavailable.' using errcode='G0005';
  end if;

  insert into public.chat_threads(kind,source_id,starter_id,other_id,title)
  select chat_kind,source,s.starter,s.counterpart,s.subject
  from private.chat_source(chat_kind,source,actor) s
  where s.starter=destination.starter and s.counterpart=destination.counterpart
  on conflict(kind,source_id,starter_id,other_id) do update set title=excluded.title
  returning id into thread;
  if thread is null then raise exception 'Chat unavailable.' using errcode='42501'; end if;
  return thread;
end;
$$;

create or replace function private.send_griyo_message(thread uuid, message_id uuid, message_text text)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.service_actor(); conversation public.chat_threads%rowtype;
  recipient uuid; body_text text:=btrim(message_text,E' \t\n\r');
begin
  select * into conversation from public.chat_threads t where t.id=thread
    and actor in (t.starter_id,t.other_id);
  if not found then raise exception 'Chat unavailable.' using errcode='42501'; end if;
  perform private.lock_griyo_chat_pair(conversation.starter_id,conversation.other_id);

  perform 1 from public.chat_threads t where t.id=thread for update;
  if not found then raise exception 'Chat unavailable.' using errcode='42501'; end if;
  if exists(select 1 from public.chat_messages m where m.id=message_id and m.thread_id=thread
    and m.sender_id=actor and m.body=body_text) then return; end if;
  if private.griyo_chat_pair_blocked(conversation.starter_id,conversation.other_id) then
    raise exception 'Chat unavailable.' using errcode='G0005';
  end if;
  if not exists(select 1 from private.chat_source(conversation.kind,conversation.source_id,conversation.starter_id) s
    where s.starter=conversation.starter_id and s.counterpart=conversation.other_id) then
    raise exception 'Chat is closed.' using errcode='42501';
  end if;
  recipient:=case when actor=conversation.starter_id then conversation.other_id else conversation.starter_id end;
  insert into public.chat_messages(id,thread_id,sender_id,recipient_id,body)
  values(message_id,thread,actor,recipient,body_text);
  update public.chat_threads
  set last_message=body_text,updated_at=clock_timestamp(),
      starter_unread=starter_unread+(recipient=starter_id)::int,
      other_unread=other_unread+(recipient=other_id)::int
  where id=thread;
end;
$$;

create function public.block_griyo_chat_contact(thread uuid)
returns void language sql set search_path='' as $$
  select private.block_griyo_chat_contact(thread);
$$;
create function public.unblock_griyo_chat_contact(profile_key uuid)
returns void language sql set search_path='' as $$
  select private.unblock_griyo_chat_contact(profile_key);
$$;
create function public.griyo_chat_access(thread uuid)
returns jsonb language sql stable set search_path='' as $$
  select private.griyo_chat_access(thread);
$$;
create function public.griyo_blocked_chat_contacts(page_offset integer default 0)
returns jsonb language sql stable set search_path='' as $$
  select private.griyo_blocked_chat_contacts(page_offset);
$$;

revoke execute on function private.griyo_chat_pair_blocked(uuid,uuid),private.lock_griyo_chat_pair(uuid,uuid),
  private.block_griyo_chat_contact(uuid),private.unblock_griyo_chat_contact(uuid),
  private.griyo_chat_access(uuid),private.griyo_blocked_chat_contacts(integer),
  public.block_griyo_chat_contact(uuid),public.unblock_griyo_chat_contact(uuid),
  public.griyo_chat_access(uuid),public.griyo_blocked_chat_contacts(integer) from public,anon,authenticated;
grant execute on function private.block_griyo_chat_contact(uuid),private.unblock_griyo_chat_contact(uuid),
  private.griyo_chat_access(uuid),private.griyo_blocked_chat_contacts(integer),
  public.block_griyo_chat_contact(uuid),public.unblock_griyo_chat_contact(uuid),
  public.griyo_chat_access(uuid),public.griyo_blocked_chat_contacts(integer) to authenticated;

commit;
