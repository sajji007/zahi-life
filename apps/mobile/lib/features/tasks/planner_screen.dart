import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/runtime_text.dart';
import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../core/dates.dart';
import '../../core/recurrence.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/live.dart';
import '../../shared/recurrence_picker.dart';
import '../../shared/widgets.dart';
import 'task_repository.dart';

const priorityLabels = ['Low', 'Normal', 'High', 'Urgent'];
const priorityColors = [Colors.grey, Brand.royalBlue, Brand.warning, Brand.danger];

class PlannerScreen extends ConsumerStatefulWidget {
  const PlannerScreen({super.key});
  @override
  ConsumerState<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends ConsumerState<PlannerScreen> {
  TaskFilter _filter = TaskFilter.today;
  TaskSort _sort = TaskSort.due;
  String _query = '';
  bool _calendar = false;
  DateTime _day = DateTime.now();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ZAppBar(
        title: Text(context.tr('Planner')),
        actions: [
          IconButton(
            tooltip: _calendar ? context.tr('List view') : context.tr('Calendar view'),
            icon: Icon(_calendar ? Icons.view_list : Icons.calendar_month),
            onPressed: () => setState(() => _calendar = !_calendar),
          ),
          PopupMenuButton<TaskSort>(
            tooltip: context.tr('Sort'),
            icon: const Icon(Icons.sort),
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (c) => [
              PopupMenuItem(value: TaskSort.due, child: Text(c.tr('By due date'))),
              PopupMenuItem(value: TaskSort.priority, child: Text(c.tr('By priority'))),
              PopupMenuItem(value: TaskSort.created, child: Text(c.tr('Newest first'))),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'planner_fab',
        onPressed: () async {
          final now = DateTime.now();
          final day = _calendar ? _day : now;
          final saved = await showTaskSheet(context, ref, due: DateTime(day.year, day.month, day.day, _calendar ? 18 : 0));
          if (saved == null || _calendar || !mounted) return;
          // Always show the list that holds the task just written.
          final today = saved.due != null && Dates.sameDay(saved.due!, now);
          final visible = _filter == TaskFilter.all || (_filter == TaskFilter.today && today);
          if (!visible) setState(() => _filter = today ? TaskFilter.today : TaskFilter.all);
        },
        icon: const Icon(Icons.add),
        label: Text(context.tr('Add task')),
      ),
      body: _calendar ? _calendarView() : _listView(),
    );
  }

  Widget _listView() {
    final repo = ref.watch(taskRepoProvider);
    final filters = <TaskFilter, String>{
      TaskFilter.today: context.tr('Today'),
      TaskFilter.upcoming: context.tr('Upcoming'),
      TaskFilter.overdue: context.tr('Overdue'),
      TaskFilter.all: context.tr('All open'),
      TaskFilter.completed: context.tr('Done'),
      TaskFilter.archived: context.tr('Archived'),
    };
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: TextField(
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: context.tr('Search tasks')),
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
      SizedBox(
        height: 52,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), children: [
          for (final e in filters.entries)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(label: Text(e.value), selected: _filter == e.key, onSelected: (_) => setState(() => _filter = e.key)),
            ),
        ]),
      ),
      if (_filter == TaskFilter.today) _TodayProgress(),
      Expanded(
        child: StreamWidget<List<TaskRow>>(
          keys: [_filter, _sort, _query],
          create: () => repo.watch(filter: _filter, sort: _sort, query: _query),
          builder: (context, tasks) => tasks.isEmpty
              ? EmptyState(icon: Icons.task_alt, text: context.tr('Nothing here. Enjoy your day!'))
              : ListView(padding: const EdgeInsets.only(bottom: 96), children: [for (final t in tasks) TaskTile(task: t)]),
        ),
      ),
    ]);
  }

  Widget _calendarView() {
    final repo = ref.watch(taskRepoProvider);
    final db = ref.watch(databaseProvider);
    final f = ref.watch(fmtProvider);
    final start = Dates.startOfWeek(_day);
    return Column(children: [
      Row(children: [
        IconButton(onPressed: () => setState(() => _day = _day.subtract(const Duration(days: 7))), icon: const Icon(Icons.chevron_left), tooltip: context.tr('Previous week')),
        Expanded(child: Text(f.month(_day), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium)),
        IconButton(onPressed: () => setState(() => _day = _day.add(const Duration(days: 7))), icon: const Icon(Icons.chevron_right), tooltip: context.tr('Next week')),
      ]),
      Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(builder: (c) {
              final d = start.add(Duration(days: i));
              final sel = Dates.sameDay(d, _day);
              final today = Dates.sameDay(d, DateTime.now());
              return InkWell(
                onTap: () => setState(() => _day = d),
                child: Container(
                  margin: const EdgeInsets.all(2),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: sel ? Theme.of(c).colorScheme.primary : null,
                    border: today && !sel ? Border.all(color: Theme.of(c).colorScheme.primary) : null,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(children: [
                    Text(f.weekdayDate(d).split(',').first, style: TextStyle(fontSize: 12, color: sel ? Colors.white : null)),
                    Text('${d.day}', style: TextStyle(fontWeight: FontWeight.w700, color: sel ? Colors.white : null)),
                  ]),
                ),
              );
            }),
          ),
      ]),
      const Divider(),
      Expanded(
        child: StreamWidget<(List<TaskRow>, List<ReminderRow>)>(
          keys: [Dates.ymd(_day)],
          create: () => liveQuery(db, {db.tasks, db.reminders}, () async {
            final s = Dates.startOfDay(_day), e = s.add(const Duration(days: 1));
            final tasks = await repo.dueBetween(s, e);
            final rems = await (db.select(db.reminders)
                  ..where((r) => r.deletedAt.isNull() & r.status.equals('active') & r.nextOccurrenceAt.isBiggerOrEqualValue(s) & r.nextOccurrenceAt.isSmallerThanValue(e)))
                .get();
            return (tasks.where((t) => t.parentId == null).toList(), rems);
          }),
          builder: (context, d) => (d.$1.isEmpty && d.$2.isEmpty)
              ? EmptyState(icon: Icons.event_available, text: context.tr('Nothing planned for this day.'))
              : ListView(padding: const EdgeInsets.only(bottom: 96), children: [
                  for (final r in d.$2)
                    ListTile(
                      leading: const Icon(Icons.alarm),
                      title: Text(r.title),
                      subtitle: Text(f.time(r.nextOccurrenceAt!)),
                    ),
                  for (final t in d.$1) TaskTile(task: t),
                ]),
        ),
      ),
    ]);
  }
}

