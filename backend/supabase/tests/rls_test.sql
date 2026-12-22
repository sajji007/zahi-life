-- Run after auth_stub.sql and the migrations. Fails loudly on any broken rule.
\set ON_ERROR_STOP on
grant select, insert, update, delete on all tables in schema public to authenticated;
grant select on public.admin_users_view to authenticated;

insert into auth.users values
  ('00000000-0000-0000-0000-000000000001', 'boss@example.com'),
  ('00000000-0000-0000-0000-000000000002', 'help@example.com'),
  ('00000000-0000-0000-0000-000000000003', 'user@example.com');
insert into public.admin_users values
  ('00000000-0000-0000-0000-000000000001', 'super_admin', now()),
  ('00000000-0000-0000-0000-000000000002', 'support', now());

create or replace function pg_temp.check(ok boolean, what text) returns void language plpgsql as $$
begin if not ok then raise exception 'FAILED: %', what; end if; raise notice 'ok: %', what; end $$;

-- Anonymous app: can read public config, nothing else.
set role anon;
select pg_temp.check((select (public.app_config('0.1.0') -> 'flags' ->> 'ads')::boolean = false), 'anon reads app config');
select pg_temp.check((select (public.app_config('0.1.0') -> 'flags' ->> 'passwordVault') is null), 'password vault never in config');
select pg_temp.check((select (public.app_config('0.1.0') -> 'flags' ->> 'quran')::boolean = false and (public.app_config('0.1.0') -> 'flags' ->> 'islam')::boolean), 'quran off and prayer tools on by default');
reset role;

-- Ordinary signed-in user: sees no flags, cannot write.
set role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000003","aal":"aal2"}', false);
select pg_temp.check((select count(*) from public.feature_flags) = 0, 'normal user sees no admin flags');
update public.feature_flags set enabled = true where key = 'ads';
reset role;
select pg_temp.check((select not enabled from public.feature_flags where key = 'ads'), 'normal user cannot change flags');

-- Support: reads flags, cannot change them.
set role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000002","aal":"aal2"}', false);
select pg_temp.check((select count(*) from public.feature_flags) = 33, 'support reads flags');
update public.feature_flags set enabled = true where key = 'ads';
reset role;
select pg_temp.check((select not enabled from public.feature_flags where key = 'ads'), 'support cannot change flags');

-- Super admin without a second factor: cannot write.
set role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000001","aal":"aal1"}', false);
update public.feature_flags set enabled = true where key = 'ads';
reset role;
select pg_temp.check((select not enabled from public.feature_flags where key = 'ads'), 'no write without second factor');

-- Super admin with second factor: writes, and it is audited.
set role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000001","aal":"aal2"}', false);
update public.feature_flags set enabled = true where key = 'ads';
reset role;
select pg_temp.check((select enabled from public.feature_flags where key = 'ads'), 'super admin with MFA changes a flag');
select pg_temp.check((select count(*) from public.admin_audit_log where action = 'feature_flags_update' and actor = 'boss@example.com') = 1, 'change is audited');

-- Unknown and locked flags are rejected by the table itself.
do $$ begin
  insert into public.feature_flags (key, enabled) values ('passwordVault', true);
  raise exception 'FAILED: passwordVault accepted';
exception when check_violation then raise notice 'ok: passwordVault rejected'; end $$;

-- Min version gating.
update public.feature_flags set min_app_version = '2.0.0' where key = 'ads';
select pg_temp.check((select (public.app_config('1.9.9') -> 'flags' ->> 'ads')::boolean = false), 'flag off below min version');
select pg_temp.check((select (public.app_config('2.0.0') -> 'flags' ->> 'ads')::boolean = true), 'flag on at min version');

-- Role management: super admin only, never own role.
set role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000002","aal":"aal2"}', false);
do $$ begin perform public.set_admin_role('user@example.com', 'admin'); raise exception 'FAILED: support set a role';
exception when raise_exception then
  if sqlerrm like 'FAILED%' then raise; end if; raise notice 'ok: support cannot set roles'; end $$;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000001","aal":"aal2"}', false);
select public.set_admin_role('user@example.com', 'analyst');
do $$ begin perform public.set_admin_role('boss@example.com', null); raise exception 'FAILED: own role changed';
exception when raise_exception then
  if sqlerrm like 'FAILED%' then raise; end if; raise notice 'ok: own role is protected'; end $$;
select pg_temp.check((select (public.admin_stats() ->> 'flagsTotal')::int = 33), 'stats are totals');
reset role;
select pg_temp.check((select role from public.admin_users where user_id = '00000000-0000-0000-0000-000000000003') = 'analyst', 'role saved');
\echo ALL RLS CHECKS PASSED
