import 'package:drift/drift.dart';

import '../../core/dates.dart';
import '../../database/app_database.dart';
import '../finance/finance_repository.dart';

enum ReportPeriod { week, month, lastMonth, year }

class ReportRange {
  ReportRange(this.from, this.to, this.buckets, this.byMonth);
  final DateTime from;
  final DateTime to; // exclusive
  final int buckets;
  final bool byMonth;

  static ReportRange of(ReportPeriod p, [DateTime? now]) {
    final n = now ?? DateTime.now();
    final today = Dates.startOfDay(n);
    switch (p) {
      case ReportPeriod.week:
        return ReportRange(today.subtract(const Duration(days: 6)), today.add(const Duration(days: 1)), 7, false);
      case ReportPeriod.month:
        final s = DateTime(n.year, n.month, 1);
        final e = DateTime(n.year, n.month + 1, 1);
        return ReportRange(s, e, e.difference(s).inDays, false);
      case ReportPeriod.lastMonth:
        final s = DateTime(n.year, n.month - 1, 1);
        final e = DateTime(n.year, n.month, 1);
        return ReportRange(s, e, e.difference(s).inDays, false);
      case ReportPeriod.year:
        return ReportRange(DateTime(n.year, 1, 1), DateTime(n.year + 1, 1, 1), 12, true);
    }
  }
}

class ReportData {
  ReportData({
    required this.range,
    required this.summary,
    required this.expenseSeries,
    required this.categories,
    required this.tasksDone,
    required this.tasksOpen,
    required this.remindersDone,
    required this.remindersMissed,
    required this.waterAvgMl,
  });
  final ReportRange range;
  final PeriodSummary summary;
  final List<int> expenseSeries;
  final List<CategoryTotal> categories;
  final int tasksDone;
  final int tasksOpen;
  final int remindersDone;
  final int remindersMissed;
  final int waterAvgMl;
}

/// Read-only figures for the Reports screen. All computed on the device.
class ReportsRepository {
  ReportsRepository(this.db, this.finance);
  final AppDatabase db;
  final FinanceRepository finance;

  Future<int> _count(String sql, List<Variable> vars, Set<ResultSetImplementation> from) async {
    final r = await db.customSelect(sql, variables: vars, readsFrom: from).getSingle();
    return r.read<int>('c');
  }

  Future<ReportData> load(ReportPeriod p, [DateTime? now]) async {
    final r = ReportRange.of(p, now);
    final vars = [Variable.withDateTime(r.from), Variable.withDateTime(r.to)];
    final txns = await (db.select(db.transactions)
          ..where((t) =>
              t.deletedAt.isNull() & t.kind.equals('expense') & t.occurredAt.isBiggerOrEqualValue(r.from) &
              t.occurredAt.isSmallerThanValue(r.to)))
        .get();
    final series = List<int>.filled(r.buckets, 0);
    for (final t in txns) {
      final i = r.byMonth ? t.occurredAt.month - 1 : Dates.startOfDay(t.occurredAt).difference(r.from).inDays;
      if (i >= 0 && i < series.length) series[i] += t.amountMinor;
    }
    final waterTotal = await _count(
        'SELECT COALESCE(SUM(amount_ml),0) AS c FROM water_logs WHERE logged_at >= ? AND logged_at < ?', vars, {db.waterLogs});
    final endForAvg = (now ?? DateTime.now()).isBefore(r.to) ? Dates.startOfDay(now ?? DateTime.now()).add(const Duration(days: 1)) : r.to;
    final days = endForAvg.difference(r.from).inDays.clamp(1, 366);
    return ReportData(
      range: r,
      summary: await finance.summary(r.from, r.to),
      expenseSeries: series,
      categories: await finance.totalsByCategory(r.from, r.to),
      tasksDone: await _count(
          "SELECT COUNT(*) AS c FROM tasks WHERE deleted_at IS NULL AND status = 'done' AND completed_at >= ? AND completed_at < ?",
          vars, {db.tasks}),
      tasksOpen: await _count(
          "SELECT COUNT(*) AS c FROM tasks WHERE deleted_at IS NULL AND status = 'open' AND due_at >= ? AND due_at < ?", vars, {db.tasks}),
      remindersDone: await _count(
          "SELECT COUNT(*) AS c FROM reminder_occurrences WHERE status IN ('done','taken','paid') AND scheduled_at >= ? AND scheduled_at < ?",
          vars, {db.reminderOccurrences}),
      remindersMissed: await _count(
          "SELECT COUNT(*) AS c FROM reminder_occurrences WHERE status = 'missed' AND scheduled_at >= ? AND scheduled_at < ?",
          vars, {db.reminderOccurrences}),
      waterAvgMl: waterTotal ~/ days,
    );
  }

  Future<List<TxnRow>> transactions(ReportRange r) => (db.select(db.transactions)
        ..where((t) => t.deletedAt.isNull() & t.occurredAt.isBiggerOrEqualValue(r.from) & t.occurredAt.isSmallerThanValue(r.to))
        ..orderBy([(t) => OrderingTerm.asc(t.occurredAt)]))
      .get();

  Future<Map<String, String>> categoryNames() async =>
      {for (final c in await db.select(db.transactionCategories).get()) c.id: c.name};
  Future<Map<String, String>> accountNames() async =>
      {for (final a in await db.select(db.financialAccounts).get()) a.id: a.name};
}
