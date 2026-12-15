import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/ids.dart';
import '../../core/recurrence.dart';
import '../../database/app_database.dart';

class ReminderRepository {
  ReminderRepository(this.db);
  final AppDatabase db;

  static List<int> decodeOffsets(String s) {
    try {
      final l = (jsonDecode(s) as List).map((e) => (e as num).toInt()).where((m) => m >= 0 && m <= 7 * 24 * 60).toSet().toList()..sort();
      return l.isEmpty ? [0] : l;
    } catch (_) {
      return [0];
    }
  }

  Future<String> create({
    required String title,
    required DateTime startAt,
    String? notes,
    String kind = 'general',
    RecurrenceRule recurrence = RecurrenceRule.once,
    List<int> alertOffsets = const [0],
    String? linkedEntity,
    String? linkedId,
    DateTime? now,
  }) async {
    if (title.trim().isEmpty) throw ArgumentError('title');
    final id = newId();
    final n = now ?? DateTime.now();
    final next = recurrence.occurrences(startAt, from: n.subtract(const Duration(minutes: 1)), limit: 1);
    await db.into(db.reminders).insert(RemindersCompanion.insert(
          id: id,
          title: title.trim(),
          notes: Value(notes),
          kind: Value(kind),
          startAt: startAt,
          recurrence: Value(recurrence.encode()),
          alertOffsets: Value(jsonEncode(alertOffsets.isEmpty ? [0] : alertOffsets)),
          linkedEntity: Value(linkedEntity),
          linkedId: Value(linkedId),
          nextOccurrenceAt: Value(next.isEmpty ? startAt : next.first),
          createdAt: n,
          updatedAt: n,
        ));
    return id;
  }

  Future<ReminderRow?> byId(String id) => (db.select(db.reminders)..where((r) => r.id.equals(id))).getSingleOrNull();

  Future<void> update(ReminderRow r) async {
    final rule = RecurrenceRule.decode(r.recurrence);
    final next = rule.occurrences(r.startAt, from: DateTime.now().subtract(const Duration(minutes: 1)), limit: 1);
    await db.update(db.reminders).replace(r.copyWith(
        nextOccurrenceAt: Value(next.isEmpty ? r.startAt : next.first), updatedAt: DateTime.now()));
  }

  Future<void> reschedule(String id, DateTime newStart) async {
    final r = await byId(id);
    if (r == null) return;
    await update(r.copyWith(startAt: newStart, status: 'active'));
  }

  Future<void> setStatus(String id, String status) => (db.update(db.reminders)..where((r) => r.id.equals(id)))
      .write(RemindersCompanion(status: Value(status), updatedAt: Value(DateTime.now())));

  Future<void> softDelete(String id) => (db.update(db.reminders)..where((r) => r.id.equals(id)))
      .write(RemindersCompanion(deletedAt: Value(DateTime.now()), updatedAt: Value(DateTime.now())));

  Future<void> restore(String id) =>
      (db.update(db.reminders)..where((r) => r.id.equals(id))).write(const RemindersCompanion(deletedAt: Value(null)));

  Stream<List<ReminderRow>> watch({List<String> statuses = const ['active', 'paused'], String? kind}) {
    final q = db.select(db.reminders)
      ..where((r) => r.deletedAt.isNull() & r.status.isIn(statuses))
      ..orderBy([(r) => OrderingTerm(expression: r.nextOccurrenceAt, nulls: NullsOrder.last)]);
    if (kind != null) q.where((r) => r.kind.equals(kind));
    return q.watch();
  }

  Future<List<ReminderRow>> activeReminders() =>
      (db.select(db.reminders)..where((r) => r.deletedAt.isNull() & r.status.equals('active'))).get();

  Future<List<ReminderOccurrenceRow>> occurrencesFor(String reminderId) => (db.select(db.reminderOccurrences)
        ..where((o) => o.reminderId.equals(reminderId))
        ..orderBy([(o) => OrderingTerm.desc(o.scheduledAt)]))
      .get();

