import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/modules.dart';
import '../../app/providers.dart';
import '../habits/habits_repository.dart';
import '../habits/habits_screen.dart';
import '../../core/dates.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../shared/brand_mark.dart';
import '../../shared/format.dart';
import '../../shared/live.dart';
import '../../shared/widgets.dart';
import '../finance/finance_screens.dart';
import '../notes/notes_screens.dart';
import '../reminders/reminders_screen.dart';
import '../tasks/planner_screen.dart';

String greetingFor(DateTime now) {
  final h = now.hour;
  if (h < 5) return 'Good night';
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

/// Which module a dashboard card belongs to.
const _cardModule = {
  'tasks': 'tasks',
  'reminders': 'reminders',
  'money': 'finance',
  'bills': 'finance',
  'shopping': 'shopping',
  'wellness': 'wellness',
  'habits': 'habits',
};

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final enabled = ref.watch(enabledModulesProvider);
    final fmt = ref.watch(fmtProvider);
    final now = DateTime.now();
    final name = s.displayName?.trim();
    final cards = [
      for (final c in s.visibleCards)
        if (_cardModule[c] == null || moduleOn(enabled, _cardModule[c]!)) c,
    ];
    final gap = s.compactDashboard ? 8.0 : 12.0;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(children: [
          const BrandMark(size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                name == null || name.isEmpty ? context.tr(greetingFor(now)) : '${context.tr(greetingFor(now))}, $name',
                style: Theme.of(context).textTheme.titleMedium,
                overflow: TextOverflow.ellipsis,
              ),
              Text(fmt.weekdayDate(now), style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ]),
        actions: [
          IconButton(tooltip: context.tr('Search'), icon: const Icon(Icons.search), onPressed: () => context.push('/search')),
          IconButton(tooltip: context.tr('Settings'), icon: const Icon(Icons.settings_outlined), onPressed: () => context.push('/more/settings')),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          for (final c in cards) ...[
            switch (c) {
              'tasks' => const _TasksCard(),
              'reminders' => const _RemindersCard(),
              'money' => const _MoneyCard(),
              'bills' => const _BillsCard(),
              'shopping' => const _ShoppingCard(),
              'wellness' => const _WellnessCard(),
              'habits' => const _HabitsCard(),
              'quick_actions' => _QuickActions(enabled: enabled),
              _ => const SizedBox.shrink(),
            },
            SizedBox(height: gap),
          ],
          if (cards.isEmpty)
            EmptyState(
              icon: Icons.dashboard_customize_outlined,
              text: context.tr('All dashboard cards are hidden.'),
              actionLabel: context.tr('Customise dashboard'),
              onAction: () => context.push('/more/settings/dashboard'),
            )
          else
            Center(
              child: TextButton.icon(
                onPressed: () => context.push('/more/settings/dashboard'),
                icon: const Icon(Icons.tune),
                label: Text(context.tr('Customise dashboard')),
              ),
            ),
        ],
      ),
    );
  }
}

class _TasksCard extends ConsumerWidget {
  const _TasksCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final repo = ref.watch(taskRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return SectionCard(
      title: context.tr("Today's tasks"),
      icon: Icons.check_circle_outline,
      onTap: () => context.go('/planner'),
      child: StreamWidget<(List<TaskRow>, int)>(
        create: () => liveQuery(db, {db.tasks}, () async {
          final s = Dates.startOfDay(DateTime.now());
          final rows = await (db.select(db.tasks)
                ..where((t) =>
                    t.deletedAt.isNull() &
                    t.isArchived.equals(false) &
                    t.parentId.isNull() &
                    t.status.equals('open') &
                    t.dueAt.isSmallerThanValue(s.add(const Duration(days: 1))))
                ..orderBy([(t) => OrderingTerm.asc(t.dueAt)])
                ..limit(5))
              .get();
          return (rows, await repo.countOpen(overdueOnly: true));
        }),
        builder: (c, data) {
          final (rows, overdue) = data;
          if (rows.isEmpty) return Text(c.tr('Nothing due today.'));
          return Column(children: [
            if (overdue > 0)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(c.tr('{n} overdue', {'n': overdue}), style: TextStyle(color: Theme.of(c).colorScheme.error)),
              ),
            for (final t in rows)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: false,
                title: Text(t.title),
                subtitle: t.dueAt == null
                    ? null
                    : Text(fmt.relative(t.dueAt!, today: c.tr('Today'), tomorrow: c.tr('Tomorrow'), yesterday: c.tr('Yesterday'))),
                onChanged: (_) async {
                  await repo.complete(t.id);
                  if (c.mounted) showSnack(c, c.tr('Task done'), actionLabel: c.tr('Undo'), onAction: () => repo.reopen(t.id));
                },
              ),
          ]);
        },
      ),
    );
  }
}

