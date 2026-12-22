-- Phase 4: four more switches, and medical records switched on now that the
-- module is built.

alter table public.feature_flags drop constraint if exists feature_flags_key_check;
alter table public.feature_flags add constraint feature_flags_key_check check (key in (
  'finance','tasks','shopping','notes','reminders','geofencing','basicWellness','habits','records','documents','tools','backup',
  'islam','quran','health','bankSms','homeWidget','driveBackup','announcements','stepCounter','dataImport','accountSignIn',
  'medicalRecords','prayerLog','duas','shopLinks','weekReview','cloudSync','familySync','externalAI','ads','billing'));

insert into public.feature_flags (key, enabled) values
  ('prayerLog',true),('duas',true),('shopLinks',true),('weekReview',true)
on conflict (key) do nothing;

update public.feature_flags set enabled = true, updated_at = now() where key = 'medicalRecords';
