import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/bootstrap.dart' show reminderActionHandlerProvider;
import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../core/dates.dart';
import '../../core/runtime_text.dart';
import '../../localization/l10n.dart';
import '../../shared/clock.dart';
import '../../shared/depth.dart';
import '../../shared/format.dart';
import '../../shared/live.dart';
import '../../shared/widgets.dart';
import '../finance/finance_screens.dart' show syncRemindersFromWidget;
import '../habits/habits_screen.dart' show habitsRepoProvider;
import '../tasks/planner_screen.dart' show showTaskSheet;
import 'daily_book.dart';
import 'daily_screen.dart' show amountText;
import 'day_agenda.dart';
import 'day_messages.dart';

IconData _icon(AgendaKind k) => switch (k) {
      AgendaKind.medicine => Icons.medication_outlined,
      AgendaKind.reminder => Icons.alarm,
      AgendaKind.task => Icons.check_circle_outline,
      AgendaKind.bill => Icons.receipt_long_outlined,
      AgendaKind.supply => Icons.local_drink_outlined,
      AgendaKind.habit => Icons.repeat,
    };

Color _color(AgendaKind k) => switch (k) {
      AgendaKind.medicine => Brand.rose,
      AgendaKind.reminder => Brand.orange,
      AgendaKind.task => Brand.royalBlue,
      AgendaKind.bill => Brand.emerald,
      AgendaKind.supply => Brand.sky,
      AgendaKind.habit => Brand.purple,
    };

/// "My day": medicines, reminders, tasks, bills, daily deliveries and habits
/// of today in one list, each finished with one tap.
class MyDayCard extends ConsumerStatefulWidget {
  const MyDayCard({super.key});
  @override
  ConsumerState<MyDayCard> createState() => _MyDayCardState();
}

class _MyDayCardState extends ConsumerState<MyDayCard> {
  static const _short = 6;
  bool _all = false;