class _TodayProgress extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final repo = ref.watch(taskRepoProvider);
    return StreamWidget<(int, int)>(
      create: () => liveQuery(db, {db.tasks}, () => repo.progressForDay(DateTime.now())),
      builder: (context, p) => p.$2 == 0
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(children: [
                Expanded(child: LinearProgressIndicator(value: p.$1 / p.$2, minHeight: 8)),
                const SizedBox(width: 12),
                Text(context.tr('{done} of {total} done', {'done': p.$1, 'total': p.$2})),
              ]),
            ),
    );
  }
}

class TaskTile extends ConsumerWidget {
  const TaskTile({super.key, required this.task, this.dense = false});
  final TaskRow task;
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(taskRepoProvider);
    final f = ref.watch(fmtProvider);
    final done = task.status == 'done';
    final overdue = !done && TaskRepository.isLate(task.dueAt, DateTime.now());
    final rule = RecurrenceRule.decode(task.recurrence);
    return Dismissible(
      key: ValueKey('task-${task.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
          color: Brand.danger, alignment: AlignmentDirectional.centerEnd, padding: const EdgeInsets.all(16),
          child: const Icon(Icons.delete, color: Colors.white)),
      onDismissed: (_) async {
        await repo.softDelete(task.id);
        if (context.mounted) {
          showSnack(context, context.tr('Task deleted'), actionLabel: context.tr('Undo'), onAction: () => repo.restore(task.id));
        }
      },
      child: ListTile(
        dense: dense,
        leading: Checkbox(
          value: done,
          semanticLabel: context.tr('Mark done'),
          onChanged: (v) async {
            if (v == true) {
              final next = await repo.complete(task.id);
              if (context.mounted && next != null) showSnack(context, context.tr('Done. Next one added.'));
            } else {
              await repo.reopen(task.id);
            }
          },
        ),
        title: Text(task.title, style: done ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
        subtitle: Wrap(spacing: 8, children: [
          if (task.dueAt != null)
            Text(
              f.relative(task.dueAt!, today: context.tr('Today'), tomorrow: context.tr('Tomorrow'), yesterday: context.tr('Yesterday')),
              style: TextStyle(color: overdue ? Brand.danger : null),
            ),
          if (rule.repeats) Text('↻ ${describeRecurrence(rule, context.tr)}'),
        ]),
        trailing: task.priority >= 2 ? Icon(Icons.flag, color: priorityColors[task.priority], semanticLabel: context.tr(priorityLabels[task.priority])) : null,
        onTap: () => showTaskSheet(context, ref, existing: task),
      ),
    );
  }
}

Future<({DateTime? due})?> showTaskSheet(BuildContext context, WidgetRef ref, {TaskRow? existing, DateTime? due}) =>
    showFormSheet<({DateTime? due})>(context, (c) => _TaskForm(existing: existing, due: due));

