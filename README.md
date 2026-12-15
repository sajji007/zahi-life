# Zahi Life

**One App. Every Day. Everyone.** — by Zahi Tech

Zahi Life is an offline-first Android app for everyday life: money, tasks, reminders, shopping, notes and diary, location reminders, wellness, habits and goals, family/home/vehicle records, an encrypted document locker, tools, reports and password-protected backups. Voice commands work in English, Urdu and Roman Urdu, on the phone.

Everything a person saves stays on their phone in an encrypted database. There is no account and nothing is uploaded unless a future cloud feature is switched on and the person agrees.

## What is in this repository

| Folder | What it is |
| --- | --- |
| `apps/mobile` | The Flutter app (Android first). Drift + encrypted SQLite, Riverpod, GoRouter, Material 3, Kotlin code for geofences and system settings. |
| `apps/admin` | Super Admin panel (React + TypeScript + Vite). Runs in demo mode with no backend, or against Supabase. Cloudflare Pages ready. |
| `packages/shared_contracts` | Feature flags, plans and admin roles shared by app, panel and backend. |
| `backend/supabase` | Database migration with Row Level Security, local RLS tests, and edge functions for purchase checks and the optional AI proxy. |
| `docs` | Architecture, database, Play Store, device-test and admin guides. |
| `scripts` | Helper scripts (translation check, sync). |
| `.github/workflows/ci.yml` | Builds and tests everything, and produces a debug APK. |

## Quick start

### Mobile app
Needs Flutter 3.50.3 (Dart 3.14) and the Android SDK.

```bash
cd apps/mobile
flutter pub get
flutter test
flutter run            # on a connected Android phone or emulator
flutter build apk --debug
```

### Admin panel
```bash
cd apps/admin
npm ci
npm run dev            # demo mode, data stays in the browser
npm test
npm run build          # output in dist/, deploy to Cloudflare Pages
```
Copy `.env.example` to `.env` and fill in the Supabase URL and anon key to connect to a real backend. Never put a service-role key in the panel.

### Backend (optional)
```bash
bash backend/supabase/tests/run_local.sh     # migrations + RLS checks on a throwaway Postgres
cd backend/supabase/functions && deno test --allow-env --allow-net=jsr.io tests/
```
See `docs/backend.md` before creating a Supabase project. Nothing here needs a paid plan to try.

The Quran text is not stored in git: `scripts/fetch_quran.sh` downloads it from tanzil.net (CI does this before the tests).

## Honest status

See [IMPLEMENTATION_STATUS.md](IMPLEMENTATION_STATUS.md) for what is built and tested, and [NEXT_STEPS.md](NEXT_STEPS.md) for what is left, including the checks that need a real phone.

## Policies
- [SECURITY.md](SECURITY.md)
- [PRIVACY.md](PRIVACY.md)
- [CHANGELOG.md](CHANGELOG.md)
