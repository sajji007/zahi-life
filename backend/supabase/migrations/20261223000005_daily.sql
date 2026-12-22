-- Phase 5: one more switch, for the daily household module.

alter table public.feature_flags drop constraint if exists feature_flags_key_check;
alter table public.feature_flags add constraint feature_flags_key_check check (key in (
  'finance','tasks','shopping','notes','reminders','geofencing','basicWellness','habits','records','documents','tools','backup',
  'islam','quran','health','bankSms','homeWidget','driveBackup','announcements','stepCounter','dataImport','accountSignIn',
  'medicalRecords','prayerLog','duas','shopLinks','weekReview','daily','cloudSync','familySync','externalAI','ads','billing'));

insert into public.feature_flags (key, enabled) values ('daily',true) on conflict (key) do nothing;