  Future<void> _tap(AgendaItem i) async {
    try {
      switch (i.kind) {
        case AgendaKind.medicine || AgendaKind.reminder:
          if (i.done) return;
          await ref.read(reminderActionHandlerProvider).apply(i.kind == AgendaKind.medicine ? 'taken' : 'done', i.payload);
          await syncRemindersFromWidget(ref);
        case AgendaKind.task:
          final tasks = ref.read(taskRepoProvider);
          if (i.done) {
            await tasks.reopen(i.id);
            return;
          }
          await tasks.complete(i.id);
          if (mounted) showSnack(context, context.tr('Task done'), actionLabel: context.tr('Undo'), onAction: () => tasks.reopen(i.id));
        case AgendaKind.bill:
          final fmt = ref.read(fmtProvider);
          final ok = await confirmDialog(context,
              title: context.tr('Mark as paid?'),
              body: context.tr('This adds an expense of {amount} to your records.', {'amount': fmt.money(i.amount!.$1.toInt(), i.amount!.$2)}));
          if (!ok) return;
          await ref.read(financeRepoProvider).payBill(i.id);
          await syncRemindersFromWidget(ref);
        case AgendaKind.supply:
          await ref.read(dailyBookProvider.notifier).markSupply(i.id, DateTime.now(), i.done ? null : i.amount!.$1.toDouble());
        case AgendaKind.habit:
          if (i.done) {
            if (mounted) await context.push('/more/habits');
            return;
          }
          await ref.read(habitsRepoProvider).increment(i.id);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);
    final fmt = ref.watch(fmtProvider);
    final today = ref.watch(todayProvider);
    final hour = ref.watch(clockProvider.select((n) => n.hour * 6 + n.minute ~/ 10)); // "late" marks refresh every 10 minutes
    final enabled = ref.watch(enabledModulesProvider);
    final book = ref.watch(dailyBookProvider).value ?? const DailyBook();
    final repo = AgendaRepository(db);
    final t = Theme.of(context);
    return SectionCard(
      title: context.tr('My day'),
      icon: Icons.today,
      accent: Brand.royalBlue,
      action: IconButton(
        tooltip: context.tr('Add task'),
        icon: const Icon(Icons.add_circle, color: Brand.royalBlue),
        onPressed: () => showTaskSheet(context, ref, due: DateTime(today.year, today.month, today.day, (DateTime.now().hour + 1).clamp(0, 23))),
      ),
      child: StreamWidget<DayAgenda>(
        keys: [Dates.ymd(today), hour, book, enabled.map((m) => m.key).join(',')],
        create: () => liveQuery(db, repo.tables, () => repo.load(book, on: (k) => moduleOn(enabled, k))),
        builder: (c, day) {
          if (day.items.isEmpty) {
            return Text(c.tr('Your day is free. Add a task, a medicine time or your daily milk and it shows here.'));
          }
          final list = _all ? day.items : day.items.take(_short).toList();
          final all = day.done == day.total;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(value: day.done / day.total, minHeight: 10, color: Brand.green),
                ),
              ),
              const SizedBox(width: 10),
              Text(all ? c.tr('All done!') : c.tr('{done} of {total} done', {'done': day.done, 'total': day.total}),
                  style: t.textTheme.labelLarge?.copyWith(color: all ? Brand.green : null)),
            ]),
            const SizedBox(height: 6),
            for (final i in list)
              InkWell(
                key: ValueKey(i.key),
                borderRadius: BorderRadius.circular(12),
                onTap: () => _tap(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(children: [
                    Bubble3D(icon: _icon(i.kind), color: i.done ? Colors.grey : _color(i.kind), size: 34),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(localizeTitle(i.title, c.tr),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: t.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w600, color: i.done ? t.disabledColor : null, decoration: i.done ? TextDecoration.lineThrough : null)),
                        if (_sub(c, fmt, i, today) case final s?)
                          Text(s, style: t.textTheme.bodySmall?.copyWith(color: i.late ? Brand.danger : null)),
                      ]),
                    ),
                    const SizedBox(width: 6),
                    Icon(i.done ? Icons.check_circle : Icons.radio_button_unchecked,
                        size: 30, color: i.done ? Brand.green : t.colorScheme.outline, semanticLabel: i.done ? c.tr('Done') : c.tr('Mark done')),
                  ]),
                ),
              ),
            if (day.total > _short)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => setState(() => _all = !_all),
                  child: Text(_all ? c.tr('Show less') : c.tr('Show all {n}', {'n': day.total})),
                ),
              ),
          ]);
        },
      ),
    );
  }

  String? _sub(BuildContext c, Fmt fmt, AgendaItem i, DateTime today) {
    final at = i.at;
    final when = at == null || i.kind == AgendaKind.supply || i.kind == AgendaKind.habit
        ? null
        : fmt.relative(at, today: c.tr('Today'), tomorrow: c.tr('Tomorrow'), yesterday: c.tr('Yesterday'));
    final parts = [
      if (i.kind == AgendaKind.bill) c.tr('Due {date}', {'date': fmt.date(at!)}) else ?when,
      if (i.kind == AgendaKind.bill) fmt.money(i.amount!.$1.toInt(), i.amount!.$2),
      if (i.kind == AgendaKind.supply)
        i.done && i.amount!.$1 == 0 ? c.tr('Did not come') : amountText(c, i.amount!.$1.toDouble(), i.amount!.$2),
      ?i.note,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}

/// Asked once on the home screen: allow notifications and choose the two daily
/// messages. Later it shows only if Android is holding reminders back.
class DaySetupCard extends ConsumerStatefulWidget {
  const DaySetupCard({super.key});
  @override
  ConsumerState<DaySetupCard> createState() => _DaySetupCardState();
}

class _DaySetupCardState extends ConsumerState<DaySetupCard> with WidgetsBindingObserver {
  bool _busy = false;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) ref.invalidate(exactAlarmsProvider);
  }

  Future<void> _on() async {
    setState(() => _busy = true);
    final ok = await ref.read(notificationServiceProvider).requestPermission();
    await ref.read(dayMessagesProvider.notifier).change((s) => s.copy(asked: true, morning: ok, evening: ok));
    if (!mounted) return;
    setState(() => _busy = false);
    showSnack(context, ok ? context.tr('Done. You get a message every morning and evening.') : context.tr('Notifications are off for Zahi Life. Turn them on in the phone settings.'),
        actionLabel: ok ? null : context.tr('Open'), onAction: () => ref.read(systemServiceProvider).openAppSettings());
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(dayMessagesProvider).value;
    if (_hidden || s == null || !(ref.watch(flagsProvider).value?.daily ?? true)) return const SizedBox.shrink();
    if (!s.asked) {
      return SectionCard(
        title: context.tr('Let Zahi Life remind you'),
        icon: Icons.notifications_active_outlined,
        accent: Brand.orange,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(context.tr('Your plan every morning, and a one-minute check at night. Medicine and bill reminders need this permission too.')),
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
            TextButton(
                onPressed: _busy ? null : () => ref.read(dayMessagesProvider.notifier).change((s) => s.copy(asked: true)), child: Text(context.tr('Not now'))),
            FilledButton(onPressed: _busy ? null : _on, child: Text(context.tr('Turn on'))),
          ]),
        ]),
      );
    }
    if (ref.watch(exactAlarmsProvider).value == false && (s.morning || s.evening)) {
      return SectionCard(
        title: context.tr('Reminders may arrive late'),
        icon: Icons.schedule,
        accent: Brand.orange,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(context.tr('Your phone is holding reminders back. Allow exact timing so they come on the minute.')),
          Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
            TextButton(onPressed: () => setState(() => _hidden = true), child: Text(context.tr('Not now'))),
            FilledButton(onPressed: () => ref.read(systemServiceProvider).openExactAlarmSettings(), child: Text(context.tr('Allow exact timing'))),
          ]),
        ]),
      );
    }
    return const SizedBox.shrink();
  }
}
