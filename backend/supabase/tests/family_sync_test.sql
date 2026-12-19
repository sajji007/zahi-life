-- Cloud copies and family sharing: who may see and change what.
\set ON_ERROR_STOP on
grant select, insert, update, delete on all tables in schema public to authenticated;
create or replace function pg_temp.check(ok boolean, what text) returns void language plpgsql as $$
begin if not ok then raise exception 'FAILED: %', what; end if; raise notice 'ok: %', what; end $$;

insert into auth.users values
  ('00000000-0000-0000-0000-000000000004', 'wife@example.com'),
  ('00000000-0000-0000-0000-000000000005', 'stranger@example.com')
on conflict do nothing;

-- Roll-out shares reach the app.
update public.feature_flags set rollout_percent = 30 where key = 'quran';
set role anon;
select pg_temp.check((public.app_config('0.3.0') -> 'rollout' ->> 'quran')::int = 30, 'roll-out share in app config');
select pg_temp.check((public.app_config('0.3.0') -> 'rollout' ->> 'islam') is null, 'full roll-out not listed');
select pg_temp.check((public.app_config('0.3.0') -> 'flags' ->> 'accountSignIn')::boolean = false, 'account sign-in off by default');
reset role;

-- Cloud copies: only the owner sees them.
set role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000003"}', false);
insert into public.sync_snapshots (device_label, size_bytes, payload) values ('Phone', 4, 'AAAA');
select pg_temp.check((select count(*) from public.sync_snapshots) = 1, 'owner sees own cloud copy');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000005"}', false);
select pg_temp.check((select count(*) from public.sync_snapshots) = 0, 'stranger sees no cloud copy');
do $$ begin
  insert into public.sync_snapshots (user_id, size_bytes, payload) values ('00000000-0000-0000-0000-000000000003', 4, 'BBBB');
  raise exception 'FAILED: wrote into another user';
exception when insufficient_privilege then raise notice 'ok: cannot add a copy for someone else'; end $$;
delete from public.sync_snapshots;
reset role;
select pg_temp.check((select count(*) from public.sync_snapshots) = 1, 'stranger cannot delete a copy');

-- Family: create, join with the right hash only, share items.
set role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000003"}', false);
select public.create_family('10000000-0000-0000-0000-000000000001', repeat('ab', 32));
insert into public.family_items (id, family_id, kind, payload) values
  ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'shopping', 'locked');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000005"}', false);
select pg_temp.check(not public.join_family('10000000-0000-0000-0000-000000000001', repeat('cd', 32)), 'wrong invite refused');
select pg_temp.check((select count(*) from public.family_items) = 0, 'outsider sees no family items');
do $$ begin
  insert into public.family_items (id, family_id, kind, payload) values
    ('20000000-0000-0000-0000-000000000009', '10000000-0000-0000-0000-000000000001', 'shopping', 'x');
  raise exception 'FAILED: outsider added an item';
exception when insufficient_privilege then raise notice 'ok: outsider cannot add items'; end $$;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000004"}', false);
select pg_temp.check(public.join_family('10000000-0000-0000-0000-000000000001', repeat('ab', 32)), 'right invite joins');
select pg_temp.check((select count(*) from public.family_items) = 1, 'member sees shared items');
update public.family_items set deleted = true, updated_by = auth.uid(), updated_at = now() where id = '20000000-0000-0000-0000-000000000001';
select pg_temp.check((select deleted from public.family_items where id = '20000000-0000-0000-0000-000000000001'), 'member can tick or remove');
select pg_temp.check((select count(*) from public.family_members) = 2, 'member sees the family');
-- A member cannot remove the owner.
delete from public.family_members where user_id = '00000000-0000-0000-0000-000000000003';
reset role;
select pg_temp.check((select count(*) from public.family_members) = 2, 'member cannot remove the owner');
-- Admins cannot read family items or copies through their role.
set role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000001","aal":"aal2"}', false);
select pg_temp.check((select count(*) from public.family_items) = 0 and (select count(*) from public.sync_snapshots) = 0, 'admin cannot read user data');
reset role;
\echo ALL FAMILY AND SYNC CHECKS PASSED
