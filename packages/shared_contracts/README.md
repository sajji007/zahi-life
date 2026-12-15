# Shared contracts

Plain JSON files that the mobile app, the admin panel and the backend agree on.

- `feature_flags.json`: every flag key, its default and group. The mobile test `test/core/contracts_test.dart`, the admin test `src/lib/flags.test.ts` and the SQL seed in `backend/supabase/migrations` are checked against it.
- `plans.json`: plan ids, Play product ids and default PKR prices (minor units, so 19900 = PKR 199).
- `roles.json`: admin roles and their permissions.

Change a flag here first, then in `apps/mobile/lib/core/feature_flags.dart`, then in the migration seed.
