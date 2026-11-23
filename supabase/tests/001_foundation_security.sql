-- Run after migrations against a disposable local Supabase database:
--   psql "$LOCAL_DB_URL" -v ON_ERROR_STOP=1 -f supabase/tests/001_foundation_security.sql
-- The transaction rolls back all fixtures. Requires pgTAP (included locally by Supabase).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(29);

select ok(exists(select 1 from pg_extension where extname='postgis'), 'PostGIS is installed');
select has_table('private', 'accounts', 'private accounts exist');
select has_table('private', 'firebase_identities', 'Firebase mapping is private');
select has_table('public', 'profiles', 'profiles exist');
select has_table('public', 'buildings', 'buildings exist');
select has_table('public', 'property_units', 'property units exist');
select has_table('public', 'provider_locations', 'provider locations exist');
select is((select bool_and(not public) from storage.buckets where id in ('avatars','property-images','provider-images','verification-documents')), true, 'all Griyo buckets are private');
select is((select count(*) from storage.buckets where file_size_limit is not null and allowed_mime_types is not null and id in ('avatars','property-images','provider-images','verification-documents')), 4::bigint, 'every bucket has size and MIME restrictions');

insert into auth.users (instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at,raw_user_meta_data)
values
 ('00000000-0000-0000-0000-000000000000','10000000-0000-0000-0000-000000000001','authenticated','authenticated','owner@example.test','',now(),now(),now(),null),
 ('00000000-0000-0000-0000-000000000000','20000000-0000-0000-0000-000000000002','authenticated','authenticated','other@example.test','',now(),now(),now(),null),
 ('00000000-0000-0000-0000-000000000000','30000000-0000-0000-0000-000000000003','authenticated','authenticated','suspended@example.test','',now(),now(),now(),null),
 ('00000000-0000-0000-0000-000000000000','40000000-0000-0000-0000-000000000004','authenticated','authenticated','hostile@example.test','',now(),now(),now(),'{"display_name":"Hostile User","role":"admin","status":"banned","verified":true,"featured":true}'::jsonb);
update private.accounts set status='suspended' where user_id='30000000-0000-0000-0000-000000000003';
select is((select status::text from private.accounts where user_id='40000000-0000-0000-0000-000000000004'), 'active', 'signup metadata cannot set account status');
select is((select array_agg(role::text order by role::text) from private.account_roles where user_id='40000000-0000-0000-0000-000000000004'), array['customer']::text[], 'signup metadata cannot elevate roles');
select ok((select verified_at is null and featured_until is null from private.accounts where user_id='40000000-0000-0000-0000-000000000004'), 'signup metadata cannot set verification or featured state');
select is((select display_name from public.profiles where user_id='40000000-0000-0000-0000-000000000004'), 'Hostile User', 'safe display name metadata is accepted');
alter table public.profiles disable trigger profiles_touch_updated_at;
update public.profiles set updated_at='2000-01-01 UTC' where user_id='10000000-0000-0000-0000-000000000001';
alter table public.profiles enable trigger profiles_touch_updated_at;

set local role anon;
select throws_ok($$select * from public.profiles$$, '42501', null, 'anonymous profile reads are denied');
select throws_ok($$insert into public.profiles(user_id,display_name) values ('10000000-0000-0000-0000-000000000001','attack')$$, '42501', null, 'anonymous inserts are denied');
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000001',true);
select is((select count(*) from public.profiles), 1::bigint, 'owner reads own profile');
select lives_ok($$update public.profiles set display_name='Owner Updated' where user_id='10000000-0000-0000-0000-000000000001'$$, 'owner updates safe profile fields');
select ok((select updated_at > '2000-01-01 UTC'::timestamptz from public.profiles), 'profile update refreshes updated_at');
select is((select count(*) from public.profiles where user_id='20000000-0000-0000-0000-000000000002'), 0::bigint, 'other profile is hidden');
select throws_ok($$delete from public.profiles where user_id='10000000-0000-0000-0000-000000000001'$$, '42501', null, 'profile deletion is denied');
select throws_ok($$insert into private.account_roles(user_id,role) values ('10000000-0000-0000-0000-000000000001','admin')$$, '42501', null, 'role elevation is denied');
select throws_ok($$update private.accounts set status='active' where user_id='10000000-0000-0000-0000-000000000001'$$, '42501', null, 'status mutation is denied');
select throws_ok($$select * from public.buildings$$, '42501', null, 'unmigrated building reads are denied');
select throws_ok($$insert into public.buildings(owner_id,name) values ('10000000-0000-0000-0000-000000000001','Premature')$$, '42501', null, 'unmigrated building writes are denied');
select lives_ok($$insert into storage.objects(bucket_id,name,owner_id) values ('avatars','10000000-0000-0000-0000-000000000001/a.png','10000000-0000-0000-0000-000000000001')$$, 'active owner can upload under UUID path');
select throws_ok($$insert into storage.objects(bucket_id,name,owner_id) values ('avatars','20000000-0000-0000-0000-000000000002/a.png','10000000-0000-0000-0000-000000000001')$$, '42501', null, 'wrong owner path is denied');

select set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000003',true);
select is((select count(*) from public.profiles), 0::bigint, 'suspended owner cannot read profile');
with changed as (update public.profiles set display_name='Bypass' where user_id='30000000-0000-0000-0000-000000000003' returning 1)
select is((select count(*) from changed), 0::bigint, 'suspended owner cannot update profile');
select throws_ok($$insert into storage.objects(bucket_id,name,owner_id) values ('avatars','30000000-0000-0000-0000-000000000003/a.png','30000000-0000-0000-0000-000000000003')$$, '42501', null, 'suspended upload is denied');
reset role;

select * from finish();
rollback;
