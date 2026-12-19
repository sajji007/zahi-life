# Changelog

## 0.3.0 — 2026-12-19 (test build, not released)
- New 3D look on every screen: gradient top bars with rounded corners, raised cards that fade in, softer fields, buttons, dialogs and sheets, smooth page changes, and a new 3D app icon (adaptive on Android 8+).
- Urdu PDF reports with the Noto Naskh Arabic font, laid out right to left.
- Automatic step counting from the phone's step sensor, read about every 30 minutes after the user turns it on; typed entries are never replaced.
- App-made texts such as "Every 3 days" and vehicle or document reminder titles now follow the app language.
- Import money data from Hysab Kytab exports, bank statements, CSV or Excel (.xlsx), with a preview and no duplicates on a second import.
- Admin roll-out share (for example 30% of phones) is applied per install.
- Account sign-in by email code, cloud copy (locked backup in your account) and family sharing (shared shopping and expense lists, locked with a family key). All three are switched off until the backend is online.
- Backend: migration 3 adds the switches, roll-out in app_config, and tables with access rules for cloud copies and families; 17 new database checks.

## 0.2.0 — 2026-12-15 (test build, not released)
- Voice and typed commands: "6250 ki shopping" style money sentences now work; amount-only sentences are offered as an expense to confirm.
- Colourful look with soft 3D cards, tiles and a gradient home header.
- Prayer & Islam: prayer times (own calculation, Karachi/Hanafi default, 24 Pakistan cities or GPS once), azaan alerts per prayer, qibla compass, tasbeeh counter, Hijri date with ±2 day adjustment.
- Quran reader (Arabic, Tanzil Uthmani text unchanged, with attribution). Off until switched on from the admin panel.
- Health & doctors: doctors list with call button, appointments with reminders, emergency numbers. No diagnosis.
- Shopping: items grouped by category automatically, estimated prices from what you paid last time, "often bought" chips, price asked when an item is ticked.
- Money: add expenses by pasting bank or wallet SMS (OTP and promo messages are ignored, duplicates refused).
- Home screen widget: today's spending, open tasks, next prayer, and buttons for voice and new expense.
- Google Drive backup to the user's own Drive: by button, daily or weekly; password-locked; newest 5 kept; restore from Drive.
- Admin panel: switches for every new feature; the app reads switches and admin messages from the backend when one is configured, and shows messages on the home screen.
- Test builds are signed with a fixed key in the repository so new test APKs install over old ones. The first time, the old test app (signed with a random key) must be uninstalled.

## 0.1.0 — 2026-12-15 (not released)
- First build of Zahi Life: offline-first Flutter app with money, tasks, notes and diary, shopping, reminders, location reminders, wellness, habits and goals, family/home/vehicles, document locker, tools, reports, search, backup and restore.
- Voice commands in English, Urdu and Roman Urdu with an editable preview and undo.
- Encrypted database and document files; PIN and biometric app lock.
- Full Urdu translation of every screen string.
- Plans and ads in test mode only (Google test IDs, Play test products, both off by default).
- Admin panel (React) with roles, second-factor sign-in, feature flags, plans, announcements and audit log.
- Supabase migration with Row Level Security, purchase-check and AI-proxy edge functions (not deployed).
- CI workflow that builds a debug APK and runs all tests. First green build on GitHub after fixing a Kotlin typo, raising compileSdk to 37 and freeing runner disk space.
