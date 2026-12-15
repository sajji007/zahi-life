import 'package:drift/drift.dart';

import '../../core/dates.dart';
import '../../core/ids.dart';
import '../../database/app_database.dart';

/// A habit with what the screens need to show it: today's count, this week's
/// count and the current streak (consecutive periods that met the target).
class HabitStatus {
  const HabitStatus(this.habit, {required this.today, required this.thisWeek, required this.streak, required this.last7});
  final HabitRow habit;
  final int today;
  final int thisWeek;
  final int streak;
  final List<int> last7; // oldest first

  int get periodCount => habit.frequency == 'weekly' ? thisWeek : today;
  bool get doneForPeriod => periodCount >= habit.targetPerPeriod;
}

class GoalWithMilestones {
  const GoalWithMilestones(this.goal, this.milestones);
  final GoalRow goal;
  final List<MilestoneRow> milestones;
  int get done => milestones.where((m) => m.done).length;
  double get progress => milestones.isEmpty ? (goal.status == 'achieved' ? 1 : 0) : done / milestones.length;
}

class HabitsRepository {
  HabitsRepository(this.db);
  final AppDatabase db;

  // Habits --------------------------------------------------------------
  Future<String> addHabit({required String name, String frequency = 'daily', int target = 1, int? reminderTimeMin}) async {
    _checkHabit(name, frequency, target, reminderTimeMin);
    final id = newId();
    final now = DateTime.now();
    await db.into(db.habits).insert(HabitsCompanion.insert(
          id: id,
          name: name.trim(),
          frequency: Value(frequency),
          targetPerPeriod: Value(target),
          reminderTimeMin: Value(reminderTimeMin),
          createdAt: now,
          updatedAt: now,
        ));
    return id;
  }

  Future<void> updateHabit(String id, {required String name, required String frequency, required int target, int? reminderTimeMin}) async {
    _checkHabit(name, frequency, target, reminderTimeMin);
    await (db.update(db.habits)..where((h) => h.id.equals(id))).write(HabitsCompanion(
      name: Value(name.trim()),
      frequency: Value(frequency),
      targetPerPeriod: Value(target),
      reminderTimeMin: Value(reminderTimeMin),
      updatedAt: Value(DateTime.now()),
    ));
  }

  void _checkHabit(String name, String frequency, int target, int? reminderTimeMin) {
    if (name.trim().isEmpty) throw ArgumentError('name');
    if (frequency != 'daily' && frequency != 'weekly') throw ArgumentError.value(frequency, 'frequency');
    if (target < 1 || target > 50) throw ArgumentError.value(target, 'target');
    if (reminderTimeMin != null && (reminderTimeMin < 0 || reminderTimeMin > 1439)) {
      throw ArgumentError.value(reminderTimeMin, 'reminderTimeMin');
    }
  }

  Future<void> setArchived(String id, bool archived) => (db.update(db.habits)..where((h) => h.id.equals(id)))
      .write(HabitsCompanion(isArchived: Value(archived), updatedAt: Value(DateTime.now())));

  Future<void> deleteHabit(String id) => (db.delete(db.habits)..where((h) => h.id.equals(id))).go();

  Future<HabitRow?> habitById(String id) => (db.select(db.habits)..where((h) => h.id.equals(id))).getSingleOrNull();

  /// Sets the count for one day (0 removes the log). One row per habit per day.
  Future<void> setCount(String habitId, DateTime day, int count) async {
    if (count < 0 || count > 999) throw ArgumentError.value(count, 'count');
    final key = Dates.ymd(day);
    if (count == 0) {
      await (db.delete(db.habitLogs)..where((l) => l.habitId.equals(habitId) & l.logDate.equals(key))).go();
      return;
    }
    final existing =
        await (db.select(db.habitLogs)..where((l) => l.habitId.equals(habitId) & l.logDate.equals(key))).getSingleOrNull();
    if (existing == null) {
      await db.into(db.habitLogs).insert(
          HabitLogsCompanion.insert(id: newId(), habitId: habitId, logDate: key, count: Value(count), createdAt: DateTime.now()));
    } else {
      await (db.update(db.habitLogs)..where((l) => l.id.equals(existing.id))).write(HabitLogsCompanion(count: Value(count)));
    }
  }

  Future<int> countOn(String habitId, DateTime day) async {
    final key = Dates.ymd(day);
    final row =
        await (db.select(db.habitLogs)..where((l) => l.habitId.equals(habitId) & l.logDate.equals(key))).getSingleOrNull();
    return row?.count ?? 0;
  }

  /// Adds one to today's count (or [day]'s). Returns the new count.
  Future<int> increment(String habitId, {DateTime? day}) async {
    final d = day ?? DateTime.now();
    final n = await countOn(habitId, d) + 1;
    await setCount(habitId, d, n);
    return n;
  }

  Future<List<HabitStatus>> statuses({bool archived = false, DateTime? now}) async {
    final n = now ?? DateTime.now();
    final habits = await (db.select(db.habits)
          ..where((h) => h.isArchived.equals(archived))
          ..orderBy([(h) => OrderingTerm.asc(h.createdAt)]))
        .get();
    if (habits.isEmpty) return const [];
    final from = Dates.ymd(Dates.startOfDay(n).subtract(const Duration(days: 400)));
    final logs = await (db.select(db.habitLogs)..where((l) => l.logDate.isBiggerOrEqualValue(from))).get();
    final byHabit = <String, Map<String, int>>{};
    for (final l in logs) {
      (byHabit[l.habitId] ??= {})[l.logDate] = l.count;
    }
    return [for (final h in habits) statusFor(h, byHabit[h.id] ?? const {}, n)];
  }

