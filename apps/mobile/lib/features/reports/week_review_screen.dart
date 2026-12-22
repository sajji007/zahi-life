import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../localization/l10n.dart';
import '../../shared/clock.dart';
import '../../shared/depth.dart';
import '../../shared/format.dart';
import '../../shared/live.dart';
import '../../shared/widgets.dart';
import '../finance/finance_screens.dart' show categoryLabel;
import '../islam/prayer_log.dart';
import '../islam/prayer_log_screen.dart' show fastsThisWeek, prayerLogUsed, prayersThisWeek;
import 'week_review.dart';

class WeekReviewScreen extends ConsumerStatefulWidget {
  const WeekReviewScreen({super.key});
  @override
  ConsumerState<WeekReviewScreen> createState() => _WeekReviewScreenState();
}

class _WeekReviewScreenState extends ConsumerState<WeekReviewScreen> {
  int _back = 0;

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(flagsProvider).value?.weekReview ?? true;
    if (!on) {
      return Scaffold(
        appBar: ZAppBar(title: Text(context.tr('Week in review'))),
        body: EmptyState(icon: Icons.lock_outline, text: context.tr('This section is switched off for now.')),
      );
    }
    final db = ref.watch(databaseProvider);
    final repo = WeekReviewRepository(db, ref.watch(financeRepoProvider));
    final fmt = ref.watch(fmtProvider);
    final today = ref.watch(todayProvider);
    final start = WeekReviewRepository.weekStart(today, weeksBack: _back);
    final prev = WeekReviewRepository.weekStart(today, weeksBack: _back + 1);
    final log = ref.watch(prayerLogProvider).value ?? const PrayerLog();
    final showPrayer = moduleOn(ref.watch(enabledModulesProvider), 'islam') && prayerLogUsed(log);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Week in review'))),
      body: StreamWidget<(WeekFigures, WeekFigures)>(
        keys: [start],
        create: () => liveQuery(
            db,
            {db.transactions, db.tasks, db.reminderOccurrences, db.habits, db.habitLogs, db.waterLogs, db.sleepLogs, db.stepLogs},
            () async => (await repo.load(start), await repo.load(prev))),
        builder: (c, data) {
          final (w, last) = data;
          final range = '${fmt.shortDate(w.start)} – ${fmt.shortDate(DateTime(w.start.year, w.start.month, w.start.day + 6))}';
          final prayers = prayersThisWeek(log, w.start);
          final fasts = fastsThisWeek(log, w.start);
          final diff = w.expenseMinor - last.expenseMinor;
          final spendNote = last.expenseMinor == 0
              ? null
              : diff == 0
                  ? c.tr('Same as the week before')
                  : diff < 0
                      ? c.tr('{amount} less than the week before', {'amount': fmt.money(-diff)})
                      : c.tr('{amount} more than the week before', {'amount': fmt.money(diff)});
          final sleep = c.tr('{h} h {m} min', {'h': w.sleepAvgMin ~/ 60, 'm': w.sleepAvgMin % 60});
          final lines = <(IconData, Color, String, String, String?)>[
            (Icons.account_balance_wallet_outlined, Brand.emerald, c.tr('Money spent'), fmt.money(w.expenseMinor), spendNote),
            if (w.incomeMinor > 0) (Icons.south_west, Brand.teal, c.tr('Money received'), fmt.money(w.incomeMinor), null),
            (Icons.check_circle_outline, Brand.royalBlue, c.tr('Tasks done'), '${w.tasksDone}',
                last.isEmpty ? null : c.tr('{n} the week before', {'n': last.tasksDone})),
            if (w.remindersDone + w.remindersMissed > 0)
              (Icons.alarm, Brand.orange, c.tr('Reminders done'), '${w.remindersDone}',
                  w.remindersMissed == 0 ? null : c.tr('{n} missed', {'n': w.remindersMissed})),
            if (w.habitsPossible > 0)
              (Icons.repeat, Brand.purple, c.tr('Habits kept'), '${(w.habitsMet * 100 / w.habitsPossible).round()}%',
                  c.tr('{done} of {total}', {'done': w.habitsMet, 'total': w.habitsPossible})),
            if (showPrayer)
              (Icons.mosque_outlined, Brand.emerald, c.tr('Prayers recorded'), '$prayers/35',
                  fasts == 0 ? null : c.tr('{n} fasts', {'n': fasts})),
            if (w.waterDays > 0)
              (Icons.water_drop_outlined, Brand.sky, c.tr('Water a day'), '${fmt.number(w.waterAvgMl)} ml',
                  c.tr('Average of {n} days', {'n': w.waterDays})),
            if (w.sleepNights > 0)
              (Icons.bedtime_outlined, Brand.indigo, c.tr('Sleep a night'), sleep, c.tr('Average of {n} days', {'n': w.sleepNights})),
            if (w.stepDays > 0)
              (Icons.directions_walk, Brand.rose, c.tr('Steps a day'), fmt.number(w.stepsAvg),
                  c.tr('Average of {n} days', {'n': w.stepDays})),
          ];
          final empty = w.isEmpty && prayers == 0 && fasts == 0;
          return ListView(padding: const EdgeInsets.only(top: 6, bottom: 32), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Raised3D(
                colors: Brand.heroGradient,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
                child: Row(children: [
                  IconButton(
                      tooltip: c.tr('Previous week'),
                      color: Colors.white,
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => setState(() => _back++)),
                  Expanded(
                    child: Column(children: [
                      Text(_back == 0 ? c.tr('This week') : (_back == 1 ? c.tr('Last week') : range),
                          textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      if (_back < 2) Text(range, style: const TextStyle(fontSize: 13)),
                    ]),
                  ),
                  IconButton(
                      tooltip: c.tr('Next week'),
                      color: Colors.white,
                      disabledColor: const Color(0x55FFFFFF),
                      icon: const Icon(Icons.chevron_right),
                      onPressed: _back == 0 ? null : () => setState(() => _back--)),
                ]),
              ),
            ),
            if (empty)
              EmptyState(icon: Icons.insights_outlined, text: c.tr('Nothing was recorded in this week.'))
            else ...[
              SectionCard(
                accent: Brand.indigo,
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                child: Column(children: [
                  for (final (icon, color, label, value, note) in lines)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Bubble3D(icon: icon, color: color, size: 38),
                      title: Text(label),
                      subtitle: note == null ? null : Text(note),
                      trailing: Text(value, style: Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    ),
                ]),
              ),
              if (w.topCategories.isNotEmpty)
                SectionCard(
                  title: c.tr('Most money went to'),
                  icon: Icons.pie_chart_outline,
                  accent: Brand.emerald,
                  child: ShareBars(items: [
                    for (final t in w.topCategories) (categoryLabel(c, t.name), t.totalMinor, fmt.money(t.totalMinor)),
                  ]),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: OutlinedButton.icon(
                  onPressed: () => SharePlus.instance.share(ShareParams(
                      text: ['${c.tr('Week in review')} · $range', for (final l in lines) '${l.$3}: ${l.$4}'].join('\n'))),
                  icon: const Icon(Icons.share_outlined),
                  label: Text(c.tr('Share')),
                ),
              ),
            ],
          ]);
        },
      ),
    );
  }
}
