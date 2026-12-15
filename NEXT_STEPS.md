# Next steps

Ordered by what unblocks the most.

## Needs Sajjad's yes
1. **Supabase project** (free tier is enough to start) if the admin panel should go live. Run the migration, create the first super admin row by hand, set up TOTP for that account.
2. **Google Play Console**: app listing, test products `zahi_life_premium_monthly`, `zahi_life_family_monthly`, `zahi_life_lifetime`, licence testers, service account for `verify-purchase`.
3. **AdMob account** only when ads should earn money. Until then the app keeps Google's test IDs.
4. **AI provider** for online command help, only if wanted. It costs money per request; keys go in Supabase secrets, never in the app.

## Engineering
1. Install the CI debug APK on a phone and run `docs/device-testing.md` end to end.
2. Fetch `app_config` in the app (flags + announcements), cache it, and apply `rollout_percent` with a random per-install bucket.
3. Embed an Urdu font (for example Noto Nastaliq Urdu, OFL licence) in PDF export.
4. Make runtime-built strings translatable (repeat descriptions such as "Every 3 days", vehicle reminder titles).
5. Automatic step counting (Android step sensor) behind the existing permission flow.
6. Account sign-in in the app (needed before cloud sync, purchase verification and the AI proxy can be used).
7. Translate Arabic, Hindi, Turkish, Spanish, French and Bengali (files are ready, currently fall back to English).
8. Final app icon and Play Store graphics.
9. Security review before the password vault is ever switched on.
