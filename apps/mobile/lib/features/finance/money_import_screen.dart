import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import 'finance_repository.dart';
import 'finance_screens.dart' show categoryLabel;
import 'money_import.dart';

/// Brings money records from another app (Hysab Kytab export, bank statement,
/// any spreadsheet) into Zahi Life, after a preview.
class MoneyImportScreen extends ConsumerStatefulWidget {
  const MoneyImportScreen({super.key});
  @override
  ConsumerState<MoneyImportScreen> createState() => _MoneyImportScreenState();
}

class _MoneyImportScreenState extends ConsumerState<MoneyImportScreen> {
  ImportResult? _result;
  String? _file;
  bool _busy = false;
  (int added, int already)? _done;

  String _errorText(Object e) => switch (e) {
        ImportException(code: 'old_excel') => context.tr('Old .xls files can not be read. In Excel, save it as .xlsx or CSV and try again.'),
        ImportException(code: 'no_columns') =>
          context.tr('No date and amount columns found. The first row should have headings like Date, Amount, Category, Note.'),
        ImportException(code: 'empty') => context.tr('This file is empty.'),
        _ => context.tr('This file could not be read.'),
      };

  Future<void> _pick() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['csv', 'xlsx', 'txt']);
    if (f == null || !mounted) return;
    setState(() {
      _busy = true;
      _done = null;
    });
    try {
      final bytes = await f.xFile.readAsBytes();
      if (bytes.length > 15 * 1024 * 1024) throw const ImportException('too_big');
      final currency = ref.read(fmtProvider).currency;
      final r = parseImport(readImportFile(bytes, f.xFile.name), currency: currency);
      setState(() {
        _result = r;
        _file = f.xFile.name;
      });
    } catch (e) {
      if (mounted) showSnack(context, _errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final r = _result;
    if (r == null) return;
    setState(() => _busy = true);
    final repo = ref.read(financeRepoProvider);
    final currency = ref.read(fmtProvider).currency;
    var added = 0, already = 0;
    try {
      for (final e in r.entries) {
        final catName = matchCategory(e.category, e.kind);
        final cat = await repo.categoryIdByName(catName, e.kind) ?? (e.kind == 'expense' ? 'cat_other_expense' : 'cat_other_income');
        final note = [if (e.note != null) e.note!, if (e.category != null && catName?.startsWith('other') == true) e.category!].join(' · ');
        try {
          await repo.addTransaction(
            kind: e.kind,
            amountMinor: e.amountMinor,
            currency: currency,
            categoryId: cat,
            occurredAt: e.date,
            note: note.isEmpty ? null : note,
            source: 'import',
            sourceRef: e.ref,
          );
          added++;
        } on DuplicateEntryException {
          already++;
        }
      }
      setState(() => _done = (added, already));
    } catch (e) {
      if (mounted) showSnack(context, context.tr('Import stopped. {n} entries were added.', {'n': added}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final r = _result;
    final t = Theme.of(context);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Import money data'))),
      body: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
        SectionCard(
          title: context.tr('From another app'),
          icon: Icons.upload_file_outlined,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(context.tr(
                'Export your records from Hysab Kytab or your bank as Excel (.xlsx) or CSV, then choose the file here. You will see everything before it is added.')),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _pick,
              icon: const Icon(Icons.file_open_outlined),
              label: Text(context.tr('Choose file')),
            ),
          ]),
        ),
        if (_busy) const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
        if (_done != null)
          SectionCard(
            title: context.tr('Import finished'),
            icon: Icons.check_circle_outline,
            child: Text(context.tr('{added} entries added. {already} were already in Zahi Life.', {'added': _done!.$1, 'already': _done!.$2})),
          ),
        if (r != null && _done == null) ...[
          SectionCard(
            title: _file ?? '',
            icon: Icons.table_view_outlined,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(context.tr('{n} entries found', {'n': r.entries.length}), style: t.textTheme.titleMedium),
              Text(context.tr('Spending: {amount}', {
                'amount': fmt.money(r.entries.where((e) => e.kind == 'expense').fold(0, (a, e) => a + e.amountMinor)),
              })),
              Text(context.tr('Income: {amount}', {
                'amount': fmt.money(r.entries.where((e) => e.kind == 'income').fold(0, (a, e) => a + e.amountMinor)),
              })),
              if (r.skipped > 0) Text(context.tr('{n} rows skipped (transfers, blank or unreadable).', {'n': r.skipped})),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy || r.entries.isEmpty ? null : _import,
                child: Text(context.tr('Add {n} entries', {'n': r.entries.length})),
              ),
            ]),
          ),
          for (final e in r.entries.take(30))
            ListTile(
              dense: true,
              leading: Icon(e.kind == 'income' ? Icons.south_west : Icons.north_east,
                  color: e.kind == 'income' ? Colors.green : t.colorScheme.error),
              title: Text('${fmt.money(e.amountMinor)} · ${categoryLabel(context, matchCategory(e.category, e.kind) ?? '')}'),
              subtitle: Text([fmt.date(e.date), if (e.note != null) e.note!].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          if (r.entries.length > 30)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(context.tr('and {n} more', {'n': r.entries.length - 30}), style: t.textTheme.bodySmall),
            ),
        ],
      ]),
    );
  }
}