  Stream<List<HabitStatus>> watchStatuses({bool archived = false}) async* {
    yield await statuses(archived: archived);
    await for (final _ in db.tableUpdates(TableUpdateQuery.onAllTables([db.habits, db.habitLogs]))) {
      yield await statuses(archived: archived);
    }
  }

  /// Pure calculation, exposed for tests. [counts] maps yyyy-mm-dd to count.
  static HabitStatus statusFor(HabitRow h, Map<String, int> counts, DateTime now) {
    final today = Dates.startOfDay(now);
    int on(DateTime d) => counts[Dates.ymd(d)] ?? 0;
    final last7 = [for (var i = 6; i >= 0; i--) on(today.subtract(Duration(days: i)))];
    final weekStart = Dates.startOfWeek(today);
    var week = 0;
    for (var d = weekStart; !d.isAfter(today); d = d.add(const Duration(days: 1))) {
      week += on(d);
    }
    var streak = 0;
    if (h.streaksEnabled) {
      if (h.frequency == 'weekly') {
        // Current week counts only once it is met; otherwise start from last week.
        var start = weekStart;
        if (week < h.targetPerPeriod) start = start.subtract(const Duration(days: 7));
        while (streak < 520) {
          var sum = 0;
          for (var i = 0; i < 7; i++) {
            sum += on(start.add(Duration(days: i)));
          }
          if (sum < h.targetPerPeriod) break;
          streak++;
          start = start.subtract(const Duration(days: 7));
        }
      } else {
        var d = today;
        if (on(d) < h.targetPerPeriod) d = d.subtract(const Duration(days: 1));
        while (streak < 3650 && on(d) >= h.targetPerPeriod) {
          streak++;
          d = d.subtract(const Duration(days: 1));
        }
      }
    }
    return HabitStatus(h, today: on(today), thisWeek: week, streak: streak, last7: last7);
  }

  // Goals ---------------------------------------------------------------
  Future<String> addGoal({required String title, String? description, DateTime? targetDate, List<String> milestones = const []}) async {
    if (title.trim().isEmpty) throw ArgumentError('title');
    final id = newId();
    final now = DateTime.now();
    await db.transaction(() async {
      await db.into(db.goals).insert(GoalsCompanion.insert(
            id: id,
            title: title.trim(),
            description: Value(_blankToNull(description)),
            targetDate: Value(targetDate),
            createdAt: now,
            updatedAt: now,
          ));
      var pos = 0;
      for (final m in milestones) {
        if (m.trim().isEmpty) continue;
        await db.into(db.milestones).insert(MilestonesCompanion.insert(
            id: newId(), goalId: id, title: m.trim(), position: Value(pos++), createdAt: now, updatedAt: now));
      }
    });
    return id;
  }

  Future<void> updateGoal(String id, {required String title, String? description, DateTime? targetDate}) async {
    if (title.trim().isEmpty) throw ArgumentError('title');
    await (db.update(db.goals)..where((g) => g.id.equals(id))).write(GoalsCompanion(
      title: Value(title.trim()),
      description: Value(_blankToNull(description)),
      targetDate: Value(targetDate),
      updatedAt: Value(DateTime.now()),
    ));
  }

  Future<void> setGoalStatus(String id, String status) {
    if (!const {'active', 'achieved', 'archived'}.contains(status)) throw ArgumentError.value(status, 'status');
    return (db.update(db.goals)..where((g) => g.id.equals(id)))
        .write(GoalsCompanion(status: Value(status), updatedAt: Value(DateTime.now())));
  }

  Future<void> deleteGoal(String id) => (db.delete(db.goals)..where((g) => g.id.equals(id))).go();

  Future<String> addMilestone(String goalId, String title) async {
    if (title.trim().isEmpty) throw ArgumentError('title');
    final max = db.milestones.position.max();
    final q = db.selectOnly(db.milestones)
      ..addColumns([max])
      ..where(db.milestones.goalId.equals(goalId));
    final pos = ((await q.getSingle()).read(max) ?? -1) + 1;
    final id = newId();
    final now = DateTime.now();
    await db.into(db.milestones).insert(
        MilestonesCompanion.insert(id: id, goalId: goalId, title: title.trim(), position: Value(pos), createdAt: now, updatedAt: now));
    return id;
  }

  Future<void> setMilestoneDone(String id, bool done) => (db.update(db.milestones)..where((m) => m.id.equals(id))).write(
      MilestonesCompanion(done: Value(done), doneAt: Value(done ? DateTime.now() : null), updatedAt: Value(DateTime.now())));

  Future<void> deleteMilestone(String id) => (db.delete(db.milestones)..where((m) => m.id.equals(id))).go();

  Future<List<GoalWithMilestones>> goals({bool includeArchived = false}) async {
    final q = db.select(db.goals)..orderBy([(g) => OrderingTerm.asc(g.status), (g) => OrderingTerm.asc(g.createdAt)]);
    if (!includeArchived) q.where((g) => g.status.isNotValue('archived'));
    final gs = await q.get();
    if (gs.isEmpty) return const [];
    final ms = await (db.select(db.milestones)
          ..where((m) => m.goalId.isIn(gs.map((g) => g.id)))
          ..orderBy([(m) => OrderingTerm.asc(m.position)]))
        .get();
    return [for (final g in gs) GoalWithMilestones(g, ms.where((m) => m.goalId == g.id).toList())];
  }

  Stream<List<GoalWithMilestones>> watchGoals({bool includeArchived = false}) async* {
    yield await goals(includeArchived: includeArchived);
    await for (final _ in db.tableUpdates(TableUpdateQuery.onAllTables([db.goals, db.milestones]))) {
      yield await goals(includeArchived: includeArchived);
    }
  }

  static String? _blankToNull(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
}
