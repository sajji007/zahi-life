import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/islam/islam_screens.dart';
import 'package:zahi_life/features/islam/islam_settings.dart';
import 'package:zahi_life/features/islam/prayer_alerts.dart';
import 'package:zahi_life/features/islam/prayer_times.dart';
import 'package:zahi_life/features/reminders/reminder_planner.dart';

class _FakeGateway implements NotificationGateway {
  final scheduled = <int, PlannedNotification>{};
  @override
  Future<void> cancel(int id) async => scheduled.remove(id);
  @override
  Future<Set<int>> pendingIds() async => {...scheduled.keys, 42};
  @override
  Future<void> schedule(PlannedNotification n) async => scheduled[n.id] = n;
}

void main() {
  const karachi = IslamSettings(place: 'Karachi', lat: 24.8607, lng: 67.0011, alerts: {Prayer.fajr, Prayer.maghrib});

  test('plans only chosen prayers, only in the future, for two weeks', () {
    final now = DateTime(2026, 12, 15, 12, 0);
    final plan = PrayerAlerts.plan(karachi, now, (p) => p.name, 'body');
    // today's fajr has passed, maghrib has not: 1 + 13 days x 2
    expect(plan.length, 27);
    expect(plan.every((n) => n.fireAt.isAfter(now)), isTrue);
    expect(plan.map((n) => n.id).toSet().length, plan.length);
    expect(plan.every((n) => PrayerAlerts.reservedIds.contains(n.id)), isTrue);
    expect(plan.first.payload, startsWith('prayer|'));
  });

  test('no location or no alerts plans nothing', () {
    expect(PrayerAlerts.plan(const IslamSettings(alerts: {Prayer.fajr}), DateTime.now(), (p) => '', ''), isEmpty);
    expect(PrayerAlerts.plan(const IslamSettings(lat: 24, lng: 67), DateTime.now(), (p) => '', ''), isEmpty);
  });

  test('sync replaces old prayer alerts and leaves other notifications alone', () async {
    final g = _FakeGateway();
    final now = DateTime(2026, 12, 15, 12, 0);
    await PrayerAlerts.sync(g, karachi, (p) => p.name, '', now: now);
    expect(g.scheduled.length, 27);
    await PrayerAlerts.sync(g, karachi.copyWith(alerts: {Prayer.isha}), (p) => p.name, '', now: now);
    expect(g.scheduled.length, 14);
    expect(g.scheduled.values.every((n) => n.title == 'isha'), isTrue);
  });

  test('settings survive a JSON round trip and reject bad values', () {
    final s = IslamSettings.fromJson(karachi.toJson());
    expect(s.place, 'Karachi');
    expect(s.alerts, {Prayer.fajr, Prayer.maghrib});
    final bad = IslamSettings.fromJson({'lat': 200, 'lng': 67, 'alerts': ['sunrise', 'nope'], 'hijriAdjust': 9});
    expect(bad.hasLocation, isFalse);
    expect(bad.alerts, isEmpty);
    expect(bad.hijriAdjust, 2);
  });

  group('compass heading', () {
    // Phone flat, screen up: gravity reads +z. Earth field points north and down.
    test('top of phone pointing north reads 0', () {
      expect(compassHeading([0, 0, 9.8], [0, 30, -40]), closeTo(0, 0.5));
    });
    test('top of phone pointing east reads 90', () {
      // north is now to the phone's left (-x)
      expect(compassHeading([0, 0, 9.8], [-30, 0, -40]), closeTo(90, 0.5));
    });
    test('top of phone pointing west reads 270', () {
      expect(compassHeading([0, 0, 9.8], [30, 0, -40]), closeTo(270, 0.5));
    });
    test('missing readings give null', () {
      expect(compassHeading(null, [1, 2, 3]), isNull);
      expect(compassHeading([0, 0, 0], [1, 2, 3]), isNull);
    });
  });

  test('hijri date for a known day', () {
    // 15 Dec 2026 is 6 Rajab 1448 in the Umm al-Qura table.
    final h = hijriFor(DateTime(2026, 12, 15), 0)!;
    expect(h.$2, 7);
    expect(h.$3, 1448);
    expect(hijriFor(DateTime(2026, 12, 15), 1)!.$1, h.$1 + 1);
  });
}
