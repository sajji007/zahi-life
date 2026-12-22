import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/core/recurrence.dart';
import 'package:zahi_life/features/reminders/reminder_planner.dart';
import 'package:zahi_life/features/reminders/reminder_repository.dart';

import '../support/test_db.dart';

class FakeGateway implements NotificationGateway {
  final Map<int, PlannedNotification> pending = {};
  int scheduleCalls = 0;
  @override
  Future<void> cancel(int id) async => pending.remove(id);
  @override
  Future<Set<int>> pendingIds() async => pending.keys.toSet();
  @override
  Future<void> schedule(PlannedNotification n) async {
    scheduleCalls++;
    pending[n.id] = n;
  }
}

void main() {
  late ReminderRepository repo;
  late FakeGateway gw;
  late ReminderScheduler scheduler;
  final now = DateTime(2025, 12, 15, 8);

  setUp(() {
    repo = ReminderRepository(openTestDb());
    gw = FakeGateway();
    scheduler = ReminderScheduler(repo, gw);
  });
  tearDown(() => repo.db.close());

  test('one-time reminder schedules once; re-sync never duplicates', () async {
    await repo.create(title: 'Doctor', startAt: DateTime(2025, 12, 16, 9), now: now);
    final r1 = await scheduler.sync(now: now);
    expect(r1.scheduled, 1);
    final r2 = await scheduler.sync(now: now);
    expect(r2.scheduled, 0);
    expect(gw.pending.length, 1);
    expect(gw.scheduleCalls, 1);
  });

  test('multiple alerts per occurrence', () async {
    await repo.create(title: 'Flight', startAt: DateTime(2025, 12, 16, 9), alertOffsets: [0, 60, 1440], now: now);
    await scheduler.sync(now: now);
    final fires = gw.pending.values.map((p) => p.fireAt).toList()..sort();
    expect(fires, [DateTime(2025, 12, 15, 9), DateTime(2025, 12, 16, 8), DateTime(2025, 12, 16, 9)]);
  });

  test('daily reminder fills the horizon up to the per-reminder cap', () async {
    await repo.create(title: 'Medicine', kind: 'medication', startAt: DateTime(2025, 12, 1, 22), recurrence: RecurrenceRule.daily, now: now);
    await scheduler.sync(now: now);
    expect(gw.pending.length, const ReminderPlanner().maxPerReminder);
    expect(gw.pending.values.every((p) => p.fireAt.hour == 22), isTrue);
    expect(gw.pending.values.first.body, isNull); // medication details are not shown on lock screen
  });

  test('done removes that occurrence; delete cancels everything', () async {
    final id = await repo.create(title: 'Pay rent', startAt: DateTime(2025, 12, 15, 10), recurrence: RecurrenceRule.monthly, now: now);
    await scheduler.sync(now: now);
    final first = gw.pending.values.first;
    await repo.recordOccurrence(id, first.occurrence, 'paid', at: now);
    await scheduler.sync(now: now);
    expect(gw.pending.values.any((p) => p.occurrence == first.occurrence), isFalse);
    final daily = await repo.create(title: 'Walk', startAt: DateTime(2025, 12, 15, 18), recurrence: RecurrenceRule.daily, now: now);
    await scheduler.sync(now: now);
    expect(gw.pending, isNotEmpty);
    await repo.softDelete(id);
    await repo.softDelete(daily);
    final res = await scheduler.sync(now: now);
    expect(gw.pending, isEmpty);
    expect(res.cancelled, greaterThan(0));
  });

  test('one-time reminder completes after done; repeated taps are idempotent', () async {
    final id = await repo.create(title: 'Call', startAt: DateTime(2025, 12, 15, 9), now: now);
    await repo.recordOccurrence(id, DateTime(2025, 12, 15, 9), 'done');
    await repo.recordOccurrence(id, DateTime(2025, 12, 15, 9), 'done');
    expect((await repo.occurrencesFor(id)).length, 1);
    expect((await repo.byId(id))!.status, 'completed');
  });

  test('snooze reschedules 10 minutes later', () async {
    final id = await repo.create(title: 'Tea', startAt: DateTime(2025, 12, 15, 8, 5), now: now);
    await repo.snooze(id, DateTime(2025, 12, 15, 8, 5), now: DateTime(2025, 12, 15, 8, 5));
    await scheduler.sync(now: DateTime(2025, 12, 15, 8, 6));
    expect(gw.pending.values.single.fireAt, DateTime(2025, 12, 15, 8, 15));
  });

  test('skip occurrence advances the series', () async {
    final id = await repo.create(title: 'Gym', startAt: DateTime(2025, 12, 15, 18), recurrence: RecurrenceRule.daily, now: now);
    await repo.recordOccurrence(id, DateTime(2025, 12, 15, 18), 'skipped', at: now);
    expect((await repo.byId(id))!.nextOccurrenceAt, DateTime(2025, 12, 16, 18));
  });

  test('missed reminders are recovered once and never overwrite answers', () async {
    final id = await repo.create(title: 'Water', startAt: DateTime(2025, 12, 13, 9), recurrence: RecurrenceRule.daily, now: DateTime(2025, 12, 13, 8));
    await repo.recordOccurrence(id, DateTime(2025, 12, 13, 9), 'done', at: DateTime(2025, 12, 13, 9));
    final missed = await repo.recoverMissed(now: now);
    expect(missed.map((m) => m.$2), [DateTime(2025, 12, 14, 9)]);
    expect(await repo.recoverMissed(now: now), isEmpty);
    final occ = await repo.occurrencesFor(id);
    expect(occ.firstWhere((o) => o.scheduledAt == DateTime(2025, 12, 13, 9)).status, 'done');
  });

  test('paused reminders are not scheduled', () async {
    final id = await repo.create(title: 'X', startAt: DateTime(2025, 12, 16, 9), now: now);
    await repo.setStatus(id, 'paused');
    await scheduler.sync(now: now);
    expect(gw.pending, isEmpty);
  });

  test('editing the text replaces the waiting notification', () async {
    final id = await repo.create(title: 'Old name', startAt: DateTime(2099, 12, 16, 9), now: now);
    final near = DateTime(2099, 12, 16, 8);
    await scheduler.sync(now: near);
    await repo.update((await repo.byId(id))!.copyWith(title: 'New name'));
    await scheduler.sync(now: near);
    expect(gw.pending.values.map((p) => p.title), ['New name']);
  });

  test('payload round trip and stable ids', () {
    final occ = DateTime(2025, 12, 16, 9);
    final a = ReminderPlanner.notificationId('abc', occ, 0);
    expect(a, ReminderPlanner.notificationId('abc', occ, 0));
    expect(a, isNot(ReminderPlanner.notificationId('abc', occ, 5)));
    final p = PlannedNotification(id: a, reminderId: 'abc', occurrence: occ, fireAt: occ, title: 't', kind: 'general');
    expect(PlannedNotification.parsePayload(p.payload), ('abc', occ));
    expect(PlannedNotification.parsePayload('garbage'), isNull);
  });

  test('reserved ids (geofence alerts) are never cancelled by sync', () async {
    gw.pending[42] = PlannedNotification(id: 42, reminderId: 'geo', occurrence: now, fireAt: now, title: 'g', kind: 'general');
    final s = ReminderScheduler(repo, gw, reservedIds: {42});
    await s.sync(now: now);
    expect(gw.pending.containsKey(42), isTrue);
  });
}
