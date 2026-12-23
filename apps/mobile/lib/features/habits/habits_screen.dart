import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/recurrence.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../wellness/wellness_screen.dart' show syncRemindersFromRef;
import 'habits_repository.dart';
import '../../core/digits.dart';

final habitsRepoProvider = Provider((ref) => HabitsRepository(ref.watch(databaseProvider)));

class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: ZAppBar(
            title: Text(context.tr('Habits & goals')),
            bottom: TabBar(tabs: [Tab(text: context.tr('Habits')), Tab(text: context.tr('Goals'))]),
          ),
          body: const TabBarView(children: [_HabitsTab(), _GoalsTab()]),
          floatingActionButton: Builder(
            builder: (c) => FloatingActionButton.extended(
              heroTag: 'habits_add',
              onPressed: () {
                final tab = DefaultTabController.of(c).index;
                if (tab == 0) {
                  showFormSheet<void>(c, (_) => const HabitForm());
                } else {
                  showFormSheet<void>(c, (_) => const GoalForm());
                }
              },
              icon: const Icon(Icons.add),
              label: Text(context.tr('Add')),
            ),
          ),
        ),
      );
}

class _HabitsTab extends ConsumerStatefulWidget {
  const _HabitsTab();
  @override
  ConsumerState<_HabitsTab> createState() => _HabitsTabState();
}

class _HabitsTabState extends ConsumerState<_HabitsTab> {
  bool _archived = false;

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(habitsRepoProvider);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Row(children: [
          ChoiceChip(label: Text(context.tr('Active')), selected: !_archived, onSelected: (_) => setState(() => _archived = false)),
          const SizedBox(width: 8),
          ChoiceChip(label: Text(context.tr('Archived')), selected: _archived, onSelected: (_) => setState(() => _archived = true)),
        ]),
      ),
      Expanded(
        child: StreamWidget<List<HabitStatus>>(
          keys: [_archived],
          create: () => repo.watchStatuses(archived: _archived),
          builder: (c, list) {
            if (list.isEmpty) {
              return EmptyState(
                icon: Icons.repeat,
                text: _archived ? c.tr('No archived habits.') : c.tr('Build a habit one day at a time. Add your first habit.'),
                actionLabel: _archived ? null : c.tr('Add habit'),
                onAction: _archived ? null : () => showFormSheet<void>(c, (_) => const HabitForm()),
              );
            }
            return ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 96),
              children: [for (final s in list) HabitTile(status: s)],
            );
          },
        ),
      ),
    ]);
  }
}

