# Architecture

## Principles
- **Local first.** The phone's encrypted database is the source of truth. Every feature works with no network and no account.
- **Modules.** Each life area is a module under `lib/features/<name>` with a repository (data rules) and screens. A module can be hidden by the person or switched off with a feature flag without deleting data (`lib/app/modules.dart`).
- **Nothing saved without the person seeing it.** Voice commands always go through an editable preview for money and health; other commands can be undone.
- **Remote config is data, not code.** Flags are booleans for known keys only.

## Mobile layers
```
screens (Flutter widgets, Riverpod)            lib/features/*/..._screen(s).dart
   │ read/watch providers
repositories (validation, business rules)      lib/features/*/..._repository.dart
   │ Drift queries in transactions
AppDatabase (Drift, encrypted SQLite)          lib/database/schema.drift, app_database.dart
   │
services (notifications, geofences, speech, Android settings)   lib/services
   │ MethodChannel
Kotlin (GeofenceRegistrar, BootReceiver, SystemChannel)        android/app/src/main/kotlin
```
- State: Riverpod providers in `lib/app/providers.dart` and per module.
- Navigation: GoRouter in `lib/app/router.dart`.
- Money: integer minor units (`lib/core/money.dart`). Dates: Drift `DATETIME` as Unix seconds.
- IDs: UUID v4 on every row so records can be merged by a future sync.
- Deletion: soft delete (`deleted_at`) where a trash or undo exists.

## Voice and AI
`IntentEngine` normalises Urdu script, Roman Urdu and English, reads number words, dates ("kal", "parson", weekdays), times and amounts, and returns a `ParsedCommand` with `missing` fields and `assumptions`. `AiRouter` tries `LocalRuleProvider` first; `ProxyAiProvider` is used only for unrecognised text when the `externalAI` flag is on, a proxy URL was built in, the person is signed in and agreed, and the daily limit (`ai_usage`) allows it. Its JSON is validated and always shown in the preview.

## Monetization
`Plans` (`lib/features/monetization/plans.dart`) holds plan IDs and default prices. `BillingService` wraps `in_app_purchase` and stores entitlements locally with token hashes; server verification lives in `backend/supabase/functions/verify-purchase`. `PlanLimits` applies limits only when billing is switched on. Ads (`ads.dart`) need the flag, consent, a free plan and an allowed screen.

## Admin and backend
See `docs/backend.md` and `docs/admin.md`.
