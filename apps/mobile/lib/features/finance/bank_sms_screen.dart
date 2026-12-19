import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import 'bank_sms.dart';
import 'finance_repository.dart';
import 'finance_screens.dart' show categoryLabel;

/// Paste one or more bank or wallet SMS messages and save them as entries.
/// The app does not read the SMS inbox; the user copies the text.
class BankSmsScreen extends ConsumerStatefulWidget {
  const BankSmsScreen({super.key});
  @override
  ConsumerState<BankSmsScreen> createState() => _BankSmsScreenState();
}

class _BankSmsScreenState extends ConsumerState<BankSmsScreen> {
  final _text = TextEditingController();
  List<BankSms?> _parsed = const [];
  final Set<int> _skip = {};
  bool _saving = false;

  void _parse() => setState(() {
        _parsed = [for (final m in splitMessages(_text.text)) parseBankSms(m)];
        _skip.clear();
      });

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    if (d?.text == null || d!.text!.trim().isEmpty) {
      if (mounted) showSnack(context, context.tr('Nothing copied yet. Copy the SMS first, then press Paste.'));
      return;
    }
    _text.text = _text.text.trim().isEmpty ? d.text! : '${_text.text.trim()}\n\n${d.text!}';
    _parse();
  }

  Future<void> _save() async {
    final repo = ref.read(financeRepoProvider);
    final cur = ref.read(settingsProvider).currency;
    var saved = 0, dup = 0;
    setState(() => _saving = true);
    try {
      for (var i = 0; i < _parsed.length; i++) {
        final s = _parsed[i];
        if (s == null || _skip.contains(i)) continue;
        final cat = await repo.categoryIdByName(s.category, s.kind) ?? (s.kind == 'expense' ? 'cat_other_expense' : 'cat_other_income');
        try {
          await repo.addTransaction(
            kind: s.kind,
            amountMinor: s.amountMinor,
            currency: cur,
            categoryId: cat,
            occurredAt: s.date == null ? DateTime.now() : DateTime(s.date!.year, s.date!.month, s.date!.day, 12),
            payee: s.merchant,
            note: s.merchant,
            source: 'bank_sms',
            sourceRef: s.ref,
          );
          saved++;
        } on DuplicateEntryException {
          dup++;
        }
      }
      if (!mounted) return;
      showSnack(
          context,
          dup == 0
              ? context.tr('{n} entries saved.', {'n': saved})
              : context.tr('{n} entries saved, {d} were already saved before.', {'n': saved, 'd': dup}));
      if (saved > 0) {
        _text.clear();
        _parse();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final usable = [for (var i = 0; i < _parsed.length; i++) if (_parsed[i] != null && !_skip.contains(i)) i];
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Add from bank SMS'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        Text(context.tr('Copy a bank, JazzCash or Easypaisa SMS, then press Paste. You can paste several, with an empty line between them. Zahi Life never reads your SMS inbox.'),
            style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 12),
        TextField(
          controller: _text,
          minLines: 4,
          maxLines: 10,
          onChanged: (_) => _parse(),
          decoration: InputDecoration(
            hintText: context.tr('Paste the SMS here'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          FilledButton.tonalIcon(onPressed: _paste, icon: const Icon(Icons.content_paste), label: Text(context.tr('Paste'))),
          const SizedBox(width: 8),
          if (_text.text.isNotEmpty)
            TextButton(
                onPressed: () {
                  _text.clear();
                  _parse();
                },
                child: Text(context.tr('Clear'))),
        ]),
        for (var i = 0; i < _parsed.length; i++)
          if (_parsed[i] case final s?)
            SectionCard(
              accent: s.kind == 'expense' ? Brand.rose : Brand.emerald,
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: !_skip.contains(i),
                onChanged: (v) => setState(() => v == true ? _skip.remove(i) : _skip.add(i)),
                title: Text(
                  '${s.kind == 'expense' ? context.tr('Spent') : context.tr('Received')} ${fmt.money(s.amountMinor)}',
                  style: TextStyle(fontWeight: FontWeight.w800, color: s.kind == 'expense' ? Brand.rose : Brand.emerald),
                ),
                subtitle: Text([
                  ?s.merchant,
                  if (s.date != null) fmt.date(s.date!),
                  if (s.category != null) context.tr('Category: {c}', {'c': categoryLabel(context, s.category!)}),
                ].join(' · ')),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(context.tr('Message {n}: no amount found, or it does not say money went out or came in.', {'n': i + 1}),
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: usable.isEmpty || _saving ? null : _save,
          icon: const Icon(Icons.save_alt),
          label: Text(context.tr('Save {n} entries', {'n': usable.length})),
        ),
        const SizedBox(height: 8),
        Text(context.tr('Card and account numbers in the SMS are not saved.'), style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}
