import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/modules.dart';
import '../../app/providers.dart';
import '../habits/habits_repository.dart';
import '../habits/habits_screen.dart';
import '../../core/branding.dart';
import '../../core/dates.dart';
import '../../core/runtime_text.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../shared/brand_mark.dart';
import '../../shared/clock.dart';
import '../../shared/depth.dart';
import '../islam/islam_screens.dart';
import '../../services/remote_config.dart';
import '../../shared/format.dart';
import '../../shared/live.dart';
import '../../shared/widgets.dart';
import '../finance/finance_screens.dart';
import '../notes/notes_screens.dart';
import '../reminders/reminders_screen.dart';
import '../tasks/planner_screen.dart';
import '../assistant/listen_request.dart';
import '../daily/my_day_card.dart';

String greetingFor(DateTime now) {
  final h = now.hour;
  if (h < 5) return 'Good night';
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

/// Which module a dashboard card belongs to.
const _cardModule = {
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
    final cards = [
      for (final c in s.visibleCards)
        if (_cardModule[c] == null || moduleOn(enabled, _cardModule[c]!)) c,
    ];
    final gap = s.compactDashboard ? 8.0 : 12.0;
    // Cards look up "today" once when they are made, so a new day makes new cards.
    final day = Dates.ymd(ref.watch(todayProvider));
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(children: [
          const BrandMark(size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Text(Brand.productName,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: Brand.deepBlue),
                overflow: TextOverflow.ellipsis),
          ),
        ]),
        actions: [
          IconButton(tooltip: context.tr('Search'), icon: const Icon(Icons.search), onPressed: () => context.push('/search')),
          IconButton(tooltip: context.tr('Settings'), icon: const Icon(Icons.settings_outlined), onPressed: () => context.push('/more/settings')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 96),
        children: [
          const _HeroHeader(),
          _QuickActions(enabled: enabled),
          SizedBox(height: gap),
          const _Announcements(),
          const DaySetupCard(),
          const MyDayCard(),
          SizedBox(height: gap),
          if (moduleOn(enabled, 'islam')) ...[const NextPrayerCard(), SizedBox(height: gap)],
          for (final c in cards) ...[
            KeyedSubtree(
              key: ValueKey('$c $day'),
              child: switch (c) {
              'reminders' => const _RemindersCard(),
              'money' => const _MoneyCard(),
              'bills' => const _BillsCard(),
              'shopping' => const _ShoppingCard(),
              'wellness' => const _WellnessCard(),
              'habits' => const _HabitsCard(),
              _ => const SizedBox.shrink(),
              },
            ),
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

class _RemindersCard extends ConsumerWidget {
  const _RemindersCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final fmt = ref.watch(fmtProvider);
    return SectionCard(
      accent: Brand.accentFor('reminders'),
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
                    title: Text(localizeTitle(r.title, c.tr)),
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
      accent: Brand.accentFor('finance'),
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
      accent: Brand.accentFor('finance'),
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
      accent: Brand.accentFor('shopping'),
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
      accent: Brand.accentFor('wellness'),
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
      accent: Brand.accentFor('habits'),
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

/// One-tap adding, right under the greeting: the things people write daily.
class _QuickActions extends ConsumerWidget {
  const _QuickActions({required this.enabled});
  final List<ModuleDef> enabled;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final large = ref.watch(settingsProvider).effectiveLargeIcons;
    final actions = <(IconData, String, Color, VoidCallback)>[
      if (moduleOn(enabled, 'finance')) (Icons.remove, context.tr('Expense'), Brand.rose, () => showTransactionSheet(context, ref)),
      if (moduleOn(enabled, 'finance')) (Icons.add, context.tr('Income'), Brand.emerald, () => showTransactionSheet(context, ref, kind: 'income')),
      if (moduleOn(enabled, 'tasks')) (Icons.add_task, context.tr('Task'), Brand.royalBlue, () => showTaskSheet(context, ref, due: Dates.startOfDay(DateTime.now()))),
      if (moduleOn(enabled, 'reminders')) (Icons.alarm_add, context.tr('Reminder'), Brand.orange, () => showReminderSheet(context, ref)),
      if (moduleOn(enabled, 'daily')) (Icons.local_drink_outlined, context.tr('Daily household'), Brand.sky, () => context.push('/more/daily')),
      if (moduleOn(enabled, 'shopping')) (Icons.add_shopping_cart, context.tr('Shopping'), Brand.pink, () => context.push('/more/shopping')),
      if (moduleOn(enabled, 'notes')) (Icons.note_add_outlined, context.tr('Note'), Brand.amber, () => openNoteEditor(context)),
    ];
    if (actions.isEmpty) return const SizedBox.shrink();
    final size = large ? 60.0 : 50.0;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 2),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (icon, label, color, onTap) in actions)
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: SizedBox(
              width: size + 26,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(children: [
                  Bubble3D(icon: icon, color: color, size: size),
                  const SizedBox(height: 6),
                  Text(label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Colourful top panel: greeting, date and a big 3D mic to speak a command.
class _HeroHeader extends ConsumerWidget {
  const _HeroHeader();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final fmt = ref.watch(fmtProvider);
    final now = ref.watch(clockProvider);
    final name = s.displayName?.trim();
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Raised3D(
        colors: Brand.heroGradient,
        padding: const EdgeInsets.fromLTRB(18, 18, 14, 18),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                name == null || name.isEmpty ? context.tr(greetingFor(now)) : '${context.tr(greetingFor(now))}${s.language == 'ur' ? '،' : ','} $name',
                style: t.titleLarge?.copyWith(color: const Color(0xFFFFFFFF), fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(fmt.weekdayDate(now), style: t.bodyMedium?.copyWith(color: const Color(0xE6FFFFFF))),
              const SizedBox(height: 10),
              Text(context.tr('Tap the mic and say what you spent or need to do.'),
                  style: t.bodySmall?.copyWith(color: const Color(0xD9FFFFFF))),
            ]),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: context.tr('Speak a command'),
            child: GestureDetector(
              onTap: () => openMic(context, ref),
              child: Container(
                width: 74,
                height: 74,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const RadialGradient(
                    center: Alignment(-0.35, -0.45),
                    colors: [Color(0xFFFFFFFF), Color(0xFFE0E7FF)],
                  ),
                  boxShadow: [BoxShadow(color: const Color(0xFF000000).withValues(alpha: 0.25), blurRadius: 16, offset: const Offset(0, 8))],
                ),
                child: const Icon(Icons.mic, size: 38, color: Brand.indigo),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}


/// Messages the admin sends from the admin panel. The user can close each one.
class _Announcements extends ConsumerWidget {
  const _Announcements();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(announcementsProvider).value ?? const <Announcement>[];
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      for (final a in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SectionCard(
            title: a.title,
            icon: Icons.campaign_outlined,
            accent: Colors.deepOrange,
            action: IconButton(
              tooltip: context.tr('Close'),
              icon: const Icon(Icons.close),
              onPressed: () => dismissAnnouncement(ref, a.id),
            ),
            child: Text(a.body),
          ),
        ),
    ]);
  }
}
