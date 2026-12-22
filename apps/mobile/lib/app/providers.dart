import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/feature_flags.dart';
import '../core/runtime_text.dart' as rt;
import '../database/app_database.dart';
import '../features/assistant/command_executor.dart';
import '../features/finance/finance_repository.dart';
import '../features/islam/prayer_alerts.dart';
import '../features/notes/notes_repository.dart';
import '../features/places/places_repository.dart';
import '../features/reminders/reminder_planner.dart';
import '../features/reminders/reminder_repository.dart';
import '../features/shopping/shopping_repository.dart';
import '../features/tasks/task_repository.dart';
import '../features/wellness/wellness_repository.dart';
import '../localization/l10n.dart';
import '../services/speech_service.dart';
import '../services/geofence_service.dart';
import '../services/notification_service.dart';
import '../services/system_service.dart';
import 'app_settings.dart';
import 'modules.dart';
import '../features/daily/day_messages.dart';

/// Overridden in main() with the opened database.
final databaseProvider = Provider<AppDatabase>((ref) => throw UnimplementedError('databaseProvider not overridden'));

/// Overridden in main() with settings read before the first frame.
final initialSettingsProvider = Provider<AppSettings>((ref) => const AppSettings());

/// Overridden in main(); tests use a fake gateway.
final notificationServiceProvider = Provider<NotificationService>((ref) => NotificationService());

final settingsRepoProvider = Provider((ref) => SettingsRepository(ref.watch(databaseProvider)));
final financeRepoProvider = Provider((ref) => FinanceRepository(ref.watch(databaseProvider)));
final taskRepoProvider = Provider((ref) => TaskRepository(ref.watch(databaseProvider), onRemindersChanged: () => syncReminders(ref)));
final notesRepoProvider = Provider((ref) => NotesRepository(ref.watch(databaseProvider)));
final shoppingRepoProvider =
    Provider((ref) => ShoppingRepository(ref.watch(databaseProvider), ref.watch(financeRepoProvider)));
final reminderRepoProvider = Provider((ref) => ReminderRepository(ref.watch(databaseProvider)));
final placesRepoProvider = Provider((ref) => PlacesRepository(ref.watch(databaseProvider)));
final wellnessRepoProvider = Provider((ref) => WellnessRepository(ref.watch(databaseProvider)));
final systemServiceProvider = Provider((ref) => SystemService());
final geofenceServiceProvider = Provider((ref) => GeofenceService(ref.watch(placesRepoProvider)));

final reminderSchedulerProvider = Provider((ref) {
  final l10n = ref.watch(l10nProvider).value;
  return ReminderScheduler(ref.watch(reminderRepoProvider), ref.watch(notificationServiceProvider),
      reservedIds: {...PrayerAlerts.reservedIds, ...DayMessages.reservedIds},
      localizeTitle: l10n == null ? null : (t) => rt.localizeTitle(t, l10n.tr));
});

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.read(initialSettingsProvider);

  Future<void> update(AppSettings Function(AppSettings s) change) async {
    state = change(state);
    await ref.read(settingsRepoProvider).save(state);
  }

  /// Re-reads settings from the database (after a restore).
  Future<void> reload() async => state = await ref.read(settingsRepoProvider).load();
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

final l10nProvider = FutureProvider<L10n>((ref) => L10n.load(ref.watch(settingsProvider.select((s) => s.language))));

final modulesProvider = StreamProvider((ref) => ref.watch(settingsRepoProvider).watchModules());

/// Feature flags: local defaults plus a validated, cached remote document.
final flagsProvider = FutureProvider<FeatureFlags>((ref) async {
  final raw = await ref.watch(settingsRepoProvider).getRaw('remote_flags');
  return FeatureFlags.fromRemote(raw);
});

/// Re-plans OS notifications from the reminder table. Safe to call often.
Future<void> syncReminders(Ref ref) async {
  try {
    await ref.read(reminderSchedulerProvider).sync();
  } catch (_) {
    // Scheduling problems are surfaced on the Reminders screen health card.
  }
}

final commandExecutorProvider = Provider((ref) => CommandExecutor(
      finance: ref.watch(financeRepoProvider),
      tasks: ref.watch(taskRepoProvider),
      notes: ref.watch(notesRepoProvider),
      shopping: ref.watch(shoppingRepoProvider),
      reminders: ref.watch(reminderRepoProvider),
      places: ref.watch(placesRepoProvider),
      wellness: ref.watch(wellnessRepoProvider),
      onRemindersChanged: () async {
        // A reminder made by voice needs the permission just like a typed one.
        await ref.read(notificationServiceProvider).requestPermission();
        await syncReminders(ref);
      },
      onGeofencesChanged: () async {
        await ref.read(geofenceServiceProvider).syncWithOs();
      },
    ));

final speechServiceProvider = Provider((ref) => SpeechService());

/// Modules the user turned on, that exist, and whose feature flag is on, in
/// the user's order.
final enabledModulesProvider = Provider<List<ModuleDef>>((ref) {
  final states = ref.watch(modulesProvider).value ?? const <ModuleState>[];
  final flags = (ref.watch(flagsProvider).value ?? FeatureFlags.defaults).toMap();
  return [
    for (final s in states)
      if (s.enabled)
        if (Modules.byKey(s.key) case final m?)
          if (m.ready && (m.flag == null || (flags[m.flag] ?? true))) m,
  ];
});

bool moduleOn(List<ModuleDef> enabled, String key) => enabled.any((m) => m.key == key);
