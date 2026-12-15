# Implementation status

Last updated: 2026-12-15. Version 0.1.0 (first build, not released).

Legend: **Built** = code exists and is wired into the app. **Tested** = automated tests ran and passed in this environment. **Device** = checked on a real Android phone (none yet).

## How it was checked
- `flutter analyze`: no issues.
- `flutter test`: 104 tests pass (unit and database tests, in-memory database).
- `scripts/extract_strings.py --check`: every on-screen string passed to `tr()` has an Urdu translation (938 strings).
- Admin panel: 13 Vitest tests pass; `vite build` succeeds.
- Backend: the migration runs on Postgres 16 and 16 Row Level Security checks pass (`backend/supabase/tests/run_local.sh`, with a small stand-in for Supabase's `auth` schema). Edge functions type-check and 3 Deno tests pass.
- **Android build:** on 2026-12-15 GitHub Actions compiled the Kotlin code and built an arm64 debug APK (CI run 49500801909, artifact `zahi-life-debug-apk`, kept 14 days). Nothing has been run on a phone or emulator yet.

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
| Wellness: water, steps (manual), sleep, weight, blood pressure/sugar log, medicine times | Built, tested | Personal tracking only, no diagnosis. No automatic step counter yet. |
| Habits and goals with streaks and milestones | Built, tested | |
| Family, home items, vehicles (fuel/service logs), warranties with expiry reminders | Built, tested | |
| Document locker (AES-256-GCM per file, 25 MB limit, trash) | Built, tested | |
| Tools: calculator, unit converter (incl. tola, maund, marla, kanal), EMI, percent, split bill, dates/age, BMI, zakat, QR make/scan | Built, tested (logic) | Camera scan needs a device. |
| Search across modules | Built | |
| Reports with CSV and PDF export | Built, tested (CSV) | PDF uses a Latin font, so Urdu text does not render in PDFs yet. |
| Backup and restore (password-encrypted file, preview, typed confirmation, safety copy) | Built, tested | Includes documents when chosen. |
| App lock: PIN (hashed), biometrics, lockout after wrong tries | Built, tested | |
| Plans: Free/Premium/Family/Lifetime, PKR 199/399/1,499 | Built, tested | Purchases stay closed until the `billing` flag is on. Play test products only. |
| Ads | Built, tested (rules) | Google test unit IDs only, consent first, off by default, never on reminder/medicine/emergency screens. |
| Feature flags with validated remote document | Built, tested | The app does not fetch the remote document yet. |
| Password vault | Off on purpose | Locked off until a separate security review. |
| Cloud sync, family sharing, medical records module | Not built | Flags exist and are off. |

## Admin panel (`apps/admin`)

| Area | State |
| --- | --- |
| Sign-in with second factor (TOTP) in Supabase mode; demo mode without a backend | Built |
| Roles: super admin, admin, support, content editor, finance viewer, analyst | Built, tested |
| Feature flags (on/off, rollout %, minimum version) | Built, tested. Rollout % is stored but the app does not apply it yet. |
| Plans and prices | Built |
| Announcements (plain text, English/Urdu) | Built, tested. The app does not show them yet. |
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
