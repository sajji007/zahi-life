import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../app/providers.dart';
import '../features/islam/islam_settings.dart';
import '../features/islam/prayer_times.dart';
import '../localization/l10n.dart';
import '../shared/format.dart';

/// Where a tap on the home screen widget should take the user.
String? routeForWidgetUri(Uri? uri) {
  if (uri == null || uri.scheme != 'zahilife') return null;
  return switch (uri.host) {
    'assistant' => uri.queryParameters['listen'] == '1' ? '/assistant?listen=1' : '/assistant',
    'expense' => '/more/finance?add=expense',
    'islam' => '/more/islam',
    _ => '/home',
  };
}

/// Lines the widget shows, worked out from the app's own data.
class WidgetLines {
  const WidgetLines(this.title, this.spent, this.tasks, this.prayer, this.add);
  final String title, spent, tasks, prayer, add;
}

WidgetLines buildWidgetLines({
  required L10n l10n,
  required Fmt fmt,
  required int spentTodayMinor,
  required int openTasks,
  (Prayer, DateTime)? nextPrayer,
}) {
  String tr(String t, [Map<String, Object?> a = const {}]) => l10n.tr(t, a);
  return WidgetLines(
    'Zahi Life',
    tr('Spent today: {amount}', {'amount': fmt.money(spentTodayMinor)}),
    openTasks == 0 ? tr('No open tasks') : tr('{n} open tasks', {'n': openTasks}),
    nextPrayer == null ? '' : tr('Next: {prayer} {time}', {'prayer': prayerName(tr, nextPrayer.$1), 'time': fmt.time(nextPrayer.$2)}),
    tr('+ Expense'),
  );
}

/// Sends fresh numbers to the widget. Safe to call often; does nothing on
/// platforms without widgets or in tests.
Future<void> refreshHomeWidget(Ref ref) async {
  try {
    final now = DateTime.now();
    final l10n = await ref.read(l10nProvider.future);
    final fmt = ref.read(fmtProvider);
    final today = await ref.read(financeRepoProvider).todaySummary(now);
    final tasks = await ref.read(taskRepoProvider).countOpen(now: now);
    (Prayer, DateTime)? next;
    final flags = await ref.read(flagsProvider.future);
    final s = await ref.read(islamSettingsProvider.future);
    final calc = flags.islam ? s.calculator : null;
    if (calc != null) {
      next = calc.forDate(now).nextAfter(now) ?? (Prayer.fajr, calc.forDate(now.add(const Duration(days: 1)))[Prayer.fajr]);
    }
    if (!flags.homeWidget) {
      // Switched off by the admin: leave only the app name on the widget.
      for (final k in ['w_spent', 'w_tasks', 'w_prayer', 'w_add']) {
        await HomeWidget.saveWidgetData<String>(k, '');
      }
      await HomeWidget.saveWidgetData<String>('w_title', 'Zahi Life');
      await HomeWidget.updateWidget(qualifiedAndroidName: 'pk.zahi.zahi_life.ZahiWidgetProvider');
      return;
    }
    final lines = buildWidgetLines(l10n: l10n, fmt: fmt, spentTodayMinor: today.expenseMinor, openTasks: tasks, nextPrayer: next);
    await HomeWidget.saveWidgetData<String>('w_title', lines.title);
    await HomeWidget.saveWidgetData<String>('w_spent', lines.spent);
    await HomeWidget.saveWidgetData<String>('w_tasks', lines.tasks);
    await HomeWidget.saveWidgetData<String>('w_prayer', lines.prayer);
    await HomeWidget.saveWidgetData<String>('w_add', lines.add);
    await HomeWidget.updateWidget(qualifiedAndroidName: 'pk.zahi.zahi_life.ZahiWidgetProvider');
  } catch (_) {
    // No widget support here (tests, desktop) or no widget placed: ignore.
  }
}

final homeWidgetRefreshProvider = Provider<Future<void> Function()>((ref) => () => refreshHomeWidget(ref));
