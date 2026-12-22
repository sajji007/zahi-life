import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import 'prayer_alerts.dart';
import 'prayer_times.dart';

/// A city with coordinates, so prayer times work without GPS.
class City {
  const City(this.name, this.lat, this.lng);
  final String name;
  final double lat;
  final double lng;
}

/// Major cities in Pakistan (approximate city-centre coordinates).
const pakistanCities = <City>[
  City('Karachi', 24.8607, 67.0011),
  City('Lahore', 31.5204, 74.3587),
  City('Islamabad', 33.6844, 73.0479),
  City('Rawalpindi', 33.5651, 73.0169),
  City('Faisalabad', 31.4504, 73.1350),
  City('Multan', 30.1575, 71.5249),
  City('Peshawar', 34.0151, 71.5249),
  City('Quetta', 30.1798, 66.9750),
  City('Hyderabad', 25.3960, 68.3578),
  City('Gujranwala', 32.1877, 74.1945),
  City('Sialkot', 32.4945, 74.5229),
  City('Bahawalpur', 29.3956, 71.6836),
  City('Bahawalnagar', 29.9987, 73.2536),
  City('Khairpur Tamewali', 29.5806, 72.2361),
  City('Sargodha', 32.0836, 72.6711),
  City('Sukkur', 27.7052, 68.8574),
  City('Larkana', 27.5570, 68.2264),
  City('Rahim Yar Khan', 28.4202, 70.2952),
  City('Sahiwal', 30.6682, 73.1114),
  City('Dera Ghazi Khan', 30.0459, 70.6403),
  City('Mardan', 34.1986, 72.0404),
  City('Abbottabad', 34.1688, 73.2215),
  City('Muzaffarabad', 34.3700, 73.4711),
  City('Gilgit', 35.9208, 74.3089),
];

class IslamSettings {
  const IslamSettings({
    this.place,
    this.lat,
    this.lng,
    this.method = CalcMethod.karachi,
    this.school = AsrSchool.hanafi,
    this.hijriAdjust = 0,
    this.alerts = const {},
    this.tasbeehCount = 0,
    this.tasbeehTarget = 33,
  });

  final String? place;
  final double? lat;
  final double? lng;
  final CalcMethod method;
  final AsrSchool school;
  final int hijriAdjust; // -2..2 days, to match the local moon sighting
  final Set<Prayer> alerts;
  final int tasbeehCount;
  final int tasbeehTarget;

  bool get hasLocation => lat != null && lng != null;

  PrayerCalculator? get calculator =>
      hasLocation ? PrayerCalculator(latitude: lat!, longitude: lng!, method: method, school: school) : null;

  IslamSettings copyWith({
    String? place,
    double? lat,
    double? lng,
    CalcMethod? method,
    AsrSchool? school,
    int? hijriAdjust,
    Set<Prayer>? alerts,
    int? tasbeehCount,
    int? tasbeehTarget,
  }) =>
      IslamSettings(
        place: place ?? this.place,
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
        method: method ?? this.method,
        school: school ?? this.school,
        hijriAdjust: hijriAdjust ?? this.hijriAdjust,
        alerts: alerts ?? this.alerts,
        tasbeehCount: tasbeehCount ?? this.tasbeehCount,
        tasbeehTarget: tasbeehTarget ?? this.tasbeehTarget,
      );

  Map<String, Object?> toJson() => {
        'place': place,
        'lat': lat,
        'lng': lng,
        'method': method.name,
        'school': school.name,
        'hijriAdjust': hijriAdjust,
        'alerts': [for (final a in alerts) a.name],
        'tasbeehCount': tasbeehCount,
        'tasbeehTarget': tasbeehTarget,
      };

