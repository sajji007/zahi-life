import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import '../features/islam/islam_settings.dart';
import '../features/reminders/reminder_actions.dart';
import '../services/home_widget_service.dart';
import '../services/remote_config.dart';
import '../features/backup/drive_backup.dart';
import '../features/wellness/step_sync.dart';
import '../services/notification_service.dart';
import 'providers.dart';
import 'router.dart';
import '../features/assistant/listen_request.dart';
import '../features/daily/day_messages.dart';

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
  StreamSubscription<Uri?>? _widgetSub;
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
      try {
        _openWidgetLink(await HomeWidget.initiallyLaunchedFromHomeWidget());
        _widgetSub = HomeWidget.widgetClicked.listen(_openWidgetLink);
      } catch (_) {
        // no home screen widget support on this platform
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _widgetSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _housekeeping();
    if (state == AppLifecycleState.paused && ref.read(settingsProvider).onboarded) {
      ref.read(homeWidgetRefreshProvider)();
      ref.read(dayMessagesSyncProvider)();
    }
  }

  void _openWidgetLink(Uri? uri) {
    final route = routeForWidgetUri(uri);
    if (route == null || !ref.read(settingsProvider).onboarded) return;
    if (route.startsWith('/assistant?listen=1')) ref.read(listenRequestProvider.notifier).ask();
    ref.read(routerProvider).go(route);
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
      await ref.read(remoteConfigRefreshProvider)();
      await ref.read(prayerAlertSyncProvider)();
      await ref.read(dayMessagesSyncProvider)();
      await ref.read(stepSyncProvider)();
      await ref.read(homeWidgetRefreshProvider)();
      await ref.read(geofenceServiceProvider).importEvents();
      await ref.read(driveAutoBackupProvider)();
    } catch (_) {
      // Housekeeping problems show on the reminders health card instead.
    } finally {
      _running = false;
    }
  }
}
