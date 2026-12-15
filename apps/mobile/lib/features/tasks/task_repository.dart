import 'package:drift/drift.dart';

import '../../core/dates.dart';
import '../../core/ids.dart';
import '../../core/recurrence.dart';
import '../../database/app_database.dart';

enum TaskFilter { today, upcoming, overdue, all, completed, archived }

enum TaskSort { due, priority, created }

class TaskRepository {
  TaskRepository(this.db);
  final AppDatabase db;

  Future<String> add({
    required String title,
    String? notes,
    String? categoryId,
    String? parentId,
    int priority = 1,
    DateTime? dueAt,
    RecurrenceRule recurrence = RecurrenceRule.once,
    String? familyMemberId,
  }) async {
    if (title.trim().isEmpty) throw ArgumentError('title');
    if (priority < 0 || priority > 3) throw ArgumentError('priority');
    final id = newId();
    final now = DateTime.now();
    await db.into(db.tasks).insert(TasksCompanion.insert(
        id: id, title: title.trim(), notes: Value(notes), categoryId: Value(categoryId), parentId: Value(parentId),
        priority: Value(priority), dueAt: Value(dueAt), recurrence: Value(recurrence.encode()),
        familyMemberId: Value(familyMemberId), createdAt: now, updatedAt: now));
    return id;
  }

  Future<void> update(TaskRow t) => db.update(db.tasks).replace(t.copyWith(updatedAt: DateTime.now()));

  /// Completing a recurring task creates the next instance (same title, next
  /// due date) inside one transaction so nothing is lost or duplicated.
  Future<String?> complete(String id, {DateTime? at}) async {
    return db.transaction(() async {
      final t = await (db.select(db.tasks)..where((x) => x.id.equals(id))).getSingle();
      if (t.status == 'done') return null;
      final now = at ?? DateTime.now();
      await (db.update(db.tasks)..where((x) => x.id.equals(id)))
          .write(TasksCompanion(status: const Value('done'), completedAt: Value(now), updatedAt: Value(now)));
      final rule = RecurrenceRule.decode(t.recurrence);
      if (rule.repeats && t.dueAt != null) {
        final next = rule.nextAfter(t.dueAt!, t.dueAt!.isAfter(now) ? t.dueAt! : now);
        if (next != null) {
          return add(
              title: t.title, notes: t.notes, categoryId: t.categoryId, priority: t.priority, dueAt: next,
              recurrence: rule, familyMemberId: t.familyMemberId);
        }
      }
      return null;
    });
  }

  Future<void> reopen(String id) => (db.update(db.tasks)..where((x) => x.id.equals(id)))
      .write(TasksCompanion(status: const Value('open'), completedAt: const Value(null), updatedAt: Value(DateTime.now())));

  Future<void> archive(String id, [bool archived = true]) =>
      (db.update(db.tasks)..where((x) => x.id.equals(id))).write(TasksCompanion(isArchived: Value(archived)));

  Future<void> softDelete(String id) =>
      (db.update(db.tasks)..where((x) => x.id.equals(id))).write(TasksCompanion(deletedAt: Value(DateTime.now())));

  Future<void> restore(String id) =>
      (db.update(db.tasks)..where((x) => x.id.equals(id))).write(const TasksCompanion(deletedAt: Value(null)));

  Stream<List<TaskRow>> watch({TaskFilter filter = TaskFilter.all, TaskSort sort = TaskSort.due, String? query, String? categoryId, DateTime? now}) {
    final n = now ?? DateTime.now();
    final sod = Dates.startOfDay(n);
    final eod = sod.add(const Duration(days: 1));
    final q = db.select(db.tasks)..where((t) => t.deletedAt.isNull() & t.parentId.isNull());
    switch (filter) {
      case TaskFilter.today:
        q.where((t) => t.status.equals('open') & t.isArchived.equals(false) & t.dueAt.isSmallerThanValue(eod));
      case TaskFilter.upcoming:
        q.where((t) => t.status.equals('open') & t.isArchived.equals(false) & t.dueAt.isBiggerOrEqualValue(eod));
      case TaskFilter.overdue:
        q.where((t) => t.status.equals('open') & t.isArchived.equals(false) & t.dueAt.isSmallerThanValue(n));
      case TaskFilter.all:
        q.where((t) => t.status.equals('open') & t.isArchived.equals(false));
      case TaskFilter.completed:
        q.where((t) => t.status.equals('done') & t.isArchived.equals(false));
      case TaskFilter.archived:
        q.where((t) => t.isArchived.equals(true));
    }
    if (categoryId != null) q.where((t) => t.categoryId.equals(categoryId));
    if (query != null && query.trim().isNotEmpty) {
      final like = '%${query.trim()}%';
      q.where((t) => t.title.like(like) | t.notes.like(like));
    }
    q.orderBy([
      switch (sort) {
        TaskSort.due => (t) => OrderingTerm(expression: t.dueAt, mode: OrderingMode.asc, nulls: NullsOrder.last),
        TaskSort.priority => (t) => OrderingTerm.desc(t.priority),
        TaskSort.created => (t) => OrderingTerm.desc(t.createdAt),
      }
    ]);
    return q.watch();
  }

  Stream<List<TaskRow>> watchSubtasks(String parentId) =>
      (db.select(db.tasks)..where((t) => t.parentId.equals(parentId) & t.deletedAt.isNull())).watch();

  Stream<List<TaskCategoryRow>> watchCategories() =>
      (db.select(db.taskCategories)..where((c) => c.isArchived.equals(false))).watch();

  Future<String> addCategory(String name) async {
    final id = newId();
    final now = DateTime.now();
    await db.into(db.taskCategories).insert(
        TaskCategoriesCompanion.insert(id: id, name: name.trim(), createdAt: now, updatedAt: now));
    return id;
  }

  /// (done, total) for top-level tasks due on [day]; used for progress bars.
  Future<(int, int)> progressForDay(DateTime day) async {
    final s = Dates.startOfDay(day), e = s.add(const Duration(days: 1));
    final rows = await (db.select(db.tasks)
          ..where((t) => t.deletedAt.isNull() & t.parentId.isNull() & t.dueAt.isBiggerOrEqualValue(s) & t.dueAt.isSmallerThanValue(e)))
        .get();
    return (rows.where((r) => r.status == 'done').length, rows.length);
  }

  Future<List<TaskRow>> dueBetween(DateTime from, DateTime to) => (db.select(db.tasks)
        ..where((t) => t.deletedAt.isNull() & t.isArchived.equals(false) & t.dueAt.isBiggerOrEqualValue(from) & t.dueAt.isSmallerThanValue(to))
        ..orderBy([(t) => OrderingTerm.asc(t.dueAt)]))
      .get();

  Future<int> countOpen({bool overdueOnly = false, DateTime? now}) async {
    final n = now ?? DateTime.now();
    final q = db.selectOnly(db.tasks)
      ..addColumns([db.tasks.id.count()])
      ..where(db.tasks.deletedAt.isNull() & db.tasks.status.equals('open') & db.tasks.isArchived.equals(false));
    if (overdueOnly) q.where(db.tasks.dueAt.isSmallerThanValue(n));
    return (await q.getSingle()).read(db.tasks.id.count()) ?? 0;
  }
}