class HabitTile extends ConsumerWidget {
  const HabitTile({super.key, required this.status, this.compact = false});
  final HabitStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final h = status.habit;
    final repo = ref.read(habitsRepoProvider);
    final period = h.frequency == 'weekly' ? context.tr('this week') : context.tr('today');
    final progress = '${status.periodCount}/${h.targetPerPeriod} $period';
    return SectionCard(
      onTap: compact ? null : () => _menu(context, ref),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(h.name, style: t.textTheme.titleMedium),
            const SizedBox(height: 2),
            Text(
              h.streaksEnabled && status.streak > 0
                  ? '$progress · ${context.tr('{n} streak', {'n': status.streak})}'
                  : progress,
              style: t.textTheme.bodySmall,
            ),
            if (!compact) ...[
              const SizedBox(height: 8),
              Semantics(
                label: context.tr('Last 7 days'),
                child: Row(children: [
                  for (final c in status.last7)
                    Container(
                      width: 14,
                      height: 14,
                      margin: const EdgeInsetsDirectional.only(end: 4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c > 0 ? t.colorScheme.secondary : t.colorScheme.surfaceContainerHighest,
                      ),
                    ),
                ]),
              ),
            ],
          ]),
        ),
        if (status.doneForPeriod)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: Icon(Icons.check_circle, color: t.colorScheme.secondary, semanticLabel: context.tr('Done')),
          ),
        IconButton.filledTonal(
          tooltip: context.tr('Log once'),
          icon: const Icon(Icons.add),
          onPressed: h.isArchived
              ? null
              : () async {
                  final n = await repo.increment(h.id);
                  if (context.mounted) {
                    showSnack(context, context.tr('{name}: {n} today', {'name': h.name, 'n': n}),
                        actionLabel: context.tr('Undo'), onAction: () => repo.setCount(h.id, DateTime.now(), n - 1));
                  }
                },
        ),
      ]),
    );
  }

  Future<void> _menu(BuildContext context, WidgetRef ref) async {
    final h = status.habit;
    final repo = ref.read(habitsRepoProvider);
    final choice = await showModalBottomSheet<String>(
      useRootNavigator: true,
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: Text(c.tr('Edit')), onTap: () => Navigator.pop(c, 'edit')),
          ListTile(
              leading: const Icon(Icons.exposure),
              title: Text(c.tr('Change today\'s count')),
              onTap: () => Navigator.pop(c, 'count')),
          ListTile(
            leading: Icon(h.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined),
            title: Text(h.isArchived ? c.tr('Restore') : c.tr('Archive')),
            onTap: () => Navigator.pop(c, 'archive'),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: Theme.of(c).colorScheme.error),
            title: Text(c.tr('Delete')),
            onTap: () => Navigator.pop(c, 'delete'),
          ),
        ]),
      ),
    );
    if (!context.mounted || choice == null) return;
    switch (choice) {
      case 'edit':
        await showFormSheet<void>(context, (_) => HabitForm(habit: h));
      case 'count':
        final c = TextEditingController(text: '${status.today}');
        final v = await showDialog<String>(
          context: context,
          builder: (d) => AlertDialog(
            title: Text(d.tr('Today\'s count')),
            content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d), child: Text(d.tr('Cancel'))),
              FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: Text(d.tr('Save'))),
            ],
          ),
        );
        final n = readInt(v ?? '');
        if (n != null && n >= 0 && n <= 999) await repo.setCount(h.id, DateTime.now(), n);
      case 'archive':
        await repo.setArchived(h.id, !h.isArchived);
        await _setHabitReminders(ref, h.id, h.isArchived ? 'active' : 'paused');
      case 'delete':
        final ok = await confirmDialog(context,
            title: context.tr('Delete this habit?'),
            body: context.tr('Its history and reminder are deleted too. This cannot be undone.'),
            confirm: context.tr('Delete'),
            danger: true);
        if (!ok) return;
        await _removeHabitReminders(ref, h.id);
        await repo.deleteHabit(h.id);
    }
  }
}

Future<void> _removeHabitReminders(WidgetRef ref, String habitId) async {
  final db = ref.read(databaseProvider);
  final rows = await (db.select(db.reminders)..where((r) => r.linkedEntity.equals('habit') & r.linkedId.equals(habitId))).get();
  for (final r in rows) {
    await ref.read(reminderRepoProvider).softDelete(r.id);
  }
  await syncRemindersFromRef(ref);
}

Future<void> _setHabitReminders(WidgetRef ref, String habitId, String status) async {
  final db = ref.read(databaseProvider);
  final rows = await (db.select(db.reminders)
        ..where((r) => r.linkedEntity.equals('habit') & r.linkedId.equals(habitId) & r.deletedAt.isNull()))
      .get();
  for (final r in rows) {
    await ref.read(reminderRepoProvider).setStatus(r.id, status);
  }
  await syncRemindersFromRef(ref);
}

class HabitForm extends ConsumerStatefulWidget {
  const HabitForm({super.key, this.habit});
  final HabitRow? habit;
  @override
  ConsumerState<HabitForm> createState() => _HabitFormState();
}

