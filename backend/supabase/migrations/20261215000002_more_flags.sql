-- More feature flags so the admin panel can switch every module added in the
-- second update: prayer tools, Quran reader, health, bank SMS, home widget,
-- Google Drive backup and in-app admin messages. Keys match
-- packages/shared_contracts/feature_flags.json. passwordVault stays absent.

alter table public.feature_flags drop constraint if exists feature_flags_key_check;
alter table public.feature_flags add constraint feature_flags_key_check check (key in (
  'finance','tasks','shopping','notes','reminders','geofencing','basicWellness','habits','records','documents','tools','backup',
  'islam','quran','health','bankSms','homeWidget','driveBackup','announcements',
  'medicalRecords','cloudSync','familySync','externalAI','ads','billing'));

insert into public.feature_flags (key, enabled) values
  ('islam',true),('quran',false),('health',true),('bankSms',true),('homeWidget',true),('driveBackup',true),('announcements',true)
on conflict (key) do nothing;
