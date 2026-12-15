-- Zahi Life backend: settings and admin only.
-- Users' private records (notes, money, health, documents, passwords) are never
-- uploaded, so there are no tables for them here.

create extension if not exists pgcrypto;

-- ---------- Admins ----------
create table public.admin_users (
  user_id uuid primary key references auth.users (id) on delete cascade,
  role text not null check (role in ('super_admin','admin','support','content_editor','finance_viewer','analyst')),
  created_at timestamptz not null default now()
);

create table public.role_permissions (
  role text not null,
  permission text not null,
  primary key (role, permission)
);

insert into public.role_permissions (role, permission) values
  ('super_admin','dashboard.view'),('super_admin','flags.view'),('super_admin','flags.edit'),('super_admin','plans.view'),
  ('super_admin','plans.edit'),('super_admin','announcements.view'),('super_admin','announcements.edit'),('super_admin','admins.view'),
  ('super_admin','admins.edit'),('super_admin','audit.view'),('super_admin','ai.view'),('super_admin','ai.edit'),
  ('admin','dashboard.view'),('admin','flags.view'),('admin','flags.edit'),('admin','plans.view'),('admin','announcements.view'),
  ('admin','announcements.edit'),('admin','audit.view'),('admin','ai.view'),
  ('support','dashboard.view'),('support','flags.view'),('support','announcements.view'),
  ('content_editor','dashboard.view'),('content_editor','announcements.view'),('content_editor','announcements.edit'),
  ('finance_viewer','dashboard.view'),('finance_viewer','plans.view'),
  ('analyst','dashboard.view'),('analyst','ai.view');

-- True when the signed-in user holds the permission. Writes (*.edit) also
-- require a second factor in this session (aal2).
create or replace function public.has_permission(p text)
returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.admin_users a
    join public.role_permissions rp on rp.role = a.role
    where a.user_id = auth.uid() and rp.permission = p
  ) and (p not like '%.edit' or coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2');
$$;
revoke all on function public.has_permission(text) from public;
grant execute on function public.has_permission(text) to authenticated;

-- ---------- Audit ----------
create table public.admin_audit_log (
  id uuid primary key default gen_random_uuid(),
  at timestamptz not null default now(),
  actor text not null,
  action text not null,
  target text not null
);

create or replace function public.audit_change()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  who text := coalesce((select email from auth.users where id = auth.uid()), 'system');
  r jsonb := to_jsonb(coalesce(new, old));
  tgt text;
begin
  tgt := case tg_table_name
    when 'feature_flags' then (r ->> 'key') || case when tg_op = 'DELETE' then ' deleted' else '=' || (r ->> 'enabled') || ' (' || (r ->> 'rollout_percent') || '%)' end
    when 'plans_config' then (r ->> 'id') || case when tg_op = 'DELETE' then ' deleted' else ' ' || (r ->> 'price_minor') end
    when 'announcements' then r ->> 'title'
    else ''
  end;
  insert into public.admin_audit_log (actor, action, target) values (who, tg_table_name || '_' || lower(tg_op), tgt);
  return coalesce(new, old);
end $$;

-- ---------- Feature flags ----------
create table public.feature_flags (
  key text primary key check (key in (
    'finance','tasks','shopping','notes','reminders','geofencing','basicWellness','habits','records','documents','tools','backup',
    'medicalRecords','cloudSync','familySync','externalAI','ads','billing')),
  enabled boolean not null,
  rollout_percent int not null default 100 check (rollout_percent between 0 and 100),
  min_app_version text check (min_app_version ~ '^\d+\.\d+\.\d+$'),
  note text check (char_length(note) <= 500),
  updated_at timestamptz not null default now()
);
-- passwordVault is deliberately absent: it cannot be switched remotely.

insert into public.feature_flags (key, enabled) values
  ('finance',true),('tasks',true),('shopping',true),('notes',true),('reminders',true),('geofencing',true),
  ('basicWellness',true),('habits',true),('records',true),('documents',true),('tools',true),('backup',true),
  ('medicalRecords',false),('cloudSync',false),('familySync',false),('externalAI',false),('ads',false),('billing',false);

create trigger feature_flags_audit after insert or update or delete on public.feature_flags
  for each row execute function public.audit_change();

-- ---------- Plans ----------
create table public.plans_config (
  id text primary key check (id in ('free','premium','family','lifetime')),
  product_id text check (product_id ~ '^[a-z0-9_.]{3,100}$'),
  price_minor bigint not null check (price_minor >= 0),
  period text check (period in ('month','year')),
  ad_free boolean not null default false,
  document_limit int check (document_limit > 0),
  updated_at timestamptz not null default now()
);
insert into public.plans_config values
  ('free', null, 0, null, false, 20, now()),
  ('premium', 'zahi_life_premium_monthly', 19900, 'month', true, null, now()),
  ('family', 'zahi_life_family_monthly', 39900, 'month', true, null, now()),
  ('lifetime', 'zahi_life_lifetime', 149900, null, true, null, now());
create trigger plans_config_audit after insert or update or delete on public.plans_config
  for each row execute function public.audit_change();

-- ---------- Announcements ----------
create table public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 1 and 120),
  body text not null check (char_length(body) between 1 and 1000),
  language text not null check (language in ('en','ur','ar','hi','tr','es','fr','bn')),
  active boolean not null default false,
  starts_at timestamptz,
  ends_at timestamptz,
  created_at timestamptz not null default now(),
  check (ends_at is null or starts_at is null or ends_at > starts_at)
);
create trigger announcements_audit after insert or update or delete on public.announcements
  for each row execute function public.audit_change();