  Stream<List<ReminderOccurrenceRow>> watchHistory({int limit = 100}) => (db.select(db.reminderOccurrences)
        ..where((o) => o.status.isNotValue('pending'))
        ..orderBy([(o) => OrderingTerm.desc(o.scheduledAt)])
        ..limit(limit))
      .watch();

  /// Records what happened to one occurrence (done, taken, paid, skipped,
  /// snoozed, missed). The unique (reminder, time) key makes repeated taps
  /// from a notification idempotent. Advances the reminder afterwards.
  Future<void> recordOccurrence(String reminderId, DateTime scheduledAt, String status, {DateTime? snoozeUntil, DateTime? at}) async {
    final now = at ?? DateTime.now();
    await db.transaction(() async {
      final existing = await (db.select(db.reminderOccurrences)
            ..where((o) => o.reminderId.equals(reminderId) & o.scheduledAt.equals(scheduledAt)))
          .getSingleOrNull();
      if (existing == null) {
        await db.into(db.reminderOccurrences).insert(ReminderOccurrencesCompanion.insert(
            id: newId(), reminderId: reminderId, scheduledAt: scheduledAt, status: Value(status), actedAt: Value(now),
            snoozeUntil: Value(snoozeUntil), createdAt: now));
      } else {
        // A final answer (done/taken/paid/skipped) is never overwritten by a late "missed".
        if (status == 'missed' && existing.status != 'pending') return;
        await (db.update(db.reminderOccurrences)..where((o) => o.id.equals(existing.id)))
            .write(ReminderOccurrencesCompanion(status: Value(status), actedAt: Value(now), snoozeUntil: Value(snoozeUntil)));
      }
      if (status != 'snoozed') await _advance(reminderId, scheduledAt, now);
    });
  }

  Future<void> snooze(String reminderId, DateTime scheduledAt, {int minutes = 10, DateTime? now}) {
    final n = now ?? DateTime.now();
    return recordOccurrence(reminderId, scheduledAt, 'snoozed', snoozeUntil: n.add(Duration(minutes: minutes)), at: n);
  }

  Future<void> _advance(String reminderId, DateTime handled, DateTime now) async {
    final r = await byId(reminderId);
    if (r == null) return;
    final rule = RecurrenceRule.decode(r.recurrence);
    final next = rule.nextAfter(r.startAt, handled);
    if (next == null) {
      await (db.update(db.reminders)..where((x) => x.id.equals(reminderId)))
          .write(RemindersCompanion(status: const Value('completed'), nextOccurrenceAt: const Value(null), updatedAt: Value(now)));
    } else {
      await (db.update(db.reminders)..where((x) => x.id.equals(reminderId)))
          .write(RemindersCompanion(nextOccurrenceAt: Value(next), updatedAt: Value(now)));
    }
  }

  /// Missed-reminder recovery: occurrences in the past [lookback] window that
  /// got no answer are recorded as missed and returned for the UI.
  Future<List<(ReminderRow, DateTime)>> recoverMissed({DateTime? now, Duration lookback = const Duration(days: 3)}) async {
    final n = now ?? DateTime.now();
    final out = <(ReminderRow, DateTime)>[];
    for (final r in await activeReminders()) {
      final rule = RecurrenceRule.decode(r.recurrence);
      final from = n.subtract(lookback).isAfter(r.createdAt) ? n.subtract(lookback) : r.createdAt;
      final past = rule.occurrences(r.startAt, from: from, to: n.subtract(const Duration(minutes: 15)), limit: 50);
      if (past.isEmpty) continue;
      final known = {for (final o in await occurrencesFor(r.id)) o.scheduledAt.millisecondsSinceEpoch ~/ 1000};
      for (final p in past) {
        if (known.contains(p.millisecondsSinceEpoch ~/ 1000)) continue;
        await recordOccurrence(r.id, p, 'missed', at: n);
        out.add((r, p));
      }
    }
    return out;
  }
}