class _RemindersCard extends ConsumerWidget {
  const _RemindersCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final fmt = ref.watch(fmtProvider);
    return SectionCard(
      title: context.tr('Upcoming reminders'),
      icon: Icons.alarm,
      onTap: () => context.push('/more/reminders'),
      child: StreamWidget<List<ReminderRow>>(
        create: () => (db.select(db.reminders)
              ..where((r) => r.deletedAt.isNull() & r.status.equals('active') & r.nextOccurrenceAt.isNotNull())
              ..orderBy([(r) => OrderingTerm.asc(r.nextOccurrenceAt)])
              ..limit(4))
            .watch(),
        builder: (c, rows) => rows.isEmpty
            ? Text(c.tr('No reminders coming up.'))
            : Column(children: [
                for (final r in rows)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(r.kind == 'medication'
                        ? Icons.medication_outlined
                        : r.kind == 'bill'
                            ? Icons.receipt_long_outlined
                            : Icons.notifications_none),
                    title: Text(r.title),
                    trailing: Text(fmt.relative(r.nextOccurrenceAt!, today: c.tr('Today'), tomorrow: c.tr('Tomorrow'), yesterday: c.tr('Yesterday'))),
                    onTap: () => showReminderSheet(c, ref, existing: r),
                  ),
              ]),
      ),
    );
  }
}

class _MoneyCard extends ConsumerWidget {
  const _MoneyCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final repo = ref.watch(financeRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return SectionCard(
      title: context.tr('Money'),
      icon: Icons.account_balance_wallet_outlined,
      onTap: () => context.push('/more/finance'),
      child: StreamWidget(
        create: () => liveQuery(db, {db.transactions, db.financialAccounts}, () async {
          return (await repo.todaySummary(), await repo.monthSummary(), await repo.totalBalance());
        }),
        builder: (c, data) {
          final (today, month, balance) = data;
          Widget stat(String label, String value, [Color? color]) => Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: Theme.of(c).textTheme.bodySmall),
                  Text(value, style: Theme.of(c).textTheme.titleMedium?.copyWith(color: color)),
                ]),
              );
          return Row(children: [
            stat(c.tr('Spent today'), fmt.money(today.expenseMinor)),
            stat(c.tr('This month'), fmt.money(month.expenseMinor)),
            stat(c.tr('Balance'), fmt.money(balance), balance < 0 ? Theme.of(c).colorScheme.error : null),
          ]);
        },
      ),
    );
  }
}

class _BillsCard extends ConsumerWidget {
  const _BillsCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final repo = ref.watch(financeRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return SectionCard(
      title: context.tr('Bills due this week'),
      icon: Icons.receipt_long_outlined,
      onTap: () => context.push('/more/finance/bills'),
      child: StreamWidget<List<BillRow>>(
        create: () => liveQuery(db, {db.bills}, () => repo.upcomingBills(days: 7)),
        builder: (c, bills) => bills.isEmpty
            ? Text(c.tr('No bills due this week.'))
            : Column(children: [
                for (final b in bills)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(b.name),
                    subtitle: Text(fmt.date(b.dueAt)),
                    trailing: Text(fmt.money(b.amountMinor, b.currency)),
                  ),
              ]),
      ),
    );
  }
}