-- ---------- Purchases (server-verified) ----------
-- Only a hash of the Play purchase token is stored, plus the verification result.
create table public.purchases (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users (id) on delete cascade,
  product_id text not null,
  token_hash text not null unique,
  state text not null check (state in ('active','grace','expired','refunded','pending')),
  expires_at timestamptz,
  verified_at timestamptz not null default now()
);

-- ---------- AI proxy usage (counts only, never the text) ----------
create table public.ai_usage (
  user_id uuid not null references auth.users (id) on delete cascade,
  day date not null default current_date,
  requests int not null default 0,
  primary key (user_id, day)
);

-- ---------- Row Level Security ----------
alter table public.admin_users enable row level security;
alter table public.role_permissions enable row level security;
alter table public.admin_audit_log enable row level security;
alter table public.feature_flags enable row level security;
alter table public.plans_config enable row level security;
alter table public.announcements enable row level security;
alter table public.purchases enable row level security;
alter table public.ai_usage enable row level security;

create policy "admins read own row" on public.admin_users for select using (user_id = auth.uid() or public.has_permission('admins.view'));
create policy "perms readable by admins" on public.role_permissions for select using (public.has_permission('dashboard.view'));
create policy "audit readable" on public.admin_audit_log for select using (public.has_permission('audit.view'));

create policy "flags read" on public.feature_flags for select using (public.has_permission('flags.view'));
create policy "flags write" on public.feature_flags for all using (public.has_permission('flags.edit')) with check (public.has_permission('flags.edit'));

create policy "plans read" on public.plans_config for select using (public.has_permission('plans.view'));
create policy "plans write" on public.plans_config for all using (public.has_permission('plans.edit')) with check (public.has_permission('plans.edit'));

create policy "announcements read" on public.announcements for select using (public.has_permission('announcements.view'));
create policy "announcements write" on public.announcements for all using (public.has_permission('announcements.edit')) with check (public.has_permission('announcements.edit'));

-- Users may read only their own purchases; writes come only from the
-- verify-purchase function using the service role.
create policy "own purchases" on public.purchases for select using (user_id = auth.uid());
create policy "own ai usage" on public.ai_usage for select using (user_id = auth.uid());

-- ---------- Views and functions for the panel ----------
create or replace view public.admin_users_view with (security_invoker = true) as
  select u.email, a.role from public.admin_users a join auth.users u on u.id = a.user_id;

create or replace function public.set_admin_role(target_email text, new_role text)
returns void language plpgsql security definer set search_path = public as $$
declare target uuid;
begin
  if not public.has_permission('admins.edit') then raise exception 'not allowed'; end if;
  select id into target from auth.users where lower(email) = lower(target_email);
  if target is null then raise exception 'No account with that email'; end if;
  if target = auth.uid() then raise exception 'You cannot change your own role'; end if;
  if new_role is null then
    delete from public.admin_users where user_id = target;
  else
    insert into public.admin_users (user_id, role) values (target, new_role)
      on conflict (user_id) do update set role = excluded.role;
  end if;
  insert into public.admin_audit_log (actor, action, target)
    values ((select email from auth.users where id = auth.uid()), case when new_role is null then 'admin_removed' else 'admin_role_set' end,
            target_email || coalesce(' ' || new_role, ''));
end $$;
revoke all on function public.set_admin_role(text, text) from public;
grant execute on function public.set_admin_role(text, text) to authenticated;

-- Totals only.
create or replace function public.admin_stats()
returns json language plpgsql security definer set search_path = public as $$
begin
  if not public.has_permission('dashboard.view') then raise exception 'not allowed'; end if;
  return json_build_object(
    'flagsOn', (select count(*) from public.feature_flags where enabled),
    'flagsTotal', (select count(*) from public.feature_flags),
    'activeAnnouncements', (select count(*) from public.announcements where active),
    'verifiedPurchases', (select count(*) from public.purchases where state in ('active','grace')),
    'aiRequestsToday', (select coalesce(sum(requests), 0) from public.ai_usage where day = current_date)
  );
end $$;
revoke all on function public.admin_stats() from public;
grant execute on function public.admin_stats() to authenticated;

-- Public, read-only config for the app: known flag booleans and live notices.
create or replace function public.app_config(app_version text default null)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object(
    'flags', (select coalesce(json_object_agg(key, enabled
                and (min_app_version is null or app_version is null
                     or string_to_array(app_version, '.')::int[] >= string_to_array(min_app_version, '.')::int[])), '{}'::json)
              from public.feature_flags),
    'announcements', (select coalesce(json_agg(json_build_object('id', id, 'title', title, 'body', body, 'language', language)), '[]'::json)
              from public.announcements
              where active and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now()))
  );
$$;
grant execute on function public.app_config(text) to anon, authenticated;
