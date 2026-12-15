# Backend (Supabase) — optional

The app works fully without it. The backend is for the admin panel, remote flags, announcements, purchase checks and the optional AI proxy.

## What it stores
Only settings and admin data: `admin_users`, `role_permissions`, `feature_flags`, `plans_config`, `announcements`, `admin_audit_log`, `purchases` (token hashes) and `ai_usage` (daily counts). No notes, money, health, documents or locations.

## Set up (needs approval before creating any account)
1. Create a Supabase project (free tier is enough to start). Turn off public sign-ups.
2. Run `backend/supabase/migrations/*.sql` in order (`supabase db push`).
3. Create the first admin account in Authentication, then in SQL: `insert into admin_users values ('<user uuid>', 'super_admin', now());`
4. Sign in to the panel and enrol an authenticator app (TOTP). Writes are refused until the session has passed it.
5. Deploy functions when needed: `supabase functions deploy verify-purchase ai-proxy`, then set secrets:
   - `PLAY_PACKAGE_NAME=pk.zahi.zahi_life`, `PLAY_SERVICE_ACCOUNT_JSON=...`
   - `AI_PROVIDER` only after choosing and approving a provider; `AI_DAILY_LIMIT` (default 20).

## The app's read path
`rpc/app_config(app_version)` is callable with the anon key and returns `{ flags: {key: bool}, announcements: [...] }`.

The app calls it on start and when it comes back to the screen, at most every 30 minutes, sending only its version. It keeps the last good answer, ignores anything that is not a known on/off switch or a short message, and falls back to built-in defaults when there is no backend. The address and the public anon key are build values:

```
flutter build apk --dart-define=ZAHI_SUPABASE_URL=https://<project>.supabase.co --dart-define=ZAHI_SUPABASE_ANON_KEY=<anon key>
```

In CI they come from the repository variables `ZAHI_SUPABASE_URL` and `ZAHI_SUPABASE_ANON_KEY`. The anon key is Supabase's public client key; never put the service-role key in the app.

Without a backend, switching a feature for everyone means shipping a new app version through the Play Store.

## Tests
`bash backend/supabase/tests/run_local.sh` creates a throwaway Postgres, adds a stand-in `auth` schema, runs the migration and checks the access rules (anonymous, normal user, support, super admin with and without second factor, locked flags, version gating, role changes).
