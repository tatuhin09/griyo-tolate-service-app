begin;
create table public.service_alerts (
 id uuid primary key default gen_random_uuid(),
 recipient_profile_id uuid not null references public.profiles on delete cascade,
 booking_id uuid references public.service_bookings on delete cascade,
 offer_id uuid references public.service_offers on delete cascade,
 need_id uuid references public.service_needs on delete cascade,
 kind text not null,
 subject text not null,
 created_at timestamptz not null default now(),
 read_at timestamptz,
 check ((booking_id is not null and offer_id is null and need_id is null)
     or (booking_id is null and offer_id is not null and need_id is not null)),
 unique(booking_id,kind), unique(offer_id)
);
create index service_alerts_recipient_idx on public.service_alerts(recipient_profile_id,created_at desc);
alter table public.service_alerts enable row level security;
revoke all on public.service_alerts from public,anon,authenticated;
grant select,update(read_at) on public.service_alerts to authenticated;
create policy service_alert_read on public.service_alerts for select to authenticated
 using(recipient_profile_id=(select private.current_profile_id()));
create policy service_alert_mark on public.service_alerts for update to authenticated
 using(recipient_profile_id=(select private.current_profile_id()))
 with check(recipient_profile_id=(select private.current_profile_id()));

create function private.notify_service_booking() returns trigger
language plpgsql security definer set search_path='' as $$
declare recipient uuid; event text;
begin
 if tg_op='UPDATE' and new.status=old.status then return new; end if;
 event := case when tg_op='INSERT' and new.need_id is not null then 'selected' else new.status end;
 recipient := case
   when event in ('pending','selected','completed') then new.provider_id
   when event='cancelled' and private.current_profile_id()=new.customer_id then new.provider_id
   else new.customer_id end;
 insert into public.service_alerts(recipient_profile_id,booking_id,kind,subject)
 values(recipient,new.id,event,new.service_title) on conflict(booking_id,kind) do nothing;
 return new;
end;
$$;
create trigger service_booking_alert after insert or update of status on public.service_bookings
for each row execute function private.notify_service_booking();

create function private.notify_service_offer() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.status <> 'active' then return new; end if;
 if tg_op='UPDATE' and (old.message,old.listing_id) is not distinct from (new.message,new.listing_id) then return new; end if;
 insert into public.service_alerts(recipient_profile_id,offer_id,need_id,kind,subject)
 select customer_id,new.id,id,'reply',title from public.service_needs where id=new.need_id
 on conflict(offer_id) do update set read_at=null, created_at=now(), kind='reply_updated';
 return new;
end;
$$;
create trigger service_offer_alert after insert or update on public.service_offers
for each row execute function private.notify_service_offer();
revoke all on function private.notify_service_booking(),private.notify_service_offer() from public,anon,authenticated;
alter publication supabase_realtime add table public.service_alerts;
commit;
