# Next steps

Ordered by what unblocks the most.

## Needs Sajjad's yes
1. **Put the code on GitHub** (private repository). CI then builds the first debug APK and runs every test, including the Kotlin build that could not run here.
2. **Supabase project** (free tier is enough to start) if the admin panel should go live. Run the migration, create the first super admin row by hand, set up TOTP for that account.
3. **Google Play Console**: app listing, test products `zahi_life_premium_monthly`, `zahi_life_family_monthly`, `zahi_life_lifetime`, licence testers, service account for `verify-purchase`.
4. **AdMob account** only when ads should earn money. Until then the app keeps Google's test IDs.
5. **AI provider** for online command help, only if wanted. It costs money per request; keys go in Supabase secrets, never in the app.

## Engineering
1. Fix anything the first CI Android build reports (Kotlin, Gradle, plugin versions).
2. Install on a phone and run `docs/device-testing.md` end to end.
3. Fetch `app_config` in the app (flags + announcements), cache it, and apply `rollout_percent` with a random per-install bucket.
4. Embed an Urdu font (for example Noto Nastaliq Urdu, OFL licence) in PDF export.
5. Make runtime-built strings translatable (repeat descriptions such as "Every 3 days", vehicle reminder titles).
6. Automatic step counting (Android step sensor) behind the existing permission flow.
7. Account sign-in in the app (needed before cloud sync, purchase verification and the AI proxy can be used).
8. Translate Arabic, Hindi, Turkish, Spanish, French and Bengali (files are ready, currently fall back to English).
9. Final app icon and Play Store graphics.
10. Security review before the password vault is ever switched on.
