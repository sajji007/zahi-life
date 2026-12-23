# Implementation status

Last updated: 2026-12-23. Version 0.5.0 (fifth test build, not released).

Legend: **Built** = code exists and is wired into the app. **Tested** = automated tests ran and passed in this environment. **Device** = checked on a real Android phone (none yet).

## How it was checked
- `flutter analyze`: no issues.
- `flutter test`: 230 tests pass in CI, including three that open every screen with data (English, English senior mode, Urdu) and fail on anything that does not fit.
- `scripts/extract_strings.py --check`: every on-screen string passed to `tr()` has an Urdu translation.
- Admin panel: 13 Vitest tests pass; `vite build` succeeds.
- Backend: all four migrations run on Postgres 16 and 34 access checks pass (17 admin rules, 17 cloud copy and family sharing rules) (`backend/supabase/tests/run_local.sh`, with a small stand-in for Supabase's `auth` schema). Edge functions type-check and 3 Deno tests pass.
- **Android build (0.1.0):** on 2026-12-15 GitHub Actions compiled the Kotlin code and built an arm64 debug APK (CI run 49500801909, artifact `zahi-life-debug-apk`, kept 14 days). Nothing has been run on a phone or emulator yet.

## Mobile app

| Area | State | Notes |
| --- | --- | --- |
| Project shell, routing, Material 3 theme, light/dark/system | Built | Brand colours from the spec. |
| Encrypted database (Drift + SQLite3 Multiple Ciphers), 45 tables, versioned migrations | Built, tested | Key kept in Android secure storage. |
| Onboarding, modes (personal, student, family, business, senior, travel, custom) | Built | |
| Dashboard with reorderable/hideable cards | Built | |
| Accessibility: text size, large icons, senior mode, high contrast, RTL | Built | Screen reader labels on key controls; full TalkBack pass needs a device. |
| Languages | Built, tested | English and Urdu complete. Arabic, Hindi, Turkish, Spanish, French, Bengali files exist and fall back to English. A few repeat descriptions such as "Every 3 days" are built at runtime and stay in English. |
| Money: accounts, income/expense, categories, budgets, bills, subscriptions, debts (udhaar), savings goals, zakat helper | Built, tested | Amounts in integer minor units. |
| Tasks and planner: subtasks, priorities, repeats, calendar view | Built, tested | |
| Notes and diary: checklists, tags, pin, lock, trash (30 days) | Built, tested | |
| Shopping lists and templates, bought items to expenses | Built, tested | |
| Reminders: notifications with Done/Snooze actions, repeats, history, reboot restore | Built, tested (logic) | Delivery timing needs a device. |
| Location reminders (geofences, Kotlin) | Built | Kotlin compiles in CI; not tried on a phone; background location disclosure screen is in place. |
| Voice assistant: English, Urdu, Roman Urdu commands, offline rule engine, editable preview, undo | Built, tested | Speech-to-text uses the phone's own recogniser. |
| AI provider layer: local rules first, optional server proxy, daily limit | Built, tested | Online help is off: no proxy URL, no sign-in, flag off, needs consent. |
| Wellness: water, steps, sleep, weight, blood pressure/sugar log, medicine times | Built, tested | Personal tracking only, no diagnosis. Automatic step counting reads the phone's step sensor about every 30 minutes once turned on (switch `stepCounter`); not tried on a phone. |
| Habits and goals with streaks and milestones | Built, tested | |
| Family, home items, vehicles (fuel/service logs), warranties with expiry reminders | Built, tested | |
| Document locker (AES-256-GCM per file, 25 MB limit, trash) | Built, tested | |
| Tools: calculator, unit converter (incl. tola, maund, marla, kanal), EMI, percent, split bill, dates/age, BMI, zakat, QR make/scan | Built, tested (logic) | Camera scan needs a device. |
| Search across modules | Built | |
| Reports with CSV and PDF export | Built, tested | Urdu PDFs use the bundled Noto Naskh Arabic font, right to left; a test PDF was rendered and checked by eye. Naskh style, not Nastaliq. |
| Backup and restore (password-encrypted file, preview, typed confirmation, safety copy) | Built, tested | Includes documents when chosen. |
| App lock: PIN (hashed), biometrics, lockout after wrong tries | Built, tested | |
| Plans: Free/Premium/Family/Lifetime, PKR 199/399/1,499 | Built, tested | Purchases stay closed until the `billing` flag is on. Play test products only. |
| Ads | Built, tested (rules) | Google test unit IDs only, consent first, off by default, never on reminder/medicine/emergency screens. |
| Feature flags with validated remote document | Built, tested | The app reads `app_config` (switches and admin messages) when a backend address is set at build time. No backend is online yet, so the app uses its built-in defaults. Rollout % is applied with a random number made once per install. |
| Admin messages on the home screen (language-matched, can be closed) | Built, tested | Needs the backend online. |
| Prayer times, azaan alerts, qibla compass, tasbeeh, Hijri date | Built, tested (maths) | Compass and alert timing need a phone. Switch: `islam`. |
| Quran reader (Tanzil Uthmani text, unchanged, attribution) | Built, tested | Off by default (switch `quran`). CI downloads the text and checks it against a pinned SHA-256. Arabic rendering of Uthmani marks needs a phone check. |
| Health & doctors (appointments, doctors, emergency numbers) | Built, tested | No diagnosis. Switch: `health`. |
| Bank / wallet SMS to expense (paste) | Built, tested | The app does not read the SMS inbox; the user pastes. Switch: `bankSms`. |
| Home screen widget | Built | Kotlin compiled in CI; not placed on a phone yet. Switch: `homeWidget`. |
| Google Drive backup (button, daily, weekly; restore) | Built, tested (logic, fake Drive) | Needs a Google Cloud OAuth client for package `pk.zahi.zahi_life` with the test key's SHA-1 before sign-in works. Not tried on a phone. Switch: `driveBackup`. |
| Password vault | Off on purpose | Locked off until a separate security review. |
| 3D look: gradient top bars, raised animated cards, new adaptive app icon | Built | Checked in a rendered test screen; needs a look on a phone. |
| Urdu for app-made texts ("Every 3 days", vehicle and document reminder titles) | Built, tested | |
| Import money data from Hysab Kytab, bank statements, CSV and Excel (.xlsx), with preview and no duplicates | Built, tested | Columns are found by heading; checked with sample files, not with a real Hysab Kytab export. Old .xls is not read. Switch `dataImport`. |
| Account sign-in by email code | Built, tested (fake server) | Off (`accountSignIn`) and needs the backend online. |
| Cloud copy (locked backup in the user's account, newest 3) | Built, tested (fake server) | Off (`cloudSync`); needs backend. Real multi-phone live sync is not built: a copy replaces data on restore. |
| Family sharing: one shopping list and one expense list, locked with a family key from the invite code | Built, tested (fake server and real database rules) | Off (`familySync`); needs backend. |
| Medical records and emergency card, for the user and family members | Built, tested | Switch `medicalRecords`, on. Camera and gallery need a phone check. |
| Prayer record, qaza count, fasts, sehri/iftar | Built, tested | Switch `prayerLog`. |
| Duas from the Quran (22) | Built, tested | Switch `duas`. Arabic comes only from the bundled Tanzil text; the simple meanings should be read once by a scholar before release. |
| Find shopping items online (Daraz, Google Shopping, own links) | Built, tested (logic) | Switch `shopLinks`. Links not opened on a phone yet. |
| Week in review | Built, tested | Switch `weekReview`. |
| My day, daily household, morning and evening messages | Built, tested. Not tried on a phone. |

## Admin panel (`apps/admin`)

| Area | State |
| --- | --- |
| Sign-in with second factor (TOTP) in Supabase mode; demo mode without a backend | Built |
| Roles: super admin, admin, support, content editor, finance viewer, analyst | Built, tested |
| Feature flags (on/off, rollout %, minimum version), including every module added in 0.2.0, 0.3.0, 0.4.0 and 0.5.0 | Built, tested. The app applies rollout % once the backend is online. |
| Plans and prices | Built |
| Announcements (plain text, English/Urdu) | Built, tested. The app shows them once the backend is online. |
| Admin users and audit log | Built, tested |
| Overview with totals only (no per-user data) | Built |

## Backend (`backend/supabase`)

| Area | State |
| --- | --- |
| Tables, RLS, second-factor rule for every write, audit triggers, public `app_config` | Built, tested on local Postgres |
| `verify-purchase` edge function (Google Play Developer API, token hash only) | Built, type-checked, partly tested. Not deployed; needs a Play service account. |
| `ai-proxy` edge function with daily quota | Built, tested. No AI provider is connected, so it answers "disabled". |
| Supabase project | Not created. Needs Sajjad's approval. |

## Release items not done
- App icon is the placeholder "ZL" design; final artwork needed.
- Release signing key, Play Console listing, Data safety form, background-location video: see `docs/play-store`.
- Physical-device testing: see `docs/device-testing.md`. None of it has been done.
