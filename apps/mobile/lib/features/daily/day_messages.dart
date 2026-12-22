import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../reminders/reminder_planner.dart';
import 'day_agenda.dart';

/// Two short messages a day that keep the app useful: the plan in the morning
/// and "write down your day" at night. Off until the user turns them on.
class DayMessages {
  const DayMessages({this.asked = false, this.morning = false, this.evening = false, this.morningMin = 7 * 60 + 30, this.eveningMin = 21 * 60});

  /// The home screen offer was answered (either way).
  final bool asked;
  final bool morning, evening;
  final int morningMin, eveningMin;

  DayMessages copy({bool? asked, bool? morning, bool? evening, int? morningMin, int? eveningMin}) => DayMessages(
        asked: asked ?? this.asked,
        morning: morning ?? this.morning,
        evening: evening ?? this.evening,
        morningMin: morningMin ?? this.morningMin,
        eveningMin: eveningMin ?? this.eveningMin,
      );

  Map<String, Object?> toJson() => {'asked': asked, 'morning': morning, 'evening': evening, 'm': morningMin, 'e': eveningMin};
  factory DayMessages.fromJson(Object? j) {
    if (j is! Map) return const DayMessages();
    int min(Object? v, int d) => v is int && v >= 0 && v < 1440 ? v : d;
    return DayMessages(
        asked: j['asked'] == true, morning: j['morning'] == true, evening: j['evening'] == true, morningMin: min(j['m'], 450), eveningMin: min(j['e'], 1260));
  }

  static const baseId = 2100001000;
  static const days = 7;
  static final Set<int> reservedIds = {for (var i = 0; i < days * 2; i++) baseId + i};

  /// [title] and [body] get the day and whether it is the morning message.
  static Future<List<PlannedNotification>> plan(DayMessages s, DateTime now, String Function(bool morning) title,
      Future<String> Function(DateTime day, bool morning) body) async {
    final out = <PlannedNotification>[];
    for (var d = 0; d < days; d++) {
      for (final morning in [true, false]) {
        if (!(morning ? s.morning : s.evening)) continue;
        final m = morning ? s.morningMin : s.eveningMin;
        final at = DateTime(now.year, now.month, now.day + d, m ~/ 60, m % 60);
        if (!at.isAfter(now)) continue;
        out.add(PlannedNotification(
          id: baseId + d * 2 + (morning ? 0 : 1),
          reminderId: 'day',
          occurrence: at,
          fireAt: at,
          title: title(morning),
          body: await body(at, morning),
          kind: 'day',
          payloadOverride: morning ? 'day|m' : 'day|e',
        ));
      }
    }
    return out;
  }
}

/// Plans the next week again. Runs when the app opens or closes and when the
/// settings change, so the morning message matches what is planned.
Future<int> syncDayMessages(Ref ref) async {
  try {
    var s = await ref.read(dayMessagesProvider.future);
    if (!(await ref.read(flagsProvider.future)).daily) s = const DayMessages();
    final gateway = ref.read(notificationServiceProvider);
    for (final id in (await gateway.pendingIds()).where(DayMessages.reservedIds.contains)) {
      await gateway.cancel(id);
    }
    if (!s.morning && !s.evening) return 0;
    final l10n = await ref.read(l10nProvider.future);
    String tr(String t, [Map<String, Object?> a = const {}]) => l10n.tr(t, a);
    final name = ref.read(settingsProvider).displayName?.trim() ?? '';
    final agenda = AgendaRepository(ref.read(databaseProvider));
    final enabled = ref.read(enabledModulesProvider);
    final plan = await DayMessages.plan(
      s,
      DateTime.now(),
      (m) {
        final hello = m ? tr('Good morning') : tr('How was your day?');
        return name.isEmpty || !m ? hello : '$hello $name';
      },
      (day, m) async {
        if (!m) return tr('Take one minute: write today\'s expenses and tick what is done.');
        final c = await agenda.counts(day, on: (k) => moduleOn(enabled, k));
        final parts = [
          if (c.tasks > 0) tr('{n} tasks', {'n': c.tasks}),
          if (c.reminders > 0) tr('{n} reminders', {'n': c.reminders}),
          for (final b in c.bills.take(2)) tr('{name} bill due', {'name': b}),
        ];
        return parts.isEmpty ? tr('Nothing planned yet. Tap to plan your day.') : '${tr('Today')}: ${parts.join(' · ')}';
      },
    );
    for (final n in plan) {
      await gateway.schedule(n);
    }
    return plan.length;
  } catch (_) {
    return 0; // best effort, like prayer alerts
  }
}

class DayMessagesNotifier extends AsyncNotifier<DayMessages> {
  static const key = 'day_messages';

  @override
  Future<DayMessages> build() async {
    final raw = await ref.read(settingsRepoProvider).getRaw(key);
    if (raw == null) return const DayMessages();
    try {
      return DayMessages.fromJson(jsonDecode(raw));
    } catch (_) {
      return const DayMessages();
    }
  }

  Future<void> change(DayMessages Function(DayMessages s) f) async {
    await future;
    final next = f(state.requireValue);
    state = AsyncData(next);
    await ref.read(settingsRepoProvider).setRaw(key, jsonEncode(next.toJson()));
    await syncDayMessages(ref);
  }
}

final dayMessagesProvider = AsyncNotifierProvider<DayMessagesNotifier, DayMessages>(DayMessagesNotifier.new);
final dayMessagesSyncProvider = Provider<Future<int> Function()>((ref) => () => syncDayMessages(ref));

/// Null while unknown or not Android; false when Android delays reminders.
final exactAlarmsProvider = FutureProvider.autoDispose<bool?>((ref) => ref.watch(systemServiceProvider).canScheduleExactAlarms());
