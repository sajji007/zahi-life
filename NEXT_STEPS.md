# Next steps

Ordered by what unblocks the most.

## Needs Sajjad's yes
1. **Admin panel online (later, decided 2026-12-15).** Supabase free plan for the data plus Cloudflare Pages free plan for the panel. Steps are in `docs/backend.md` and `docs/admin.md`. After that, set the GitHub repository variables `ZAHI_SUPABASE_URL` and `ZAHI_SUPABASE_ANON_KEY` (the public key) so new builds read the switches and messages. The same backend turns on account sign-in, cloud copy and family sharing (switches `accountSignIn`, `cloudSync`, `familySync`); in Supabase Auth, the email template must include the 6-digit code (`{{ .Token }}`).
1a. **Google Drive backup sign-in:** a free Google Cloud project with the Drive API on, an OAuth consent screen in testing mode with his Gmail as a test user, and an Android OAuth client for `pk.zahi.zahi_life` with the test key's SHA-1 `E4:3E:8B:FA:98:0E:8E:7C:73:3F:46:77:F0:03:93:A9:42:2B:F4:14`. A Play Store release needs a second Android client with the Play signing key's SHA-1.
2. **Google Play Console**: app listing, test products `zahi_life_premium_monthly`, `zahi_life_family_monthly`, `zahi_life_lifetime`, licence testers, service account for `verify-purchase`.
3. **AdMob account** only when ads should earn money. Until then the app keeps Google's test IDs.
4. **AI provider** for online command help, only if wanted. It costs money per request; keys go in Supabase secrets, never in the app.

## Engineering
1. Install the 0.4.0 test APK on a phone and run `docs/device-testing.md` end to end (nothing has been tried on a phone yet).
1a. Ask a scholar to read the simple meanings of the 22 duas once (English and Urdu) before the Play Store release.
2. Try a real Hysab Kytab export file with the importer and adjust the column words if needed.
3. Live sync between a person's own phones (today a cloud copy is restored as a whole).
4. Translate Arabic, Hindi, Turkish, Spanish, French and Bengali (files are ready, currently fall back to English).
5. Play Store graphics (feature graphic, screenshots); the 512 px icon is in `docs/play-store/icon-512.png`.
6. Security review before the password vault is ever switched on.
7. Before the Play Store: create the release key (`android/key.properties`, never committed), build an app bundle (`flutter build appbundle --release`), make the repository private again, and update `docs/play-store/data-safety.md` (accounts, cloud copy and family sharing send locked data when switched on).
8. The test signing key in the repository is public while the repository is public: anyone could sign an app that installs over the test app. It is never used for Play Store releases.
