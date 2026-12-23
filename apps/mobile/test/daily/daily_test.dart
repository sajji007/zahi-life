import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/app/app_settings.dart';
import 'package:zahi_life/app/bootstrap.dart';
import 'package:zahi_life/app/providers.dart';
import 'package:zahi_life/core/dates.dart';
import 'package:zahi_life/core/digits.dart';
import 'package:zahi_life/core/money.dart';
import 'package:zahi_life/core/recurrence.dart';
import 'package:zahi_life/database/app_database.dart';
import 'package:zahi_life/features/daily/daily_book.dart';
import 'package:zahi_life/features/daily/day_agenda.dart';
import 'package:zahi_life/features/daily/day_messages.dart';
import 'package:zahi_life/features/daily/dishes.dart';
import 'package:zahi_life/features/islam/prayer_alerts.dart';
import 'package:zahi_life/features/reminders/reminder_repository.dart';
import 'package:zahi_life/features/tasks/task_repository.dart';
import 'package:zahi_life/services/speech_service.dart';

import '../support/test_db.dart';

void main() {
  test('numbers from an Urdu keyboard are read', () {
    expect(readInt('۲۵۰'), 250);
    expect(readInt(' ١٢ '), 12);
    expect(readDouble('۲٫۵'), 2.5);
    expect(readDouble('2,5'), 2.5);
    expect(readDouble('abc'), isNull);
    expect(Money.parse('۱۲۰', 'PKR'), 12000);
  });

  test('speech errors become a reason the user can act on', () {
    expect(speechProblemFor('error_no_match'), SpeechProblem.nothingHeard);
    expect(speechProblemFor('error_speech_timeout'), SpeechProblem.nothingHeard);
    expect(speechProblemFor('error_network'), SpeechProblem.noInternet);
    expect(speechProblemFor('error_permission'), SpeechProblem.noPermission);
    expect(speechProblemFor('error_language_unavailable'), SpeechProblem.languageMissing);
  });

  group('deliveries', () {
    test('a new price does not change old days', () {
      var s = const Supply(id: 's', name: 'Milk', unit: 'L', qty: 2, rateMinor: 20000);
      s = s.mark(DateTime(2026, 12, 1), 2).mark(DateTime(2026, 12, 2), 0);
      s = s.copy(rateMinor: 22000).mark(DateTime(2026, 12, 3), 1.5);
      expect(s.monthQty('2026-12'), 3.5);
      expect(s.monthMinor('2026-12'), 2 * 20000 + 33000);
      expect(s.daysCame('2026-12'), 2);
      expect(s.daysOff('2026-12'), 1);
      // Correcting an old day keeps that day's price.
      expect(s.mark(DateTime(2026, 12, 1), 1).monthMinor('2026-12'), 20000 + 33000);
      expect(s.mark(DateTime(2026, 12, 1), null).on(DateTime(2026, 12, 1)), isNull);
    });
  });

  group('house staff', () {
    test('salary, days off and joining date', () {
      const w = Worker(id: 'w', name: 'Rani', salaryMinor: 3000000, joined: '2026-11-16', cutLeaves: true, freeLeaves: 1);
      expect(w.salaryFor(DateTime(2026, 10)), 0);
      expect(w.salaryFor(DateTime(2026, 11)), 1500000); // 15 of 30 days
      final x = w.mark(DateTime(2026, 12, 3), 1).mark(DateTime(2026, 12, 4), 1).mark(DateTime(2026, 12, 9), 0.5);
      expect(x.leavesIn('2026-12'), 2.5);
      expect(x.salaryFor(DateTime(2026, 12)), (3000000 * 29.5 / 31).round());
      expect(x.mark(DateTime(2026, 12, 3), 0).leavesIn('2026-12'), 1.5);
      expect(Worker.fromJson({...x.toJson(), 'cut': false})!.salaryFor(DateTime(2026, 12)), 3000000);
    });
  });

  group('meters', () {
    test('units, speed and the day the limit is crossed', () {
      Meter m = const Meter(id: 'm', name: 'Electricity', kind: 'electricity', limit: 200);
      m = m.add(const MeterReading('2026-12-01', 1000, bill: true))!;
      expect(m.used, 0);
      expect(m.perDay, isNull);
      m = m.add(const MeterReading('2026-12-11', 1080))!;
      expect(m.used, 80);
      expect(m.perDay, 8);
      expect(m.month, 240);
      expect(m.limitDay, DateTime(2026, 12, 26));
      expect(m.overLimit, isFalse);
      expect(m.add(const MeterReading('2026-12-12', 900)), isNull);
      expect(m.add(const MeterReading('2026-12-11', 1200))!.overLimit, isTrue);
      expect(m.add(const MeterReading('2026-12-20', 1150, bill: true))!.used, 0);
    });
  });

  test('a suggested dish was not cooked this week', () {
    final day = DateTime(2026, 12, 23);
    final b = DailyBook(meals: {for (var i = 1; i <= 5; i++) Dates.ymd(DateTime(2026, 12, 23 - i)): builtInDishes[i].name});
    for (var i = 0; i < 60; i++) {
      final d = b.suggest(day, random: math.Random(i), not: builtInDishes[0].name)!;
      expect(builtInDishes.indexOf(d), greaterThan(5));
    }
    for (final d in builtInDishes) {
      expect(d.items.length, d.urItems.length, reason: d.name);
    }
  });

  test('the book survives saving, and bad data is skipped', () {
    var b = DailyBook(
      supplies: [const Supply(id: 's', name: 'Milk', unit: 'L', qty: 1.5, rateMinor: 20000).mark(DateTime(2026, 12, 1), 1.5)],
      workers: [const Worker(id: 'w', name: 'Rani', salaryMinor: 100, joined: '2026-12-01').mark(DateTime(2026, 12, 2), 0.5)],
      meters: [const Meter(id: 'm', name: 'Gas', kind: 'gas').add(const MeterReading('2026-12-01', 5.5, bill: true))!],
      meals: {'2026-12-23': 'Saag'},
      dishes: [const Dish('Sajji', 'Sajji', ['Chicken'], ['Chicken'])],
    );
    final j = jsonEncode(b.toJson());
    b = DailyBook.fromJson(jsonDecode(j));
    expect(jsonEncode(b.toJson()), j);
    final bad = DailyBook.fromJson({
      'supplies': [1, {'id': 's'}, {'id': 's', 'name': 'x', 'days': {'no': [1, 2], '2026-12-01': 'x'}}],
      'workers': [{'id': 'w', 'name': 'n', 'joined': 'never'}],
      'meters': 'x',
      'meals': [1],
    });
    expect(bad.supplies.single.days, isEmpty);
    expect(bad.workers, isEmpty);
  });

  group('with the database', () {
    late AppDatabase db;
    late ProviderContainer c;
    setUp(() {
      db = openTestDb();
      c = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db), initialSettingsProvider.overrideWithValue(const AppSettings(onboarded: true))]);
    });
    tearDown(() async {
      c.dispose();
      await db.close();
    });

    Future<int> expenses() async => (await db.select(db.transactions).get()).where((t) => t.deletedAt == null).length;

    test('paying the milkman writes one expense, and undo removes it', () async {
      final n = c.read(dailyBookProvider.notifier);
      await n.saveSupply(const Supply(id: 's', name: 'Milk', unit: 'L', qty: 2, rateMinor: 20000));
      await n.markSupply('s', DateTime(2026, 12, 1), 2);
      await n.pay(supplyId: 's', month: '2026-12', amountMinor: 40000, note: 'Milk');
      var s = c.read(dailyBookProvider).requireValue.supplies.single;
      expect(s.totalDue, 0);
      expect(await expenses(), 1);
      await n.undoPayment(s.payments.single.id);
      s = c.read(dailyBookProvider).requireValue.supplies.single;
      expect(s.totalDue, 40000);
      expect(await expenses(), 0);
    });

    test('a task reminder follows the task', () async {
      var synced = 0;
      final repo = TaskRepository(db, onRemindersChanged: () async => synced++);
      final due = DateTime.now().add(const Duration(days: 1));
      final id = await repo.add(title: 'Fee', dueAt: due);
      await repo.setReminder(id, true);
      expect((await repo.reminderFor(id))!.status, 'active');
      expect(synced, 1);
      await repo.complete(id);
      expect((await repo.reminderFor(id))!.status, 'completed');
      await repo.reopen(id);
      expect((await repo.reminderFor(id))!.status, 'active');
      await repo.softDelete(id);
      expect((await repo.reminderFor(id))!.status, 'paused');
      await repo.restore(id);
      expect((await repo.reminderFor(id))!.status, 'active');
      await repo.setReminder(id, false);
      expect(await repo.reminderFor(id), isNull);
    });

    test('a repeating task passes its reminder to the next one', () async {
      final repo = TaskRepository(db);
      final due = DateTime.now().add(const Duration(hours: 5));
      final id = await repo.add(title: 'Plants', dueAt: due, recurrence: const RecurrenceRule(freq: RecurrenceFreq.daily));
      await repo.setReminder(id, true);
      final next = await repo.complete(id);
      expect(next, isNotNull);
      expect((await repo.reminderFor(next!))!.startAt.isAfter(due), isTrue);
    });

    test('"Done" on the notification finishes the task', () async {
      final repo = TaskRepository(db);
      final due = DateTime.now().add(const Duration(hours: 1));
      final id = await repo.add(title: 'Fee', dueAt: due);
      await repo.setReminder(id, true);
      final r = (await repo.reminderFor(id))!;
      await c.read(reminderActionHandlerProvider).apply('done', 'rem|${r.id}|${r.startAt.millisecondsSinceEpoch}');
      final t = await (db.select(db.tasks)..where((x) => x.id.equals(id))).getSingle();
      expect(t.status, 'done');
    });

    test('my day gathers every module once', () async {
      final now = DateTime(2026, 12, 23, 14);
      final reminders = ReminderRepository(db);
      final med = await reminders.create(title: 'Panadol', startAt: DateTime(2026, 12, 20, 9), kind: 'medication', recurrence: const RecurrenceRule(freq: RecurrenceFreq.daily));
      await db.customStatement("update reminders set created_at = ${DateTime(2026, 12, 20, 8).millisecondsSinceEpoch ~/ 1000}");
      final tasks = TaskRepository(db);
      await tasks.add(title: 'Old', dueAt: DateTime(2026, 12, 21, 10));
      await tasks.add(title: 'Whole day', dueAt: DateTime(2026, 12, 23));
      await tasks.add(title: 'Next week', dueAt: DateTime(2026, 12, 30));
      final book = DailyBook(supplies: [const Supply(id: 's', name: 'Milk', unit: 'L', qty: 1, rateMinor: 1).mark(now, 1)]);
      final repo = AgendaRepository(db);
      final day = await repo.load(book, now: now);
      expect([for (final i in day.items) i.title], ['Old', 'Whole day', 'Panadol', 'Milk']);
      expect(day.items[0].late, isTrue);
      expect(day.items[1].late, isFalse);
      expect(day.items[2].late, isTrue);
      expect(day.done, 1);
      await c.read(reminderActionHandlerProvider).apply('taken', day.items[2].payload);
      final after = await repo.load(book, now: now);
      expect(after.items.firstWhere((i) => i.id == med).done, isTrue);
      expect((await repo.load(book, now: now, on: (m) => m == 'daily')).items.single.title, 'Milk');
      expect((await repo.counts(DateTime(2026, 12, 30))).tasks, 1);
      expect((await repo.counts(DateTime(2026, 12, 30))).reminders, 1);
    });
  });

  test('daily messages: only future ones, own ids', () async {
    final now = DateTime(2026, 12, 23, 12);
    Future<String> body(DateTime d, bool m) async => 'x';
    final on = await DayMessages.plan(const DayMessages(morning: true, evening: true), now, (m) => 'T', body);
    expect(on.length, 13); // this morning has passed
    expect(on.every((n) => n.fireAt.isAfter(now)), isTrue);
    expect(on.map((n) => n.id).toSet().length, 13);
    expect(DayMessages.reservedIds.containsAll(on.map((n) => n.id)), isTrue);
    expect(DayMessages.reservedIds.intersection(PrayerAlerts.reservedIds), isEmpty);
    expect(await DayMessages.plan(const DayMessages(), now, (m) => 'T', body), isEmpty);
    final s = DayMessages.fromJson(jsonDecode(jsonEncode(const DayMessages(asked: true, evening: true, eveningMin: 1300).toJson())));
    expect((s.asked, s.morning, s.evening, s.eveningMin), (true, false, true, 1300));
  });
}
