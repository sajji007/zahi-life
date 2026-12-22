import 'package:drift/drift.dart';

import '../../core/dates.dart';
import '../../database/app_database.dart';
import '../finance/finance_repository.dart';

/// Figures for one Monday-to-Sunday week, all worked out on the phone.
class WeekFigures {
  const WeekFigures({
    required this.start,
    this.expenseMinor = 0,
    this.incomeMinor = 0,
    this.topCategories = const [],
    this.tasksDone = 0,
    this.remindersDone = 0,
    this.remindersMissed = 0,
    this.habitsMet = 0,
    this.habitsPossible = 0,
    this.waterDays = 0,
    this.waterAvgMl = 0,
    this.sleepNights = 0,
    this.sleepAvgMin = 0,
    this.stepDays = 0,
    this.stepsAvg = 0,
  });

  final DateTime start;
  final int expenseMinor, incomeMinor;
  final List<CategoryTotal> topCategories;
  final int tasksDone, remindersDone, remindersMissed;

  /// Habit targets met out of those that could be met so far this week.
  final int habitsMet, habitsPossible;

  /// Averages count only the days that have an entry.
  final int waterDays, waterAvgMl, sleepNights, sleepAvgMin, stepDays, stepsAvg;

  DateTime get end => DateTime(start.year, start.month, start.day + 7);

  bool get isEmpty =>
      expenseMinor == 0 && incomeMinor == 0 && tasksDone == 0 && remindersDone == 0 && remindersMissed == 0 && habitsMet == 0 &&
      waterDays == 0 && sleepNights == 0 && stepDays == 0;
}

class WeekReviewRepository {
  WeekReviewRepository(this.db, this.finance);
  final AppDatabase db;
  final FinanceRepository finance;

  static DateTime weekStart(DateTime now, {int weeksBack = 0}) {
    final s = Dates.startOfWeek(now);
    return DateTime(s.year, s.month, s.day - 7 * weeksBack);
  }

  /// [now] caps the current week, so days that have not come yet are not
  /// counted as habits missed.
  Future<WeekFigures> load(DateTime start, {DateTime? now}) async {
    final n = now ?? DateTime.now();
    final end = DateTime(start.year, start.month, start.day + 7);
    final tomorrow = DateTime(n.year, n.month, n.day + 1);
    final until = end.isBefore(tomorrow) ? end : tomorrow;
    final days = [
      for (var i = 0; i < 7; i++)
        if (DateTime(start.year, start.month, start.day + i).isBefore(until)) DateTime(start.year, start.month, start.day + i),
    ];
    final keys = {for (final d in days) Dates.ymd(d)};

    final money = await finance.summary(start, end);
    final cats = await finance.totalsByCategory(start, end);

    final tasks = await (db.select(db.tasks)
          ..where((t) =>
              t.deletedAt.isNull() & t.status.equals('done') & t.completedAt.isBiggerOrEqualValue(start) & t.completedAt.isSmallerThanValue(end)))
        .get();
    final occ = await (db.select(db.reminderOccurrences)
          ..where((o) => o.scheduledAt.isBiggerOrEqualValue(start) & o.scheduledAt.isSmallerThanValue(end)))
        .get();

    var met = 0, possible = 0;
    final habits = await (db.select(db.habits)..where((h) => h.isArchived.equals(false))).get();
    if (habits.isNotEmpty && keys.isNotEmpty) {
      final logs = await (db.select(db.habitLogs)..where((l) => l.logDate.isIn(keys))).get();
      for (final h in habits) {
        final mine = [for (final l in logs) if (l.habitId == h.id) l];
        final born = Dates.startOfDay(h.createdAt);
        if (h.frequency == 'weekly') {
          if (!born.isBefore(end)) continue;
          possible++;
          if (mine.fold<int>(0, (a, l) => a + l.count) >= h.targetPerPeriod) met++;
        } else {
          for (final d in days) {
            final done = mine.any((l) => l.logDate == Dates.ymd(d) && l.count >= h.targetPerPeriod);
            if (d.isBefore(born) && !done) continue;
            possible++;
            if (done) met++;
          }
        }
      }
    }

    final water = await (db.select(db.waterLogs)
          ..where((w) => w.loggedAt.isBiggerOrEqualValue(start) & w.loggedAt.isSmallerThanValue(end)))
        .get();
    final waterDays = {for (final w in water) Dates.ymd(w.loggedAt)}.length;
    final sleep = await (db.select(db.sleepLogs)
          ..where((s) => s.endAt.isBiggerOrEqualValue(start) & s.endAt.isSmallerThanValue(end)))
        .get();
    // Two sleeps that end on the same day (a nap) belong to one night.
    final nights = {for (final s in sleep) Dates.ymd(s.endAt)}.length;
    final steps = keys.isEmpty ? const <StepLogRow>[] : await (db.select(db.stepLogs)..where((s) => s.logDate.isIn(keys))).get();

    int avg(int total, int count) => count == 0 ? 0 : (total / count).round();
    return WeekFigures(
      start: start,
      expenseMinor: money.expenseMinor,
      incomeMinor: money.incomeMinor,
      topCategories: cats.take(3).toList(),
      tasksDone: tasks.length,
      remindersDone: occ.where((o) => const {'done', 'taken', 'paid'}.contains(o.status)).length,
      remindersMissed: occ.where((o) => o.status == 'missed').length,
      habitsMet: met,
      habitsPossible: possible,
      waterDays: waterDays,
      waterAvgMl: avg(water.fold<int>(0, (a, w) => a + w.amountMl), waterDays),
      sleepNights: nights,
      sleepAvgMin: avg(sleep.fold<int>(0, (a, s) => a + s.endAt.difference(s.startAt).inMinutes), nights),
      stepDays: steps.length,
      stepsAvg: avg(steps.fold<int>(0, (a, s) => a + s.steps), steps.length),
    );
  }
}
