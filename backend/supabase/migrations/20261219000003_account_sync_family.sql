-- Phase 3: in-app accounts, encrypted cloud copies, family sharing, roll-out
-- shares in app_config and three more switches.
--
-- Users' records still never reach the server in readable form. A cloud copy
-- is the same password-locked file as a backup; family items are locked with
-- a key that only family phones hold (it travels inside the invite code and
-- is never sent here). The server stores ciphertext and who may read it, so
-- no admin can read notes, money or health data.

-- ---------- More switches ----------
alter table public.feature_flags drop constraint if exists feature_flags_key_check;
alter table public.feature_flags add constraint feature_flags_key_check check (key in (
  'finance','tasks','shopping','notes','reminders','geofencing','basicWellness','habits','records','documents','tools','backup',
  'islam','quran','health','bankSms','homeWidget','driveBackup','announcements','stepCounter','dataImport','accountSignIn',
  'medicalRecords','cloudSync','familySync','externalAI','ads','billing'));

insert into public.feature_flags (key, enabled) values
  ('stepCounter',true),('dataImport',true),('accountSignIn',false)
on conflict (key) do nothing;

-- ---------- app_config now also returns roll-out shares ----------
create or replace function public.app_config(app_version text default null)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object(
    'flags', (select coalesce(json_object_agg(key, enabled
                and (min_app_version is null or app_version is null
                     or string_to_array(app_version, '.')::int[] >= string_to_array(min_app_version, '.')::int[])), '{}'::json)
              from public.feature_flags),
    'rollout', (select coalesce(json_object_agg(key, rollout_percent), '{}'::json)
              from public.feature_flags where rollout_percent < 100),
    'announcements', (select coalesce(json_agg(json_build_object('id', id, 'title', title, 'body', body, 'language', language)), '[]'::json)
              from public.announcements
              where active and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now()))
  );
$$;
grant execute on function public.app_config(text) to anon, authenticated;

-- ---------- Cloud copies (encrypted snapshots) ----------
create table public.sync_snapshots (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  device_label text check (char_length(device_label) <= 60),
  size_bytes int not null check (size_bytes between 1 and 20000000),
  payload text not null check (char_length(payload) <= 27000000), -- base64 of the locked file
  created_at timestamptz not null default now()
);
create index sync_snapshots_user on public.sync_snapshots (user_id, created_at desc);
alter table public.sync_snapshots enable row level security;
create policy "own snapshots read" on public.sync_snapshots for select using (user_id = auth.uid());
create policy "own snapshots add" on public.sync_snapshots for insert with check (user_id = auth.uid());
create policy "own snapshots delete" on public.sync_snapshots for delete using (user_id = auth.uid());

-- ---------- Family sharing ----------
create table public.families (
  id uuid primary key,
  created_by uuid not null default auth.uid() references auth.users (id) on delete cascade,
  invite_hash text not null check (invite_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now()
);

create table public.family_members (
  family_id uuid not null references public.families (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role text not null check (role in ('owner','member')),
  joined_at timestamptz not null default now(),
  primary key (family_id, user_id)
);

create table public.family_items (
  id uuid primary key,
  family_id uuid not null references public.families (id) on delete cascade,
  kind text not null check (kind in ('shopping','expense')),
  payload text not null check (char_length(payload) <= 20000), -- locked with the family key
  deleted boolean not null default false,
  updated_by uuid not null default auth.uid() references auth.users (id) on delete cascade,
  updated_at timestamptz not null default now()
);
create index family_items_family on public.family_items (family_id, updated_at);

create or replace function public.is_family_member(f uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.family_members where family_id = f and user_id = auth.uid());
$$;
revoke all on function public.is_family_member(uuid) from public;
grant execute on function public.is_family_member(uuid) to authenticated;

alter table public.families enable row level security;
alter table public.family_members enable row level security;
alter table public.family_items enable row level security;

create policy "family read" on public.families for select using (public.is_family_member(id));
create policy "members read" on public.family_members for select using (public.is_family_member(family_id));
create policy "leave or remove" on public.family_members for delete using (
  user_id = auth.uid()
  or exists (select 1 from public.family_members o where o.family_id = family_members.family_id and o.user_id = auth.uid() and o.role = 'owner'));
create policy "items read" on public.family_items for select using (public.is_family_member(family_id));
create policy "items add" on public.family_items for insert with check (public.is_family_member(family_id) and updated_by = auth.uid());
create policy "items change" on public.family_items for update using (public.is_family_member(family_id))
  with check (public.is_family_member(family_id) and updated_by = auth.uid());

-- Creates a family with the caller as owner. The app makes the id and the
-- invite hash; the key itself never comes here.
create or replace function public.create_family(family_id uuid, invite_hash text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  insert into public.families (id, created_by, invite_hash) values (family_id, auth.uid(), invite_hash);
  insert into public.family_members (family_id, user_id, role) values (family_id, auth.uid(), 'owner');
end $$;
revoke all on function public.create_family(uuid, text) from public;
grant execute on function public.create_family(uuid, text) to authenticated;

-- Joins with an invite code: the hash proves the caller holds the code.
create or replace function public.join_family(family_id uuid, invite_hash text)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if not exists (select 1 from public.families f where f.id = join_family.family_id and f.invite_hash = join_family.invite_hash) then
    return false;
  end if;
  if (select count(*) from public.family_members m where m.family_id = join_family.family_id) >= 12 then
    raise exception 'family is full';
  end if;
  insert into public.family_members (family_id, user_id, role) values (join_family.family_id, auth.uid(), 'member')
  on conflict do nothing;
  return true;
end $$;
revoke all on function public.join_family(uuid, text) from public;
grant execute on function public.join_family(uuid, text) to authenticated;
