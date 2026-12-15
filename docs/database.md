# Database

The schema is in `apps/mobile/lib/database/schema.drift` (45 tables). Drift generates `app_database.g.dart`; after changing the schema run `dart run build_runner build` and add a migration step in `AppDatabase.migration`, increasing `currentSchemaVersion`.

Conventions
- Primary keys are UUID text.
- Money is `INTEGER` minor units with a `currency` column.
- `created_at`, `updated_at` and, where needed, `deleted_at` (soft delete).
- Foreign keys are on.
- `backups`, `settings` and security material are never exported to CSV.

Main groups
- App: `profiles`, `settings`, `module_preferences`, `audit_events`, `notification_history`.
- Money: `financial_accounts`, `transaction_categories`, `transactions`, `budgets`, `bills`, `subscriptions`, `debts`, `installments`, `savings_goals`.
- Planner: `task_categories`, `tasks`, `reminders`, `reminder_occurrences`.
- Notes: `notes`, `diary_entries`.
- Shopping: `shopping_lists`, `shopping_items`.
- Places: `saved_places`, `geofences`, `geofence_events`.
- Wellness: `water_logs`, `step_logs`, `sleep_logs`, `weight_logs`, `medication_schedules`, `medication_logs`, `wellness_records`.
- Habits and goals: `habits`, `habit_logs`, `goals`, `milestones`.
- Records: `family_members`, `vehicles`, `vehicle_services`, `home_inventory`, `warranties`.
- Documents: `documents` (path to an encrypted file, never the contents).
- Monetization: `entitlements`, `ai_usage`.
- Backups: `backups` (history only).

Backups export every table except `backups` as JSON inside an encrypted file; restore checks every table and column name against this schema before writing.
