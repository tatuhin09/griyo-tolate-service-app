begin;

-- Preserve the existing API while keeping privileged implementations out of
-- the Data API schema. Each implementation already validates the caller.
alter function public.bootstrap_my_profile(text, text) set schema private;
alter function public.record_property_view(uuid) set schema private;

revoke execute on function private.bootstrap_my_profile(text, text) from public, anon;
revoke execute on function private.record_property_view(uuid) from public, anon;
grant execute on function private.bootstrap_my_profile(text, text) to authenticated;
grant execute on function private.record_property_view(uuid) to authenticated, service_role;

create function public.bootstrap_my_profile(
  requested_display_name text default 'Griyo User',
  requested_photo_url text default null
)
returns uuid
language sql
security invoker
set search_path = ''
as $$
  select private.bootstrap_my_profile(requested_display_name, requested_photo_url);
$$;

create function public.record_property_view(target_property_id uuid)
returns bigint
language sql
security invoker
set search_path = ''
as $$
  select private.record_property_view(target_property_id);
$$;

revoke execute on function public.bootstrap_my_profile(text, text) from public, anon;
revoke execute on function public.record_property_view(uuid) from public, anon;
grant execute on function public.bootstrap_my_profile(text, text) to authenticated;
grant execute on function public.record_property_view(uuid) to authenticated, service_role;

commit;