  factory IslamSettings.fromJson(Map<String, Object?> j) {
    T pick<T extends Enum>(List<T> values, Object? v, T d) => values.firstWhere((e) => e.name == v, orElse: () => d);
    double? num_(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
    final lat = num_(j['lat']), lng = num_(j['lng']);
    final okLoc = lat != null && lng != null && lat.abs() <= 90 && lng.abs() <= 180;
    return IslamSettings(
      place: j['place'] is String ? j['place'] as String : null,
      lat: okLoc ? lat : null,
      lng: okLoc ? lng : null,
      method: pick(CalcMethod.values, j['method'], CalcMethod.karachi),
      school: pick(AsrSchool.values, j['school'], AsrSchool.hanafi),
      hijriAdjust: j['hijriAdjust'] is int ? (j['hijriAdjust'] as int).clamp(-2, 2) : 0,
      alerts: {
        if (j['alerts'] is List)
          for (final a in j['alerts'] as List)
            for (final p in Prayer.values)
              if (p.name == a && p != Prayer.sunrise) p,
      },
      tasbeehCount: j['tasbeehCount'] is int ? (j['tasbeehCount'] as int).clamp(0, 1000000) : 0,
      tasbeehTarget: j['tasbeehTarget'] is int ? (j['tasbeehTarget'] as int).clamp(1, 10000) : 33,
    );
  }
}

class IslamSettingsNotifier extends AsyncNotifier<IslamSettings> {
  static const key = 'islam_settings';

  @override
  Future<IslamSettings> build() async {
    final raw = await ref.read(settingsRepoProvider).getRaw(key);
    if (raw == null) return const IslamSettings();
    try {
      final m = jsonDecode(raw);
      return m is Map<String, Object?> ? IslamSettings.fromJson(m) : const IslamSettings();
    } catch (_) {
      return const IslamSettings();
    }
  }

  Future<void> change(IslamSettings Function(IslamSettings s) f, {bool resyncAlerts = true}) async {
    await future; // never save over settings that have not been read yet
    final next = f(state.requireValue);
    state = AsyncData(next);
    await ref.read(settingsRepoProvider).setRaw(key, jsonEncode(next.toJson()));
    if (resyncAlerts) await syncPrayerAlerts(ref);
  }
}

/// Prayer names, translated. Each literal sits in a tr() call so the Urdu
/// coverage test can find it.
String prayerName(String Function(String) tr, Prayer p) => switch (p) {
      Prayer.fajr => tr('Fajr'),
      Prayer.sunrise => tr('Sunrise'),
      Prayer.dhuhr => tr('Dhuhr'),
      Prayer.asr => tr('Asr'),
      Prayer.maghrib => tr('Maghrib'),
      Prayer.isha => tr('Isha'),
    };

/// Re-plans the prayer alerts for the next week. Called when the settings
/// change and on every app start, so alerts never run out.
Future<int> syncPrayerAlerts(Ref ref) async {
  try {
    var s = await ref.read(islamSettingsProvider.future);
    // When the admin switches the prayer module off, or the user hides it,
    // the alerts stop too.
    final flags = await ref.read(flagsProvider.future);
    final mods = await ref.read(settingsRepoProvider).modules();
    final userOn = mods.any((m) => m.key == 'islam' && m.enabled);
    if (!flags.islam || !userOn) s = const IslamSettings();
    final l10n = await ref.read(l10nProvider.future);
    String tr(String t) => l10n.tr(t);
    return await PrayerAlerts.sync(
      ref.read(notificationServiceProvider),
      s,
      (p) => tr('Time for {prayer}').replaceAll('{prayer}', prayerName(tr, p)),
      tr('Tap to see today\'s prayer times.'),
    );
  } catch (_) {
    return 0; // alerts are best effort; the screen shows the times anyway
  }
}

final prayerAlertSyncProvider = Provider<Future<int> Function()>((ref) => () => syncPrayerAlerts(ref));

final islamSettingsProvider = AsyncNotifierProvider<IslamSettingsNotifier, IslamSettings>(IslamSettingsNotifier.new);
