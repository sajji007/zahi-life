# Next steps

Ordered by what unblocks the most.

## Needs Sajjad's yes
1. **Admin panel online (later, decided 2026-12-15).** Supabase free plan for the data plus Cloudflare Pages free plan for the panel. Steps are in `docs/backend.md` and `docs/admin.md`. After that, set the GitHub repository variables `ZAHI_SUPABASE_URL` and `ZAHI_SUPABASE_ANON_KEY` (the public key) so new builds read the switches and messages.
1a. **Google Drive backup sign-in:** a free Google Cloud project with the Drive API on, an OAuth consent screen in testing mode with his Gmail as a test user, and an Android OAuth client for `pk.zahi.zahi_life` with the test key's SHA-1 `E4:3E:8B:FA:98:0E:8E:7C:73:3F:46:77:F0:03:93:A9:42:2B:F4:14`. A Play Store release needs a second Android client with the Play signing key's SHA-1.
2. **Google Play Console**: app listing, test products `zahi_life_premium_monthly`, `zahi_life_family_monthly`, `zahi_life_lifetime`, licence testers, service account for `verify-purchase`.
3. **AdMob account** only when ads should earn money. Until then the app keeps Google's test IDs.
4. **AI provider** for online command help, only if wanted. It costs money per request; keys go in Supabase secrets, never in the app.

## Engineering
1. Install the CI debug APK on a phone and run `docs/device-testing.md` end to end.
2. Apply `rollout_percent` from `app_config` with a random per-install bucket (fetching and caching are done).
3. Embed an Urdu font (for example Noto Nastaliq Urdu, OFL licence) in PDF export.
4. Make runtime-built strings translatable (repeat descriptions such as "Every 3 days", vehicle reminder titles).
5. Automatic step counting (Android step sensor) behind the existing permission flow.
6. Account sign-in in the app (needed before cloud sync, purchase verification and the AI proxy can be used).
7. Translate Arabic, Hindi, Turkish, Spanish, French and Bengali (files are ready, currently fall back to English).
8. Final app icon and Play Store graphics.
9. Security review before the password vault is ever switched on.
10. Before the Play Store: create the release key (`android/key.properties`, never committed), build an app bundle (`flutter build appbundle --release`), and update `docs/play-store/data-safety.md` if anything new sends data.
11. Hysab Kytab import, Urdu font in PDF export, family sharing (from the comparison list; not built yet).
