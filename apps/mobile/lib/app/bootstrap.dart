import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/islam/islam_settings.dart';
import '../features/reminders/reminder_actions.dart';
import '../services/notification_service.dart';
import 'providers.dart';
import 'router.dart';

final reminderActionHandlerProvider = Provider((ref) => ReminderActionHandler(
      db: ref.watch(databaseProvider),
      reminders: ref.watch(reminderRepoProvider),
      finance: ref.watch(financeRepoProvider),
      wellness: ref.watch(wellnessRepoProvider),
    ));

/// Background housekeeping that runs at start and each time the app comes
/// back to the foreground: apply notification button presses queued while the
/// app was closed, record missed reminders, re-plan notifications and pick up
/// geofence alerts from the Android side.
class AppLifecycleHooks extends ConsumerStatefulWidget {
  const AppLifecycleHooks({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<AppLifecycleHooks> createState() => _AppLifecycleHooksState();
}

class _AppLifecycleHooksState extends ConsumerState<AppLifecycleHooks> with WidgetsBindingObserver {
  StreamSubscription<NotificationAction>? _sub;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = ref.read(notificationServiceProvider).actions.listen(_onAction);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _housekeeping();
      final payload = await ref.read(notificationServiceProvider).launchPayload();
      if (payload != null) _openFor(payload);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _housekeeping();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  void _openFor(String payload) {
    if (!ref.read(settingsProvider).onboarded) return;
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) return;
    final router = ref.read(routerProvider);
    router.go(payload.startsWith('rem|')
        ? '/more/reminders'
        : payload.startsWith('prayer|')
            ? '/more/islam'
            : '/home');
  }

  Future<void> _onAction(NotificationAction a) async {
    if (a.action == 'open') {
      _openFor(a.payload);
      return;
    }
    try {
      if (await ref.read(reminderActionHandlerProvider).apply(a.action, a.payload, at: a.at)) {
        await ref.read(reminderSchedulerProvider).sync();
      }
    } catch (_) {
      // A bad payload must not crash the app.
    }
  }

  Future<void> _housekeeping() async {
    if (_running) return;
    _running = true;
    try {
      if (!ref.read(settingsProvider).onboarded) return;
      final notif = ref.read(notificationServiceProvider);
      final handler = ref.read(reminderActionHandlerProvider);
      for (final a in await notif.drainQueued()) {
        if (a.action == 'open') continue;
        try {
          await handler.apply(a.action, a.payload, at: a.at);
        } catch (_) {}
      }
      await notif.refreshExactAlarmState();
      await ref.read(reminderRepoProvider).recoverMissed();
      await ref.read(reminderSchedulerProvider).sync();
      await ref.read(prayerAlertSyncProvider)();
      await ref.read(geofenceServiceProvider).importEvents();
    } catch (_) {
      // Housekeeping problems show on the reminders health card instead.
    } finally {
      _running = false;
    }
  }
}
