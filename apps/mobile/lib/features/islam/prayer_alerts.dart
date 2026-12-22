import '../reminders/reminder_planner.dart';
import 'islam_settings.dart';
import 'prayer_times.dart';

/// Plans prayer-time alerts for the next [days] days. Ids come from a fixed
/// range so the reminder sync never cancels them and re-planning replaces
/// them in place.
class PrayerAlerts {
  const PrayerAlerts._();
  static const baseId = 2100000000;
  static const days = 14;

  static int idFor(int dayOffset, Prayer p) => baseId + dayOffset * 10 + p.index;

  static final Set<int> reservedIds = {
    for (var d = 0; d < days; d++)
      for (final p in Prayer.values) idFor(d, p),
  };

  /// [title] gives the notification text for a prayer (already translated).
  static List<PlannedNotification> plan(IslamSettings s, DateTime now, String Function(Prayer p) title, String body) {
    final calc = s.calculator;
    if (calc == null || s.alerts.isEmpty) return const [];
    final out = <PlannedNotification>[];
    for (var d = 0; d < days; d++) {
      final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
      final times = calc.forDate(day);
      for (final p in s.alerts) {
        final at = times[p];
        if (!at.isAfter(now)) continue;
        out.add(PlannedNotification(
          id: idFor(d, p),
          reminderId: 'prayer:${p.name}',
          occurrence: at,
          fireAt: at,
          title: title(p),
          body: body,
          kind: 'prayer',
          payloadOverride: 'prayer|${p.name}',
        ));
      }
    }
    return out;
  }

  /// Cancels every prayer alert and schedules the current plan.
  static Future<int> sync(NotificationGateway gateway, IslamSettings s, String Function(Prayer p) title, String body,
      {DateTime? now}) async {
    final pending = await gateway.pendingIds();
    for (final id in pending.where(reservedIds.contains)) {
      await gateway.cancel(id);
    }
    final planned = plan(s, now ?? DateTime.now(), title, body);
    for (final n in planned) {
      await gateway.schedule(n);
    }
    return planned.length;
  }
}