class _TaskForm extends ConsumerStatefulWidget {
  const _TaskForm({this.existing, this.due});
  final TaskRow? existing;
  final DateTime? due;
  @override
  ConsumerState<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends ConsumerState<_TaskForm> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _notes = TextEditingController(text: widget.existing?.notes ?? '');
  late DateTime? _due = widget.existing?.dueAt ?? widget.due;
  late int _priority = widget.existing?.priority ?? 1;
  late RecurrenceRule _rule = RecurrenceRule.decode(widget.existing?.recurrence);
  late String? _category = widget.existing?.categoryId;
  final _subtask = TextEditingController();
  bool _remind = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.existing case final t?) {
      _remind = false;
      ref.read(taskRepoProvider).reminderFor(t.id).then((r) {
        if (mounted) setState(() => _remind = r != null && r.status == 'active');
      });
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _subtask.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      showSnack(context, context.tr('Please write what needs to be done.'));
      return;
    }
    if (_rule.repeats && _due == null) {
      showSnack(context, context.tr('A repeating task needs a due date.'));
      return;
    }
    final repo = ref.read(taskRepoProvider);
    setState(() => _busy = true);
    try {
      var id = widget.existing?.id;
      if (widget.existing == null) {
        id = await repo.add(
            title: _title.text, notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(), dueAt: _due, priority: _priority, recurrence: _rule, categoryId: _category);
      } else {
        await repo.update(widget.existing!.copyWith(
          title: _title.text.trim(),
          notes: Value(_notes.text.trim().isEmpty ? null : _notes.text.trim()),
          dueAt: Value(_due),
          priority: _priority,
          recurrence: Value(_rule.encode()),
          categoryId: Value(_category),
        ));
      }
      if (_remind && _due != null) await ref.read(notificationServiceProvider).requestPermission();
      await repo.setReminder(id!, _remind);
      if (mounted) Navigator.pop(context, (due: _due));
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = ref.watch(fmtProvider);
    final repo = ref.read(taskRepoProvider);
    final t = widget.existing;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(t == null ? context.tr('New task') : context.tr('Edit task'), style: Theme.of(context).textTheme.titleLarge)),
        if (t != null)
          IconButton(
            tooltip: t.isArchived ? context.tr('Unarchive') : context.tr('Archive'),
            icon: Icon(t.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined),
            onPressed: () async {
              await repo.archive(t.id, !t.isArchived);
              if (context.mounted) Navigator.pop(context);
            },
          ),
      ]),
      const SizedBox(height: 12),
      TextField(controller: _title, autofocus: t == null, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: context.tr('Task'))),
      const SizedBox(height: 12),
      TextField(controller: _notes, maxLines: 3, minLines: 1, decoration: InputDecoration(labelText: context.tr('Notes (optional)'))),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event),
        title: Text(_due == null ? context.tr('No due date') : (_due!.hour == 0 && _due!.minute == 0 ? f.date(_due!) : f.dateTime(_due!))),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (_due != null) IconButton(tooltip: context.tr('Clear'), onPressed: () => setState(() => _due = null), icon: const Icon(Icons.close)),
          TextButton(
              onPressed: () async {
                final d = await pickDateTime(context, initial: _due);
                if (d != null) setState(() => _due = d);
              },
              child: Text(context.tr('Set'))),
        ]),
      ),
      if (TaskRepository.reminderTime(_due) case final at? when at.isAfter(DateTime.now()))
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.notifications_active_outlined),
          value: _remind,
          onChanged: (v) => setState(() => _remind = v),
          title: Text(context.tr('Remind me at {time}', {'time': f.time(at)})),
        ),
      Text(context.tr('Priority'), style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 4),
      SegmentedButton<int>(
        segments: [for (var i = 0; i < 4; i++) ButtonSegment(value: i, label: Text(context.tr(priorityLabels[i])))],
        selected: {_priority},
        onSelectionChanged: (s) => setState(() => _priority = s.first),
      ),
      const SizedBox(height: 12),
      StreamWidget<List<TaskCategoryRow>>(
        create: repo.watchCategories,
        builder: (c, cats) => DropdownButtonFormField<String?>(
          isExpanded: true,
          initialValue: cats.any((x) => x.id == _category) ? _category : null,
          decoration: InputDecoration(labelText: context.tr('List')),
          items: [
            DropdownMenuItem(value: null, child: Text(context.tr('None'))),
            for (final cat in cats) DropdownMenuItem(value: cat.id, child: Text(context.tr(cat.name))),
          ],
          onChanged: (v) => setState(() => _category = v),
        ),
      ),
      const SizedBox(height: 12),
      RecurrencePicker(value: _rule, anchor: _due, onChanged: (r) => setState(() => _rule = r)),
      if (t != null) ...[
        const SizedBox(height: 16),
        Text(context.tr('Subtasks'), style: Theme.of(context).textTheme.labelLarge),
        StreamWidget<List<TaskRow>>(
          create: () => repo.watchSubtasks(t.id),
          builder: (c, subs) => Column(children: [
            for (final s in subs)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: s.status == 'done',
                title: Text(s.title),
                onChanged: (v) => v == true ? repo.complete(s.id) : repo.reopen(s.id),
                secondary: IconButton(icon: const Icon(Icons.close), tooltip: context.tr('Delete'), onPressed: () => repo.softDelete(s.id)),
              ),
          ]),
        ),
        Row(children: [
          Expanded(child: TextField(controller: _subtask, decoration: InputDecoration(hintText: context.tr('Add a subtask')))),
          IconButton(
            tooltip: context.tr('Add'),
            icon: const Icon(Icons.add),
            onPressed: () async {
              if (_subtask.text.trim().isEmpty) return;
              await repo.add(title: _subtask.text, parentId: t.id);
              _subtask.clear();
            },
          ),
        ]),
      ],
      const SizedBox(height: 16),
      FilledButton(onPressed: _busy ? null : _save, child: Text(context.tr('Save'))),
    ]);
  }
}
