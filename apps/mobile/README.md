# Zahi Life — mobile app

Flutter app, Android first. See the repository README for the full picture.

- `lib/database` — Drift schema (`schema.drift`, 45 tables) and the encrypted database.
- `lib/core` — branding, money (integer minor units), dates, recurrence, feature flags, file encryption.
- `lib/features/*` — one folder per module (repository + screens).
- `lib/services` — notifications, geofences, speech, Android system settings.
- `android/app/src/main/kotlin` — geofence registration, boot receiver, system settings channel.
- `assets/l10n` — translations (`ur.json` is complete; other languages fall back to English).

```bash
flutter pub get
dart run build_runner build   # only after changing schema.drift
flutter analyze
flutter test
python3 ../../scripts/extract_strings.py --check assets/l10n/ur.json
```

Build-time options:
- `--dart-define=ZL_AI_PROXY_URL=https://...` turns on the option for online help with voice commands (still needs the `externalAI` flag, sign-in and the person's consent).
