import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import 'prayer_times.dart';

/// What the user recorded for one prayer.
enum PrayerMark {
  onTime('o'),
  jamaat('j'),
  late('l'),
  missed('m'),
  excused('e');

  const PrayerMark(this.code);
  final String code;

  bool get prayed => this == onTime || this == jamaat || this == late;

  static PrayerMark? fromCode(String c) {
    for (final m in values) {
      if (m.code == c) return m;
    }
    return null;
  }
}

/// The five daily prayers, in order.
const fivePrayers = [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha];

/// The user's own record of prayers and fasts. Private to the phone. A prayer
/// is counted as missed only when the user says so; days left empty are never
/// turned into missed prayers.
class PrayerLog {
  const PrayerLog({this.days = const {}, this.qaza = const {}, this.fasts = const {}, this.qazaFasts = 0});

  /// yyyy-mm-dd to five letters (one per prayer, "-" when empty).
  final Map<String, String> days;

  /// Prayers still to be made up.
  final Map<Prayer, int> qaza;
  final Set<String> fasts;
  final int qazaFasts;

  static const _empty = '-----';

  PrayerMark? markOf(DateTime day, Prayer p) {
    final i = fivePrayers.indexOf(p);
    return i < 0 ? null : PrayerMark.fromCode((days[Dates.ymd(day)] ?? _empty)[i]);
  }

  int qazaOf(Prayer p) => qaza[p] ?? 0;
  int get qazaTotal => qaza.values.fold(0, (a, b) => a + b);
  bool fasted(DateTime day) => fasts.contains(Dates.ymd(day));

  /// Sets or clears one prayer. Marking it missed adds one to that prayer's
  /// make-up count; changing a missed one takes it off again.
  PrayerLog withMark(DateTime day, Prayer p, PrayerMark? mark) {
    final i = fivePrayers.indexOf(p);
    if (i < 0) return this;
    final old = markOf(day, p);
    if (old == mark) return this;
    final key = Dates.ymd(day);
    final s = (days[key] ?? _empty).split('');
    s[i] = mark?.code ?? '-';
    final nextDays = Map<String, String>.of(days);
    s.every((c) => c == '-') ? nextDays.remove(key) : nextDays[key] = s.join();
    var q = qazaOf(p);
    if (old == PrayerMark.missed) q--;
    if (mark == PrayerMark.missed) q++;
    return _copy(days: nextDays, qaza: _setQaza(p, q));
  }

  PrayerLog withQaza(Prayer p, int count) => _copy(qaza: _setQaza(p, count));

  PrayerLog withFast(DateTime day, bool on) {
    final f = {...fasts};
    on ? f.add(Dates.ymd(day)) : f.remove(Dates.ymd(day));
    return _copy(fasts: f);
  }

  PrayerLog withQazaFasts(int n) => _copy(qazaFasts: n.clamp(0, 99999));

  Map<Prayer, int> _setQaza(Prayer p, int n) => {...qaza, p: n.clamp(0, 99999)};

  PrayerLog _copy({Map<String, String>? days, Map<Prayer, int>? qaza, Set<String>? fasts, int? qazaFasts}) => PrayerLog(
        days: days ?? this.days,
        qaza: qaza ?? this.qaza,
        fasts: fasts ?? this.fasts,
        qazaFasts: qazaFasts ?? this.qazaFasts,
      );

  int prayedOn(DateTime day) => fivePrayers.where((p) => markOf(day, p)?.prayed ?? false).length;

  /// Prayers prayed from [from] up to (not including) [to].
  int prayedBetween(DateTime from, DateTime to) {
    var n = 0;
    for (var d = Dates.startOfDay(from); d.isBefore(to); d = DateTime(d.year, d.month, d.day + 1)) {
      n += prayedOn(d);
    }
    return n;
  }

  /// Every prayer that day was prayed or excused, and at least one was marked.
  bool complete(DateTime day) => fivePrayers.every((p) {
        final m = markOf(day, p);
        return m != null && m != PrayerMark.missed;
      });

  /// Full days in a row. Today counts once it is complete and does not break
  /// the run before that.
  int streak(DateTime today) {
    var d = Dates.startOfDay(today);
    if (!complete(d)) d = DateTime(d.year, d.month, d.day - 1);
    var n = 0;
    while (n < 36500 && complete(d)) {
      n++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return n;
  }

  Map<String, Object?> toJson() => {
        'days': days,
        'qaza': {for (final e in qaza.entries) if (e.value > 0) e.key.name: e.value},
        'fasts': fasts.toList()..sort(),
        'qazaFasts': qazaFasts,
      };

  factory PrayerLog.fromJson(Object? j) {
    if (j is! Map) return const PrayerLog();
    final dayRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    final markRe = RegExp(r'^[ojlme-]{5}$');
    return PrayerLog(
      days: {
        if (j['days'] is Map)
          for (final e in (j['days'] as Map).entries)
            if (e.key is String && e.value is String && dayRe.hasMatch(e.key as String) && markRe.hasMatch(e.value as String))
              e.key as String: e.value as String,
      },
      qaza: {
        if (j['qaza'] is Map)
          for (final p in fivePrayers)
            if ((j['qaza'] as Map)[p.name] case final int n when n > 0) p: n,
      },
      fasts: {
        if (j['fasts'] is List)
          for (final f in j['fasts'] as List)
            if (f is String && dayRe.hasMatch(f)) f,
      },
      qazaFasts: j['qazaFasts'] is int && (j['qazaFasts'] as int) > 0 ? j['qazaFasts'] as int : 0,
    );
  }
}

class PrayerLogNotifier extends AsyncNotifier<PrayerLog> {
  static const key = 'prayer_log';

  @override
  Future<PrayerLog> build() async {
    final raw = await ref.read(settingsRepoProvider).getRaw(key);
    if (raw == null) return const PrayerLog();
    try {
      return PrayerLog.fromJson(jsonDecode(raw));
    } catch (_) {
      return const PrayerLog();
    }
  }

  Future<void> change(PrayerLog Function(PrayerLog l) f) async {
    await future; // never save over data that has not been read yet
    final next = f(state.requireValue);
    state = AsyncData(next);
    await ref.read(settingsRepoProvider).setRaw(key, jsonEncode(next.toJson()));
  }
}

final prayerLogProvider = AsyncNotifierProvider<PrayerLogNotifier, PrayerLog>(PrayerLogNotifier.new);
