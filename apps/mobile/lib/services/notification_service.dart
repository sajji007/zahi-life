import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../features/reminders/reminder_planner.dart';

/// A notification button press, kept until the app can apply it to the database.
class NotificationAction {
  const NotificationAction(this.action, this.payload, this.at);
  final String action; // done, snooze, taken, paid, skip, open
  final String payload;
  final DateTime at;

  Map<String, Object> toJson() => {'a': action, 'p': payload, 't': at.millisecondsSinceEpoch};
  static NotificationAction? fromJson(Object? j) {
    if (j is! Map) return null;
    final a = j['a'], p = j['p'], t = j['t'];
    if (a is! String || p is! String || t is! int) return null;
    return NotificationAction(a, p, DateTime.fromMillisecondsSinceEpoch(t));
  }
}

const _queueKey = 'zl_pending_notification_actions';

/// Runs in a background isolate when a notification button is pressed while
/// the app is closed. It only queues the action; the app applies it to the
/// database the next time it starts or resumes (one database writer).
@pragma('vm:entry-point')
Future<void> notificationBackgroundHandler(NotificationResponse r) async {
  await NotificationService.enqueue(r);
}

class NotificationChannels {
  static const reminders = AndroidNotificationChannel('reminders', 'Reminders',
      description: 'Your reminders, tasks and bills', importance: Importance.high);
  static const medicine = AndroidNotificationChannel('medicine', 'Medicine reminders',
      description: 'Medicine times you set', importance: Importance.max);
  static const prayer = AndroidNotificationChannel('prayer', 'Prayer times',
      description: 'Alerts at the prayer times you choose', importance: Importance.high);
  static const general = AndroidNotificationChannel('general', 'General',
      description: 'Daily briefing and app notices', importance: Importance.defaultImportance);
}

/// flutter_local_notifications implementation of [NotificationGateway].
/// Delivery time is best effort: Android may delay alarms when exact alarms
/// are not allowed or battery saving is strict. The app never promises exact
/// delivery.
class NotificationService implements NotificationGateway {
  NotificationService({FlutterLocalNotificationsPlugin? plugin}) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();
  final FlutterLocalNotificationsPlugin _plugin;
  final _actions = StreamController<NotificationAction>.broadcast();
  bool _ready = false;
  bool _exactAllowed = false;

  Stream<NotificationAction> get actions => _actions.stream;
  bool get exactAllowed => _exactAllowed;

  static bool get _supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android ||
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> init() async {
    if (_ready || !_supported) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Unknown zone name: keep UTC-based local; times are still converted from DateTime.
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_zl'),
        iOS: DarwinInitializationSettings(
            requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
      onDidReceiveNotificationResponse: (r) {
        final p = r.payload;
        if (p == null) return;
        _actions.add(NotificationAction(r.actionId ?? 'open', p, DateTime.now()));
      },
      onDidReceiveBackgroundNotificationResponse: notificationBackgroundHandler,
    );
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      for (final c in const [NotificationChannels.reminders, NotificationChannels.medicine, NotificationChannels.prayer, NotificationChannels.general]) {
        await android.createNotificationChannel(c);
      }
      _exactAllowed = await android.canScheduleExactNotifications() ?? false;
    }
    _ready = true;
  }

  /// Payload of the notification that opened the app, if any.
  Future<String?> launchPayload() async {
    if (!_supported || !_ready) return null;
    final d = await _plugin.getNotificationAppLaunchDetails();
    return (d?.didNotificationLaunchApp ?? false) ? d?.notificationResponse?.payload : null;
  }

  /// Asked when the user first needs a notification. Never throws: a refused
  /// or repeated question must not stop a form from saving.
  Future<bool> requestPermission() async {
    if (!_supported || !_ready) return false;
    try {
      return await _ask();
    } catch (_) {
      return false;
    }
  }

  Future<bool> _ask() async {
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, sound: true, badge: true) ?? false;
  }

  Future<bool> refreshExactAlarmState() async {
    if (!_ready) return _exactAllowed;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    _exactAllowed = await android?.canScheduleExactNotifications() ?? false;
    return _exactAllowed;
  }

  @override
  Future<Set<int>> pendingIds() async {
    if (!_ready) return {};
    final list = await _plugin.pendingNotificationRequests();
    return {for (final p in list) p.id};
  }

  @override
  Future<void> cancel(int id) async {
    if (!_ready) return;
    await _plugin.cancel(id: id);
  }

  Future<void> cancelAll() async {
    if (!_ready) return;
    await _plugin.cancelAll();
  }

  List<AndroidNotificationAction> _buttons(String kind) => switch (kind) {
        'medication' => const [
            AndroidNotificationAction('taken', 'Taken', showsUserInterface: false, cancelNotification: true),
            AndroidNotificationAction('snooze', 'Snooze 10 min', cancelNotification: true),
            AndroidNotificationAction('skip', 'Skip', cancelNotification: true),
          ],
        'bill' => const [
            AndroidNotificationAction('paid', 'Paid', showsUserInterface: true, cancelNotification: true),
            AndroidNotificationAction('snooze', 'Snooze 10 min', cancelNotification: true),
            AndroidNotificationAction('open', 'Open', showsUserInterface: true, cancelNotification: true),
          ],
        'prayer' || 'day' => const [],
        _ => const [
            AndroidNotificationAction('done', 'Done', cancelNotification: true),
            AndroidNotificationAction('snooze', 'Snooze 10 min', cancelNotification: true),
            AndroidNotificationAction('open', 'Open', showsUserInterface: true, cancelNotification: true),
          ],
      };

  @override
  Future<void> schedule(PlannedNotification n) async {
    if (!_ready) return;
    final channel = switch (n.kind) {
      'medication' => NotificationChannels.medicine,
      'prayer' => NotificationChannels.prayer,
      'day' => NotificationChannels.general,
      _ => NotificationChannels.reminders,
    };
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channel.id,
        channel.name,
        channelDescription: channel.description,
        importance: channel.importance,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        actions: _buttons(n.kind),
      ),
      iOS: const DarwinNotificationDetails(),
    );
    await _plugin.zonedSchedule(
      id: n.id,
      scheduledDate: tz.TZDateTime.from(n.fireAt, tz.local),
      notificationDetails: details,
      androidScheduleMode: _exactAllowed ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
      title: n.title,
      body: n.body,
      payload: n.payload,
    );
  }

  Future<void> showNow(int id, String title, String body, {String? payload}) async {
    if (!_ready) return;
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      payload: payload,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(NotificationChannels.general.id, NotificationChannels.general.name),
        iOS: const DarwinNotificationDetails(),
      ),
    );
  }

  static Future<void> enqueue(NotificationResponse r) async {
    if (r.payload == null) return;
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_queueKey) ?? [];
    list.add(jsonEncode(NotificationAction(r.actionId ?? 'open', r.payload!, DateTime.now()).toJson()));
    await prefs.setStringList(_queueKey, list.length > 200 ? list.sublist(list.length - 200) : list);
  }

  /// Actions pressed while the app was closed, oldest first. Clears the queue.
  Future<List<NotificationAction>> drainQueued() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final list = prefs.getStringList(_queueKey) ?? [];
    await prefs.remove(_queueKey);
    return [for (final s in list) ?_decode(s)];
  }

  static NotificationAction? _decode(String s) {
    try {
      return NotificationAction.fromJson(jsonDecode(s));
    } catch (_) {
      return null;
    }
  }

  void dispose() => _actions.close();
}
