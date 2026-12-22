import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../localization/l10n.dart';
import '../../shared/depth.dart';
import '../../shared/format.dart';
import '../../shared/live.dart';
import '../../shared/widgets.dart';
import '../finance/finance_screens.dart';
import 'report_export.dart';
import 'reports_repository.dart';

final reportsRepoProvider = Provider((ref) => ReportsRepository(ref.watch(databaseProvider), ref.watch(financeRepoProvider)));

const _periodLabels = {
  ReportPeriod.week: 'Last 7 days',
  ReportPeriod.month: 'This month',
  ReportPeriod.lastMonth: 'Last month',
  ReportPeriod.year: 'This year',
};

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

String _fill(String s, Map<String, Object?> a) {
  var out = s;
  a.forEach((k, v) => out = out.replaceAll('{$k}', '$v'));
  return out;
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.month;
  bool _busy = false;

  String _stamp(ReportRange r) =>
      '${r.from.year}${r.from.month.toString().padLeft(2, '0')}${r.from.day.toString().padLeft(2, '0')}';

  Future<File> _write(String name, List<int> bytes) async {
    final dir = await getTemporaryDirectory();
    final f = File(p.join(dir.path, name));
    await f.writeAsBytes(bytes, flush: true);
    return f;
  }

  Future<void> _exportCsv() async {
    setState(() => _busy = true);
    try {
      final repo = ref.read(reportsRepoProvider);
      final r = ReportRange.of(_period);
      final text = transactionsCsv(await repo.transactions(r), await repo.categoryNames(), await repo.accountNames());
      // UTF-8 with BOM so Excel shows Urdu text correctly.
      final f = await _write('zahi-life-transactions-${_stamp(r)}.csv', [0xEF, 0xBB, 0xBF, ...utf8.encode(text)]);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'text/csv')]));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdf(ReportData d) async {
    setState(() => _busy = true);
    try {
      // Urdu reports use the bundled Naskh font; other languages stay in English.
      final cur = ref.read(settingsProvider).currency;
      final urdu = ref.read(settingsProvider).language == 'ur';
      final l10n = await ref.read(l10nProvider.future);
      String tr(String s, [Map<String, Object?> a = const {}]) => urdu ? l10n.tr(s, a) : _fill(s, a);
      final fmt = Fmt('en', cur); // Latin digits read well in both
      pw.Font? font;
      if (urdu) font = pw.Font.ttf(await rootBundle.load(urduPdfFontAsset));
      final bytes = await summaryPdf(
        title: tr('Zahi Life report'),
        period: '${fmt.date(d.range.from)} - ${fmt.date(d.range.to.subtract(const Duration(days: 1)))}',
        urduFont: font,
        footer: tr('Generated on this device by Zahi Life. Records are for personal tracking only.'),
        sections: [
          PdfSection(tr('Money'), [
            PdfLine(tr('Income'), fmt.money(d.summary.incomeMinor)),
            PdfLine(tr('Expenses'), fmt.money(d.summary.expenseMinor)),
            PdfLine(tr('Net'), fmt.money(d.summary.netMinor)),
          ]),
          if (d.categories.isNotEmpty)
            PdfSection(tr('Spending by category'), [
              for (final c in d.categories) PdfLine(urdu && mounted ? categoryLabel(context, c.name) : c.name.replaceAll('_', ' '), fmt.money(c.totalMinor)),
            ]),
          PdfSection(tr('Tasks and reminders'), [
            PdfLine(tr('Tasks completed'), '${d.tasksDone}'),
            PdfLine(tr('Tasks still open'), '${d.tasksOpen}'),
            PdfLine(tr('Reminders done'), '${d.remindersDone}'),
            PdfLine(tr('Reminders missed'), '${d.remindersMissed}'),
          ]),
          PdfSection(tr('Wellness'), [PdfLine(tr('Average water per day'), '${d.waterAvgMl} ml')]),
        ],
      );
      final f = await _write('zahi-life-report-${_stamp(d.range)}.pdf', bytes);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'application/pdf')]));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);
    final repo = ref.watch(reportsRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Reports'))),
      body: StreamWidget<ReportData>(
        keys: [_period],
        create: () => liveQuery(db, {db.transactions, db.tasks, db.reminderOccurrences, db.waterLogs}, () => repo.load(_period)),
        builder: (c, d) {
          final labels = d.range.byMonth
              ? const ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D']
              : <String>[for (var i = 0; i < d.range.buckets; i++) (i % (d.range.buckets > 10 ? 5 : 1) == 0) ? '${d.range.from.add(Duration(days: i)).day}' : ''];
          final total = d.categories.fold<int>(0, (a, b) => a + b.totalMinor);
          return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
            if (ref.watch(flagsProvider).value?.weekReview ?? true) ...[
              Raised3D(
                colors: Brand.heroGradient,
                onTap: () => c.push('/reports/week'),
                child: Row(children: [
                  const Icon(Icons.auto_graph, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.tr('Week in review'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      Text(c.tr('Money, tasks, habits, prayers and health of your week on one page.'), style: const TextStyle(fontSize: 13)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right),
                ]),
              ),
              const SizedBox(height: 10),
            ],
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final p in ReportPeriod.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(label: Text(c.tr(_periodLabels[p]!)), selected: _period == p, onSelected: (_) => setState(() => _period = p)),
                  ),
              ]),
            ),
            const SizedBox(height: 8),
            SectionCard(
              title: c.tr('Money'),
              icon: Icons.account_balance_wallet_outlined,
              child: Column(children: [
                Row(children: [
                  _Stat(c.tr('Income'), fmt.money(d.summary.incomeMinor)),
                  _Stat(c.tr('Expenses'), fmt.money(d.summary.expenseMinor)),
                  _Stat(c.tr('Net'), fmt.money(d.summary.netMinor), d.summary.netMinor < 0 ? Theme.of(c).colorScheme.error : null),
                ]),
                const SizedBox(height: 12),
                BarChart(values: d.expenseSeries, labels: labels, semanticsLabel: c.tr('Daily spending chart')),
              ]),
            ),
            const SizedBox(height: 12),
            if (d.categories.isNotEmpty)
              SectionCard(
                title: c.tr('Spending by category'),
                icon: Icons.pie_chart_outline,
                child: ShareBars(items: [
                  for (final cat in d.categories.take(8))
                    (categoryLabel(c, cat.name), cat.totalMinor, '${fmt.money(cat.totalMinor)} · ${total == 0 ? 0 : (cat.totalMinor * 100 / total).round()}%'),
                ]),
              ),
            const SizedBox(height: 12),
            SectionCard(
              title: c.tr('Tasks and reminders'),
              icon: Icons.check_circle_outline,
              child: Row(children: [
                _Stat(c.tr('Tasks done'), '${d.tasksDone}'),
                _Stat(c.tr('Still open'), '${d.tasksOpen}'),
                _Stat(c.tr('Reminders done'), '${d.remindersDone}'),
                _Stat(c.tr('Missed'), '${d.remindersMissed}'),
              ]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: c.tr('Wellness'),
              icon: Icons.water_drop_outlined,
              child: Text(c.tr('Average water: {ml} ml a day', {'ml': d.waterAvgMl})),
            ),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(onPressed: _busy ? null : _exportCsv, icon: const Icon(Icons.table_chart_outlined), label: Text(c.tr('Export transactions (CSV)'))),
              OutlinedButton.icon(onPressed: _busy ? null : () => _exportPdf(d), icon: const Icon(Icons.picture_as_pdf_outlined), label: Text(c.tr('Share summary (PDF)'))),
            ]),
            const SizedBox(height: 8),
            Text(c.tr('Exports are made on this phone. They leave the app only when you choose where to share them.'), style: Theme.of(c).textTheme.bodySmall),
          ]);
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, [this.color]);
  final String label;
  final String value;
  final Color? color;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(value, maxLines: 1, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: color))),
        ]),
      );
}