class _ShoppingCard extends ConsumerWidget {
  const _ShoppingCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final repo = ref.watch(shoppingRepoProvider);
    return SectionCard(
      title: context.tr('Shopping'),
      icon: Icons.shopping_cart_outlined,
      onTap: () => context.push('/more/shopping'),
      child: StreamWidget<int>(
        create: () => liveQuery(db, {db.shoppingItems, db.shoppingLists}, repo.openItemCount),
        builder: (c, n) => Text(n == 0 ? c.tr('Your shopping lists are clear.') : c.tr('{n} items still to buy', {'n': n})),
      ),
    );
  }
}

class _WellnessCard extends ConsumerWidget {
  const _WellnessCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(wellnessRepoProvider);
    final goal = ref.watch(settingsProvider.select((s) => s.waterGoalMl));
    return SectionCard(
      title: context.tr('Water today'),
      icon: Icons.water_drop_outlined,
      onTap: () => context.push('/more/wellness'),
      child: StreamWidget<int>(
        create: repo.watchWaterToday,
        builder: (c, ml) => Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.tr('{ml} of {goal} ml', {'ml': ml, 'goal': goal})),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: goal == 0 ? 0 : (ml / goal).clamp(0, 1).toDouble()),
            ]),
          ),
          const SizedBox(width: 12),
          FilledButton.tonalIcon(
            onPressed: () async {
              final id = await repo.addWater(250);
              if (c.mounted) showSnack(c, c.tr('Added 250 ml'), actionLabel: c.tr('Undo'), onAction: () => repo.deleteWater(id));
            },
            icon: const Icon(Icons.add),
            label: const Text('250 ml'),
          ),
        ]),
      ),
    );
  }
}

class _HabitsCard extends ConsumerWidget {
  const _HabitsCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(habitsRepoProvider);
    return SectionCard(
      title: context.tr('Habits'),
      icon: Icons.repeat,
      onTap: () => context.push('/more/habits'),
      padding: const EdgeInsets.fromLTRB(0, 12, 0, 6),
      child: StreamWidget<List<HabitStatus>>(
        create: repo.watchStatuses,
        builder: (c, list) {
          if (list.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(c.tr('No habits yet. Tap to add one.')),
            );
          }
          final done = list.where((h) => h.doneForPeriod).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(c.tr('{done} of {total} on track', {'done': done, 'total': list.length})),
            ),
            for (final h in list.take(3)) HabitTile(status: h, compact: true),
          ]);
        },
      ),
    );
  }
}

class _QuickActions extends ConsumerWidget {
  const _QuickActions({required this.enabled});
  final List<ModuleDef> enabled;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final large = ref.watch(settingsProvider).effectiveLargeIcons;
    final actions = <(IconData, String, VoidCallback)>[
      if (moduleOn(enabled, 'finance')) ...[
        (Icons.remove_circle_outline, 'Expense', () => showTransactionSheet(context, ref)),
        (Icons.add_circle_outline, 'Income', () => showTransactionSheet(context, ref, kind: 'income')),
      ],
      if (moduleOn(enabled, 'tasks')) (Icons.add_task, 'Task', () => showTaskSheet(context, ref)),
      if (moduleOn(enabled, 'reminders')) (Icons.alarm_add, 'Reminder', () => showReminderSheet(context, ref)),
      if (moduleOn(enabled, 'notes')) (Icons.note_add_outlined, 'Note', () => openNoteEditor(context)),
      if (moduleOn(enabled, 'shopping')) (Icons.add_shopping_cart, 'Shopping', () => context.push('/more/shopping')),
    ];
    if (actions.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      title: context.tr('Quick add'),
      icon: Icons.bolt,
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (icon, label, onTap) in actions)
          ActionChip(
            avatar: Icon(icon, size: large ? 26 : 18),
            label: Text(context.tr(label)),
            onPressed: onTap,
          ),
      ]),
    );
  }
}