class _HabitFormState extends ConsumerState<HabitForm> {
  late final _name = TextEditingController(text: widget.habit?.name ?? '');
  late String _freq = widget.habit?.frequency ?? 'daily';
  late int _target = widget.habit?.targetPerPeriod ?? 1;
  late int? _time = widget.habit?.reminderTimeMin;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.habit == null ? context.tr('New habit') : context.tr('Edit habit'), style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      TextField(
        controller: _name,
        autofocus: widget.habit == null,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: context.tr('Habit'), hintText: context.tr('e.g. Read 10 pages')),
      ),
      const SizedBox(height: 12),
      SegmentedButton<String>(
        segments: [
          ButtonSegment(value: 'daily', label: Text(context.tr('Daily'))),
          ButtonSegment(value: 'weekly', label: Text(context.tr('Weekly'))),
        ],
        selected: {_freq},
        onSelectionChanged: (s) => setState(() => _freq = s.first),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: Text(_freq == 'weekly' ? context.tr('Times per week') : context.tr('Times per day'))),
        IconButton(onPressed: _target > 1 ? () => setState(() => _target--) : null, icon: const Icon(Icons.remove)),
        Text('$_target', style: Theme.of(context).textTheme.titleMedium),
        IconButton(onPressed: _target < 50 ? () => setState(() => _target++) : null, icon: const Icon(Icons.add)),
      ]),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(context.tr('Daily reminder')),
        subtitle: _time == null ? null : Text(fmt.time(DateTime(2000, 1, 1, _time! ~/ 60, _time! % 60))),
        value: _time != null,
        onChanged: (v) async {
          if (!v) return setState(() => _time = null);
          final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 20, minute: 0));
          if (t != null) setState(() => _time = t.hour * 60 + t.minute);
        },
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(context.tr('Save')),
      ),
    ]);
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      showSnack(context, context.tr('Please enter a name.'));
      return;
    }
    setState(() => _saving = true);
    try {
      final repo = ref.read(habitsRepoProvider);
      String id;
      if (widget.habit == null) {
        id = await repo.addHabit(name: _name.text, frequency: _freq, target: _target, reminderTimeMin: _time);
      } else {
        id = widget.habit!.id;
        await repo.updateHabit(id, name: _name.text, frequency: _freq, target: _target, reminderTimeMin: _time);
        await _removeHabitReminders(ref, id);
      }
      if (_time != null) {
        await ref.read(notificationServiceProvider).requestPermission();
        final now = DateTime.now();
        await ref.read(reminderRepoProvider).create(
              title: _name.text.trim(),
              startAt: DateTime(now.year, now.month, now.day, _time! ~/ 60, _time! % 60),
              kind: 'habit',
              recurrence: RecurrenceRule.daily,
              linkedEntity: 'habit',
              linkedId: id,
            );
        await syncRemindersFromRef(ref);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showError(context, e);
      }
    }
  }
}

// Goals -------------------------------------------------------------------

class _GoalsTab extends ConsumerWidget {
  const _GoalsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(habitsRepoProvider);
    return StreamWidget<List<GoalWithMilestones>>(
      create: () => repo.watchGoals(),
      builder: (c, goals) {
        if (goals.isEmpty) {
          return EmptyState(
            icon: Icons.flag_outlined,
            text: c.tr('Set a goal and break it into small steps.'),
            actionLabel: c.tr('Add goal'),
            onAction: () => showFormSheet<void>(c, (_) => const GoalForm()),
          );
        }
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 96),
          children: [for (final g in goals) _GoalCard(g)],
        );
      },
    );
  }
}

