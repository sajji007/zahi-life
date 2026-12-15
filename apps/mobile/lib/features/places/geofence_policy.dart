/// Decides whether a geofence transition should produce a notification.
/// Mirrored in Kotlin (GeofenceRules.kt) because transitions can arrive while
/// the Flutter engine is not running; keep both in sync and tested.
class GeofencePolicy {
  const GeofencePolicy._();

  static const supportedRadii = [100, 150, 200, 300, 500, 1000];
  static const maxActiveGeofences = 90; // Android allows 100 per app; keep headroom.
  static const duplicateWindow = Duration(seconds: 90);

  /// Returns null when the alert should fire, otherwise the reason it is suppressed.
  static String? check({
    required DateTime now,
    required bool active,
    required bool oneTime,
    required int daysMask,
    int? windowStartMin,
    int? windowEndMin,
    required int cooldownMinutes,
    DateTime? lastTriggeredAt,
  }) {
    if (!active) return 'inactive';
    if (oneTime && lastTriggeredAt != null) return 'already_triggered';
    final dayBit = 1 << (now.weekday - 1); // Monday = bit 0
    if (daysMask & dayBit == 0) return 'day_not_selected';
    final minute = now.hour * 60 + now.minute;
    if (windowStartMin != null || windowEndMin != null) {
      final s = windowStartMin ?? 0, e = windowEndMin ?? 1439;
      final inside = s <= e ? (minute >= s && minute <= e) : (minute >= s || minute <= e); // overnight windows
      if (!inside) return 'outside_time_window';
    }
    if (lastTriggeredAt != null) {
      final since = now.difference(lastTriggeredAt);
      if (since < duplicateWindow) return 'duplicate';
      if (since < Duration(minutes: cooldownMinutes)) return 'cooldown';
    }
    return null;
  }

  static int maskFor(Iterable<int> isoWeekdays) => isoWeekdays.fold(0, (m, d) => m | (1 << (d - 1)));
  static List<int> daysFromMask(int mask) => [for (var d = 1; d <= 7; d++) if (mask & (1 << (d - 1)) != 0) d];

  static bool isValidRadius(int r) => r >= 100 && r <= 5000;
}
