import 'package:drift/drift.dart';

import '../../core/dates.dart';
import '../../core/recurrence.dart';
import '../../database/app_database.dart';
import '../habits/habits_repository.dart';
import 'daily_book.dart';

enum AgendaKind { medicine, reminder, task, bill, supply, habit }

/// One thing to do today, whatever part of the app it comes from.
class AgendaItem {
  const AgendaItem({required this.kind, required this.id, required this.title, this.at, this.done = false, this.late = false, this.amount, this.note});
  final AgendaKind kind;
  final String id;
  final String title;

  /// When it is due; null when any time today is fine.
  final DateTime? at;
  final bool done, late;

  /// Bill amount (minor units, currency) or the usual supply amount and unit.
  final (num, String)? amount;
  final String? note;

  String get key => '${kind.name}:$id:${at?.millisecondsSinceEpoch ?? 0}';

  /// What the notification buttons also use, so a press here and there count once.
  String get payload => 'rem|$id|${at!.millisecondsSinceEpoch}';
}

class DayAgenda {
  const DayAgenda(this.items);
  final List<AgendaItem> items; // open first by time, done last
  int get total => items.length;
  int get done => items.where((i) => i.done).length;
  List<AgendaItem> get open => [for (final i in items) if (!i.done) i];
}

/// Gathers today from every module. [on] tells which modules are switched on.
class AgendaRepository {
  AgendaRepository(this.db);
  final AppDatabase db;

  Set<ResultSetImplementation> get tables => {db.reminders, db.reminderOccurrences, db.tasks, db.bills, db.habits, db.habitLogs};

  static const _final = {'done', 'taken', 'paid', 'skipped'};

  Future<List<(ReminderRow, DateTime, String?)>> _reminders(DateTime start, DateTime end) async {
    final occ = await (db.select(db.reminderOccurrences)
          ..where((o) => o.scheduledAt.isBiggerOrEqualValue(start) & o.scheduledAt.isSmallerThanValue(end)))
        .get();
    final byKey = {for (final o in occ) '${o.reminderId}|${o.scheduledAt.millisecondsSinceEpoch ~/ 1000}': o.status};
    final acted = {for (final o in occ) o.reminderId};
    final rows = await (db.select(db.reminders)..where((r) => r.deletedAt.isNull() & (r.status.equals('active') | r.id.isIn(acted)))).get();
    final out = <(ReminderRow, DateTime, String?)>[];
    for (final r in rows) {
      final rule = RecurrenceRule.decode(r.recurrence);
      for (final t in rule.occurrences(r.startAt, from: start, to: end.subtract(const Duration(seconds: 1)), limit: 12)) {
        if (t.isBefore(start) || !t.isBefore(end)) continue;
        final status = byKey['${r.id}|${t.millisecondsSinceEpoch ~/ 1000}'];
        // A medicine added this afternoon was not due this morning.
        if (status == null && t.isBefore(r.createdAt.subtract(const Duration(minutes: 1)))) continue;
        out.add((r, t, status));
      }
    }
    return out;
  }

  Future<DayAgenda> load(DailyBook book, {DateTime? now, bool Function(String module)? on}) async {
    final n = now ?? DateTime.now();
    final show = on ?? (_) => true;
    final start = Dates.startOfDay(n), end = DateTime(n.year, n.month, n.day + 1);
    final items = <AgendaItem>[];

    if (show('reminders')) {
      for (final (r, t, status) in await _reminders(start, end)) {
        // Tasks and bills are listed as themselves below.
        if (r.linkedEntity == 'task' && show('tasks')) continue;
        if (r.linkedEntity == 'bill' && show('finance')) continue;
        final done = _final.contains(status);
        items.add(AgendaItem(
          kind: r.kind == 'medication' ? AgendaKind.medicine : AgendaKind.reminder,
          id: r.id,
          title: r.title,
          at: t,
          done: done,
          late: !done && t.isBefore(n),
          note: r.notes,
        ));
      }
    }

    if (show('tasks')) {
      final rows = await (db.select(db.tasks)
            ..where((t) =>
                t.deletedAt.isNull() &
                t.isArchived.equals(false) &
                t.parentId.isNull() &
                ((t.status.equals('open') & t.dueAt.isSmallerThanValue(end)) |
                    (t.status.equals('done') & t.completedAt.isBiggerOrEqualValue(start) & t.completedAt.isSmallerThanValue(end)))))
          .get();
      for (final t in rows) {
        final done = t.status == 'done';
        items.add(AgendaItem(
            kind: AgendaKind.task, id: t.id, title: t.title, at: t.dueAt, done: done, late: !done && t.dueAt != null && t.dueAt!.isBefore(n) && !_wholeDay(t.dueAt!, n)));
      }
    }

    if (show('finance')) {
      final bills = await (db.select(db.bills)
            ..where((b) => b.deletedAt.isNull() & b.status.equals('unpaid') & b.dueAt.isSmallerThanValue(DateTime(n.year, n.month, n.day + 3))))
          .get();
      for (final b in bills) {
        items.add(AgendaItem(
            kind: AgendaKind.bill, id: b.id, title: b.name, at: b.dueAt, late: b.dueAt.isBefore(start), amount: (b.amountMinor, b.currency)));
      }
    }

    if (show('daily')) {
      for (final s in book.supplies) {
        final q = s.on(n);
        items.add(AgendaItem(kind: AgendaKind.supply, id: s.id, title: s.name, done: q != null, amount: (q ?? s.qty, s.unit)));
      }
    }

    if (show('habits')) {
      for (final h in await HabitsRepository(db).statuses(now: n)) {
        if (h.habit.frequency != 'daily') continue;
        items.add(AgendaItem(kind: AgendaKind.habit, id: h.habit.id, title: h.habit.name, done: h.doneForPeriod));
      }
    }

    int rank(AgendaItem i) => i.done ? 1 : 0;
    final far = DateTime(9999);
    items.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      if (r != 0) return r;
      final t = (a.at ?? far).compareTo(b.at ?? far);
      return t != 0 ? t : a.kind.index.compareTo(b.kind.index);
    });
    return DayAgenda(items);
  }

  /// A task due "today" with no time is stored at midnight: not late yet.
  static bool _wholeDay(DateTime due, DateTime now) => due.hour == 0 && due.minute == 0 && Dates.sameDay(due, now);

  /// What a day in the next week holds, for the morning message.
  Future<({int tasks, int reminders, List<String> bills})> counts(DateTime day, {bool Function(String module)? on}) async {
    final show = on ?? (_) => true;
    final s = Dates.startOfDay(day), e = DateTime(day.year, day.month, day.day + 1);
    var tasks = 0;
    if (show('tasks')) {
      tasks = (await (db.select(db.tasks)
                ..where((t) =>
                    t.deletedAt.isNull() & t.isArchived.equals(false) & t.parentId.isNull() & t.status.equals('open') &
                    t.dueAt.isBiggerOrEqualValue(s) & t.dueAt.isSmallerThanValue(e)))
              .get())
          .length;
    }
    final reminders = show('reminders')
        ? [for (final x in await _reminders(s, e)) if (x.$1.linkedEntity != 'task' && x.$1.linkedEntity != 'bill') x].length
        : 0;
    final bills = show('finance')
        ? [
            for (final b in await (db.select(db.bills)
                  ..where((b) => b.deletedAt.isNull() & b.status.equals('unpaid') & b.dueAt.isBiggerOrEqualValue(s) & b.dueAt.isSmallerThanValue(e)))
                .get())
              b.name,
          ]
        : <String>[];
    return (tasks: tasks, reminders: reminders, bills: bills);
  }
}