class _GoalCard extends ConsumerWidget {
  const _GoalCard(this.g);
  final GoalWithMilestones g;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final fmt = ref.watch(fmtProvider);
    final repo = ref.read(habitsRepoProvider);
    final goal = g.goal;
    final achieved = goal.status == 'achieved';
    return SectionCard(
      title: goal.title,
      icon: achieved ? Icons.emoji_events_outlined : Icons.flag_outlined,
      action: PopupMenuButton<String>(
        onSelected: (v) async {
          switch (v) {
            case 'edit':
              await showFormSheet<void>(context, (_) => GoalForm(goal: goal));
            case 'achieved':
              await repo.setGoalStatus(goal.id, achieved ? 'active' : 'achieved');
            case 'archive':
              await repo.setGoalStatus(goal.id, 'archived');
              if (context.mounted) {
                showSnack(context, context.tr('Goal archived'),
                    actionLabel: context.tr('Undo'), onAction: () => repo.setGoalStatus(goal.id, goal.status));
              }
            case 'delete':
              final ok = await confirmDialog(context,
                  title: context.tr('Delete this goal?'), confirm: context.tr('Delete'), danger: true);
              if (ok) await repo.deleteGoal(goal.id);
          }
        },
        itemBuilder: (c) => [
          PopupMenuItem(value: 'edit', child: Text(c.tr('Edit'))),
          PopupMenuItem(value: 'achieved', child: Text(achieved ? c.tr('Mark as active') : c.tr('Mark as achieved'))),
          PopupMenuItem(value: 'archive', child: Text(c.tr('Archive'))),
          PopupMenuItem(value: 'delete', child: Text(c.tr('Delete'))),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (goal.description != null) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(goal.description!)),
        if (goal.targetDate != null)
          Text(context.tr('Target: {date}', {'date': fmt.date(goal.targetDate!)}), style: t.textTheme.bodySmall),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: g.progress, minHeight: 8, borderRadius: BorderRadius.circular(4)),
        const SizedBox(height: 4),
        Text(
          g.milestones.isEmpty
              ? (achieved ? context.tr('Achieved') : context.tr('No steps yet'))
              : context.tr('{done} of {total} steps done', {'done': g.done, 'total': g.milestones.length}),
          style: t.textTheme.bodySmall,
        ),
        for (final m in g.milestones)
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: m.done,
            title: Text(m.title, style: m.done ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
            onChanged: (v) => repo.setMilestoneDone(m.id, v ?? false),
            secondary: IconButton(
              tooltip: context.tr('Delete step'),
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => repo.deleteMilestone(m.id),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () async {
              final c = TextEditingController();
              final v = await showDialog<String>(
                context: context,
                builder: (d) => AlertDialog(
                  title: Text(d.tr('Add step')),
                  content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.sentences),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(d), child: Text(d.tr('Cancel'))),
                    FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: Text(d.tr('Add'))),
                  ],
                ),
              );
              if (v != null && v.isNotEmpty) await repo.addMilestone(goal.id, v);
            },
            icon: const Icon(Icons.add),
            label: Text(context.tr('Add step')),
          ),
        ),
      ]),
    );
  }
}

class GoalForm extends ConsumerStatefulWidget {
  const GoalForm({super.key, this.goal});
  final GoalRow? goal;
  @override
  ConsumerState<GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends ConsumerState<GoalForm> {
  late final _title = TextEditingController(text: widget.goal?.title ?? '');
  late final _desc = TextEditingController(text: widget.goal?.description ?? '');
  final _steps = TextEditingController();
  late DateTime? _date = widget.goal?.targetDate;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _steps.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final isNew = widget.goal == null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(isNew ? context.tr('New goal') : context.tr('Edit goal'), style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      TextField(
        controller: _title,
        autofocus: isNew,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: context.tr('Goal')),
      ),
      const SizedBox(height: 8),
      TextField(controller: _desc, maxLines: 2, decoration: InputDecoration(labelText: context.tr('Why it matters (optional)'))),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event_outlined),
        title: Text(_date == null ? context.tr('No target date') : fmt.date(_date!)),
        trailing: _date == null ? null : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(() => _date = null)),
        onTap: () async {
          final d = await pickDateTime(context, initial: _date, withTime: false);
          if (d != null) setState(() => _date = d);
        },
      ),
      if (isNew)
        TextField(
          controller: _steps,
          maxLines: 4,
          decoration: InputDecoration(labelText: context.tr('Steps, one per line (optional)')),
        ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: () async {
          if (_title.text.trim().isEmpty) return showSnack(context, context.tr('Please enter a goal.'));
          final repo = ref.read(habitsRepoProvider);
          try {
            if (isNew) {
              await repo.addGoal(title: _title.text, description: _desc.text, targetDate: _date, milestones: _steps.text.split('\n'));
            } else {
              await repo.updateGoal(widget.goal!.id, title: _title.text, description: _desc.text, targetDate: _date);
            }
            if (context.mounted) Navigator.pop(context);
          } catch (e) {
            if (context.mounted) showError(context, e);
          }
        },
        child: Text(context.tr('Save')),
      ),
    ]);
  }
}
