import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../core/dates.dart';
import '../../core/digits.dart';
import '../../core/ids.dart';
import '../../core/money.dart';
import '../../localization/l10n.dart';
import '../../shared/clock.dart';
import '../../shared/depth.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import 'daily_book.dart';
import 'day_messages.dart';
import 'dishes.dart';

const supplyUnits = ['L', 'kg', 'pcs', 'bottle', 'packet', 'dozen'];

String unitText(String Function(String) tr, String u) => switch (u) {
      'L' => tr('litre'),
      'kg' => tr('kg'),
      'bottle' => tr('bottle'),
      'packet' => tr('packet'),
      'dozen' => tr('dozen'),
      _ => tr('pieces'),
    };

String qtyText(double q) => q == q.roundToDouble() ? '${q.toInt()}' : '${double.parse(q.toStringAsFixed(2))}';
String amountText(BuildContext c, double q, String unit) => '${qtyText(q)} ${unitText(c.tr, unit)}';

String _plainMoney(int minor, String cur) => minor == 0 ? '' : qtyText(Money.toMajor(minor, cur));

class DailyScreen extends ConsumerWidget {
  const DailyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(flagsProvider).value?.daily ?? true;
    final async = ref.watch(dailyBookProvider);
    final book = async.value;
    if (!on || book == null) {
      return Scaffold(
        appBar: ZAppBar(title: Text(context.tr('Daily household'))),
        body: on ? const Center(child: CircularProgressIndicator()) : EmptyState(icon: Icons.lock_outline, text: context.tr('This section is switched off for now.')),
      );
    }
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: ZAppBar(
          title: Text(context.tr('Daily household')),
          actions: [
            IconButton(
              tooltip: context.tr('Morning and evening messages'),
              icon: const Icon(Icons.notifications_outlined),
              onPressed: () => showFormSheet<void>(context, (_) => const _MessagesForm()),
            ),
          ],
          bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.center, tabs: [
            Tab(text: context.tr('Milk & deliveries')),
            Tab(text: context.tr('Food')),
            Tab(text: context.tr('House staff')),
            Tab(text: context.tr('Meters')),
          ]),
        ),
        body: TabBarView(children: [_SuppliesTab(book), _MealsTab(book), _WorkersTab(book), _MetersTab(book)]),
      ),
    );
  }
}

/// "‹ December 2026 ›" with no future months.
class _MonthBar extends StatelessWidget {
  const _MonthBar({required this.label, required this.onBack, this.onNext});
  final String label;
  final VoidCallback onBack;
  final VoidCallback? onNext;
  @override
  Widget build(BuildContext context) => Row(children: [
        IconButton(tooltip: context.tr('Previous month'), icon: const Icon(Icons.chevron_left), onPressed: onBack),
        Expanded(child: Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
        IconButton(tooltip: context.tr('Next month'), icon: const Icon(Icons.chevron_right), onPressed: onNext),
      ]);
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value, {this.color});
  final String label, value;
  final Color? color;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: color)),
          ),
        ]),
      );
}

/// A month of small day squares. [text] is null for a day with nothing written.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.month, required this.today, required this.text, required this.color, required this.onTap});
  final DateTime month, today;
  final String? Function(DateTime d) text;
  final Color? Function(DateTime d) color;
  final void Function(DateTime d) onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 4,
      crossAxisSpacing: 4,
      childAspectRatio: 0.9,
      children: [
        for (var i = 1; i <= daysInMonth(month); i++)
          Builder(builder: (context) {
            final d = DateTime(month.year, month.month, i);
            final future = d.isAfter(today);
            final c = color(d);
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: future ? null : () => onTap(d),
              child: Container(
                decoration: BoxDecoration(
                  color: c?.withValues(alpha: 0.18) ?? t.colorScheme.surfaceContainerHighest.withValues(alpha: future ? 0.3 : 0.7),
                  borderRadius: BorderRadius.circular(10),
                  border: Dates.sameDay(d, today) ? Border.all(color: Brand.royalBlue, width: 2) : null,
                ),
                child: ShrinkToFit(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('$i', style: t.textTheme.labelSmall?.copyWith(color: future ? t.disabledColor : null)),
                    Text(text(d) ?? ' ', maxLines: 1, style: t.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800, color: c)),
                  ]),
                ),
              ),
            );
          }),
      ],
    );
  }
}

/// Asks for an amount of money. Returns minor units.
Future<int?> _askMoney(BuildContext context, String currency, {required String title, int initial = 0, String? note}) => showFormSheet<int>(
      context,
      (_) => _MoneyForm(currency: currency, title: title, initial: initial, note: note),
    );

class _MoneyForm extends StatefulWidget {
  const _MoneyForm({required this.currency, required this.title, required this.initial, this.note});
  final String currency, title;
  final int initial;
  final String? note;
  @override
  State<_MoneyForm> createState() => _MoneyFormState();
}

class _MoneyFormState extends State<_MoneyForm> {
  late final _c = TextEditingController(text: _plainMoney(widget.initial, widget.currency));
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        TextField(
          controller: _c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: context.tr('Amount'), suffixText: widget.currency, helperText: widget.note, helperMaxLines: 3),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () {
            final v = Money.parse(_c.text, widget.currency);
            if (v == null) {
              showSnack(context, context.tr('Enter an amount greater than zero.'));
              return;
            }
            Navigator.pop(context, v);
          },
          child: Text(context.tr('Save')),
        ),
      ]);
}

List<Widget> _payments(BuildContext context, WidgetRef ref, List<DailyPayment> list, String month, String currency) {
  final fmt = ref.watch(fmtProvider);
  return [
    for (final p in list.where((p) => p.month == month))
      ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.check_circle, color: Brand.green),
        title: Text(context.tr('Paid {amount}', {'amount': fmt.money(p.amountMinor, currency)})),
        subtitle: Text(fmt.date(DateTime.parse(p.paidOn))),
        trailing: IconButton(
          tooltip: context.tr('Delete'),
          icon: const Icon(Icons.delete_outline),
          onPressed: () async {
            if (await confirmDialog(context,
                title: context.tr('Delete this payment?'), body: context.tr('Its expense in Money is deleted too.'), confirm: context.tr('Delete'), danger: true)) {
              await ref.read(dailyBookProvider.notifier).undoPayment(p.id);
            }
          },
        ),
      ),
  ];
}

// ---------------------------------------------------------------- deliveries

class _SuppliesTab extends ConsumerWidget {
  const _SuppliesTab(this.book);
  final DailyBook book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final fmt = ref.watch(fmtProvider);
    final month = Dates.ym(today);
    final quick = <(String, String, double)>[
      (context.tr('Milk'), 'L', 1),
      (context.tr('Yogurt'), 'kg', 0.5),
      (context.tr('Bread'), 'packet', 1),
      (context.tr('Water bottle'), 'bottle', 1),
      (context.tr('Newspaper'), 'pcs', 1),
    ];
    return ListView(padding: const EdgeInsets.only(top: 8, bottom: 96), children: [
      if (book.supplies.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: Text(context.tr('Mark each day with one tap. At the end of the month the total is ready and there is no argument over the account.'),
              style: Theme.of(context).textTheme.bodyLarge),
        ),
      for (final s in book.supplies) _SupplyCard(s: s, today: today, month: month, fmt: fmt),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Wrap(spacing: 8, runSpacing: 4, children: [
          for (final (name, unit, qty) in quick)
            if (!book.supplies.any((s) => s.name == name))
              ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: Text(name),
                onPressed: () => showFormSheet<void>(context, (_) => _SupplyForm(name: name, unit: unit, qty: qty)),
              ),
          ActionChip(
            avatar: const Icon(Icons.edit_outlined, size: 18),
            label: Text(context.tr('Something else')),
            onPressed: () => showFormSheet<void>(context, (_) => const _SupplyForm()),
          ),
        ]),
      ),
    ]);
  }
}

class _SupplyCard extends ConsumerWidget {
  const _SupplyCard({required this.s, required this.today, required this.month, required this.fmt});
  final Supply s;
  final DateTime today;
  final String month;
  final Fmt fmt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.read(dailyBookProvider.notifier);
    final q = s.on(today);
    final step = s.unit == 'L' || s.unit == 'kg' ? 0.5 : 1.0;
    return SectionCard(
      title: s.name,
      icon: Icons.local_drink_outlined,
      accent: Brand.sky,
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SupplyScreen(id: s.id))),
      action: const Icon(Icons.chevron_right),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (q == null)
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => n.markSupply(s.id, today, s.qty),
                icon: const Icon(Icons.check),
                label: Text(context.tr('Came: {amount}', {'amount': amountText(context, s.qty, s.unit)})),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: () => n.markSupply(s.id, today, 0), child: Text(context.tr('No'))),
          ])
        else
          Row(children: [
            Icon(q == 0 ? Icons.cancel : Icons.check_circle, color: q == 0 ? Brand.warning : Brand.green),
            const SizedBox(width: 8),
            Expanded(
              child: Text(q == 0 ? context.tr('Did not come today') : context.tr('Today: {amount}', {'amount': amountText(context, q, s.unit)}),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            if (q > 0) ...[
              IconButton(
                  tooltip: context.tr('Less'),
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: q > step ? () => n.markSupply(s.id, today, q - step) : null),
              IconButton(tooltip: context.tr('More'), icon: const Icon(Icons.add_circle_outline), onPressed: () => n.markSupply(s.id, today, q + step)),
            ],
            IconButton(tooltip: context.tr('Clear'), icon: const Icon(Icons.undo), onPressed: () => n.markSupply(s.id, today, null)),
          ]),
        const SizedBox(height: 10),
        Row(children: [
          _Fact(context.tr('This month'), amountText(context, s.monthQty(month), s.unit)),
          _Fact(context.tr('Bill so far'), fmt.money(s.monthMinor(month))),
          _Fact(context.tr('Left to pay'), fmt.money(s.totalDue), color: s.totalDue > 0 ? Brand.danger : Brand.green),
        ]),
      ]),
    );
  }
}

class SupplyScreen extends ConsumerStatefulWidget {
  const SupplyScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<SupplyScreen> createState() => _SupplyScreenState();
}

class _SupplyScreenState extends ConsumerState<SupplyScreen> {
  int _back = 0;

  Future<void> _day(Supply s, DateTime d) async {
    final q = await showFormSheet<double>(context, (_) => _QtyForm(title: ref.read(fmtProvider).weekdayDate(d), unit: s.unit, initial: s.on(d) ?? s.qty));
    if (q == null) return;
    await ref.read(dailyBookProvider.notifier).markSupply(s.id, d, q < 0 ? null : q);
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(dailyBookProvider).value;
    final s = book?.supplies.where((x) => x.id == widget.id).firstOrNull;
    if (s == null) return Scaffold(appBar: ZAppBar(), body: EmptyState(icon: Icons.delete_outline, text: context.tr('This record was deleted.')));
    final fmt = ref.watch(fmtProvider);
    final cur = ref.watch(settingsProvider.select((x) => x.currency));
    final today = ref.watch(todayProvider);
    final m = DateTime(today.year, today.month - _back);
    final ym = Dates.ym(m);
    final due = s.dueFor(ym);
    return Scaffold(
      appBar: ZAppBar(title: Text(s.name), actions: [
        IconButton(tooltip: context.tr('Edit'), icon: const Icon(Icons.edit_outlined), onPressed: () => showFormSheet<void>(context, (_) => _SupplyForm(existing: s))),
        IconButton(
          tooltip: context.tr('Delete'),
          icon: const Icon(Icons.delete_outline),
          onPressed: () async {
            if (!await confirmDialog(context,
                title: context.tr('Delete {name}?', {'name': s.name}),
                body: context.tr('All its days are deleted. Expenses already in Money stay.'),
                confirm: context.tr('Delete'),
                danger: true)) {
              return;
            }
            await ref.read(dailyBookProvider.notifier).deleteSupply(s.id);
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ]),
      body: ListView(padding: const EdgeInsets.only(top: 6, bottom: 96), children: [
        SectionCard(
          accent: Brand.sky,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _MonthBar(label: fmt.month(m), onBack: () => setState(() => _back++), onNext: _back == 0 ? null : () => setState(() => _back--)),
            _MonthGrid(
              month: m,
              today: today,
              text: (d) => switch (s.on(d)) { null => null, 0 => '✕', final q => qtyText(q) },
              color: (d) => switch (s.on(d)) { null => null, 0 => Brand.warning, _ => Brand.emerald },
              onTap: (d) => _day(s, d),
            ),
            const SizedBox(height: 6),
            Text(context.tr('Tap a day to correct it.'), style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
        SectionCard(
          title: context.tr('Account of the month'),
          icon: Icons.receipt_long_outlined,
          accent: Brand.emerald,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              _Fact(context.tr('Total quantity'), amountText(context, s.monthQty(ym), s.unit)),
              _Fact(context.tr('Days came'), '${s.daysCame(ym)}'),
              _Fact(context.tr('Days off'), '${s.daysOff(ym)}'),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              _Fact(context.tr('Bill'), fmt.money(s.monthMinor(ym))),
              _Fact(context.tr('Paid'), fmt.money(s.paidFor(ym))),
              _Fact(context.tr('Left'), fmt.money(due), color: due > 0 ? Brand.danger : Brand.green),
            ]),
            ..._payments(context, ref, s.payments, ym, cur),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.payments_outlined),
                  label: Text(context.tr('Pay')),
                  onPressed: due <= 0
                      ? null
                      : () async {
                          final note = '${s.name} · ${fmt.month(m)}';
                          final a = await _askMoney(context, cur,
                              title: context.tr('Pay for {month}', {'month': fmt.month(m)}), initial: due, note: context.tr('It is also written as an expense in Money.'));
                          if (a == null) return;
                          await ref.read(dailyBookProvider.notifier).pay(supplyId: s.id, month: ym, amountMinor: a, note: note);
                          if (context.mounted) showSnack(context, context.tr('Paid and added to Money.'));
                        },
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: context.tr('Send account'),
                icon: const Icon(Icons.share_outlined),
                onPressed: () => SharePlus.instance.share(ShareParams(
                    text: [
                  '${s.name} · ${fmt.month(m)}',
                  '${context.tr('Total quantity')}: ${amountText(context, s.monthQty(ym), s.unit)}',
                  '${context.tr('Days off')}: ${s.daysOff(ym)}',
                  '${context.tr('Bill')}: ${fmt.money(s.monthMinor(ym))}',
                  '${context.tr('Paid')}: ${fmt.money(s.paidFor(ym))}',
                  '${context.tr('Left')}: ${fmt.money(due)}',
                ].join('\n'))),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// Returns the amount, zero for "did not come", or -1 to clear the day.
class _QtyForm extends StatefulWidget {
  const _QtyForm({required this.title, required this.unit, required this.initial});
  final String title, unit;
  final double initial;
  @override
  State<_QtyForm> createState() => _QtyFormState();
}

class _QtyFormState extends State<_QtyForm> {
  late final _c = TextEditingController(text: qtyText(widget.initial));
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        TextField(
          controller: _c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: context.tr('Amount that came'), suffixText: unitText(context.tr, widget.unit)),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () {
            final v = readDouble(_c.text);
            if (v == null || v < 0 || v > 10000) {
              showSnack(context, context.tr('Please check the numbers.'));
              return;
            }
            Navigator.pop(context, v);
          },
          child: Text(context.tr('Save')),
        ),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () => Navigator.pop(context, 0.0), child: Text(context.tr('Did not come'))),
        TextButton(onPressed: () => Navigator.pop(context, -1.0), child: Text(context.tr('Clear this day'))),
      ]);
}

class _SupplyForm extends ConsumerStatefulWidget {
  const _SupplyForm({this.existing, this.name, this.unit, this.qty});
  final Supply? existing;
  final String? name, unit;
  final double? qty;
  @override
  ConsumerState<_SupplyForm> createState() => _SupplyFormState();
}

class _SupplyFormState extends ConsumerState<_SupplyForm> {
  late final String _cur = ref.read(settingsProvider).currency;
  late final _name = TextEditingController(text: widget.existing?.name ?? widget.name);
  late final _qty = TextEditingController(text: qtyText(widget.existing?.qty ?? widget.qty ?? 1));
  late final _rate = TextEditingController(text: _plainMoney(widget.existing?.rateMinor ?? 0, _cur));
  late String _unit = widget.existing?.unit ?? widget.unit ?? 'pcs';

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _rate.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim(), q = readDouble(_qty.text), r = Money.parse(_rate.text, _cur);
    if (name.isEmpty || q == null || q <= 0 || r == null) {
      showSnack(context, context.tr('Write the name, the daily amount and the price.'));
      return;
    }
    final n = ref.read(dailyBookProvider.notifier);
    final e = widget.existing;
    await n.saveSupply(e == null ? Supply(id: newId(), name: name, unit: _unit, qty: q, rateMinor: r) : e.copy(name: name, unit: _unit, qty: q, rateMinor: r));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.existing == null ? context.tr('What comes every day?') : context.tr('Edit'), style: Theme.of(context).textTheme.titleLarge),
      gap,
      TextField(controller: _name, decoration: InputDecoration(labelText: context.tr('Name (for example: milk)'))),
      gap,
      Row(children: [
        Expanded(
          child: TextField(
              controller: _qty,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: context.tr('Every day'))),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: supplyUnits.contains(_unit) ? _unit : 'pcs',
            isExpanded: true,
            decoration: InputDecoration(labelText: context.tr('Unit')),
            items: [for (final u in supplyUnits) DropdownMenuItem(value: u, child: Text(unitText(context.tr, u)))],
            onChanged: (v) => setState(() => _unit = v ?? _unit),
          ),
        ),
      ]),
      gap,
      TextField(
        controller: _rate,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: context.tr('Price of one {unit}', {'unit': unitText(context.tr, _unit)}),
          suffixText: _cur,
          helperText: widget.existing == null ? null : context.tr('A new price is used from now on. Old days keep their price.'),
          helperMaxLines: 2,
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(onPressed: _save, child: Text(context.tr('Save'))),
    ]);
  }
}

// ---------------------------------------------------------------------- food

class _MealsTab extends ConsumerWidget {
  const _MealsTab(this.book);
  final DailyBook book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final fmt = ref.watch(fmtProvider);
    final lang = ref.watch(settingsProvider.select((s) => s.language));
    final n = ref.read(dailyBookProvider.notifier);
    String show(String m) => book.dishNamed(m)?.label(lang) ?? m;

    Future<void> buy(String meal) async {
      final dish = book.dishNamed(meal);
      final items = dish?.shopping(lang) ?? const <String>[];
      if (items.isEmpty) {
        showSnack(context, context.tr('This dish has no shopping list yet. Add it with "My dish".'));
        return;
      }
      final shop = ref.read(shoppingRepoProvider);
      final list = await shop.defaultListId();
      for (final i in items) {
        await shop.addItem(list, i);
      }
      if (context.mounted) showSnack(context, context.tr('{count} items added to shopping list', {'count': items.length}));
    }

    final now = book.meals[Dates.ymd(today)];
    return ListView(padding: const EdgeInsets.only(top: 8, bottom: 96), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: Raised3D(
          colors: const [Color(0xFFFB923C), Brand.orange, Color(0xFFC2410C)],
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(context.tr('What to cook today?')),
            const SizedBox(height: 4),
            Text(now == null ? context.tr('Not decided yet') : show(now), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 4, children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFFC2410C)),
                onPressed: () {
                  final d = book.suggest(today, not: now);
                  if (d != null) n.setMeal(today, d.name);
                },
                icon: const Icon(Icons.casino_outlined),
                label: Text(now == null ? context.tr('Suggest a dish') : context.tr('Another one')),
              ),
              if (now != null)
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0x33FFFFFF), foregroundColor: Colors.white),
                  onPressed: () => buy(now),
                  icon: const Icon(Icons.add_shopping_cart),
                  label: Text(context.tr('Add to shopping')),
                ),
            ]),
          ]),
        ),
      ),
      SectionCard(
        title: context.tr('This week'),
        icon: Icons.restaurant_menu,
        accent: Brand.orange,
        action: TextButton(
          onPressed: () async {
            for (var i = 0; i < 7; i++) {
              final d = DateTime(today.year, today.month, today.day + i);
              final b = ref.read(dailyBookProvider).value ?? book;
              if (b.meals[Dates.ymd(d)] == null) await n.setMeal(d, b.suggest(d)?.name);
            }
          },
          child: Text(context.tr('Fill the week')),
        ),
        child: Column(children: [
          for (var i = 0; i < 7; i++)
            Builder(builder: (context) {
              final d = DateTime(today.year, today.month, today.day + i);
              final m = book.meals[Dates.ymd(d)];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(m == null ? '—' : show(m), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(i == 0 ? context.tr('Today') : fmt.weekdayDate(d)),
                trailing: m == null
                    ? const Icon(Icons.add)
                    : IconButton(tooltip: context.tr('Clear'), icon: const Icon(Icons.close), onPressed: () => n.setMeal(d, null)),
                onTap: () async {
                  final pick = await showFormSheet<String>(context, (_) => _DishPicker(book: book, language: lang));
                  if (pick != null) await n.setMeal(d, pick);
                },
              );
            }),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: OutlinedButton.icon(
          onPressed: () => showFormSheet<void>(context, (_) => const _DishForm()),
          icon: const Icon(Icons.add),
          label: Text(context.tr('My dish')),
        ),
      ),
    ]);
  }
}

class _DishPicker extends StatefulWidget {
  const _DishPicker({required this.book, required this.language});
  final DailyBook book;
  final String language;
  @override
  State<_DishPicker> createState() => _DishPickerState();
}

class _DishPickerState extends State<_DishPicker> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final all = [...widget.book.dishes, ...builtInDishes];
    final hits = [for (final d in all) if (q.isEmpty || d.name.toLowerCase().contains(q) || d.ur.contains(_q.trim())) d];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: context.tr('Choose or write a dish')),
        onChanged: (v) => setState(() => _q = v),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 8, children: [
        if (_q.trim().isNotEmpty && !hits.any((d) => d.name.toLowerCase() == q || d.ur == _q.trim()))
          ActionChip(avatar: const Icon(Icons.add, size: 18), label: Text(_q.trim()), onPressed: () => Navigator.pop(context, _q.trim())),
        for (final d in hits) ActionChip(label: Text(d.label(widget.language)), onPressed: () => Navigator.pop(context, d.name)),
      ]),
    ]);
  }
}

class _DishForm extends ConsumerStatefulWidget {
  const _DishForm();
  @override
  ConsumerState<_DishForm> createState() => _DishFormState();
}

class _DishFormState extends ConsumerState<_DishForm> {
  final _name = TextEditingController(), _items = TextEditingController();
  @override
  void dispose() {
    _name.dispose();
    _items.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.tr('My dish'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        TextField(controller: _name, decoration: InputDecoration(labelText: context.tr('Dish name'))),
        const SizedBox(height: 12),
        TextField(controller: _items, minLines: 1, maxLines: 3, decoration: InputDecoration(labelText: context.tr('What to buy for it (comma separated)'))),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () async {
            final d = Dish.fromJson({'n': _name.text, 'i': _items.text.split(RegExp(r'[,،\n]'))});
            if (d == null) {
              showSnack(context, context.tr('Write a name.'));
              return;
            }
            await ref.read(dailyBookProvider.notifier).saveDish(d);
            if (context.mounted) Navigator.pop(context);
          },
          child: Text(context.tr('Save')),
        ),
      ]);
}

// --------------------------------------------------------------------- staff

class _WorkersTab extends ConsumerWidget {
  const _WorkersTab(this.book);
  final DailyBook book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final fmt = ref.watch(fmtProvider);
    return ListView(padding: const EdgeInsets.only(top: 8, bottom: 96), children: [
      if (book.workers.isEmpty)
        EmptyState(
          icon: Icons.badge_outlined,
          text: context.tr('Keep days off, advances and salary of a maid, driver, cook or guard here. Only mark the days off.'),
          actionLabel: context.tr('Add person'),
          onAction: () => showFormSheet<void>(context, (_) => const _WorkerForm()),
        ),
      for (final w in book.workers)
        SectionCard(
          title: w.role == null ? w.name : '${w.name} · ${w.role}',
          icon: Icons.person_outline,
          accent: Brand.indigo,
          action: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WorkerScreen(id: w.id))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _TodayLeave(w: w, day: today),
            const SizedBox(height: 10),
            Row(children: [
              _Fact(context.tr('Days off'), qtyText(w.leavesIn(Dates.ym(today)))),
              _Fact(context.tr('Paid this month'), fmt.money(w.paidFor(Dates.ym(today)))),
              _Fact(context.tr('Left'), fmt.money(w.dueFor(today))),
            ]),
          ]),
        ),
      if (book.workers.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: OutlinedButton.icon(
              onPressed: () => showFormSheet<void>(context, (_) => const _WorkerForm()), icon: const Icon(Icons.add), label: Text(context.tr('Add person'))),
        ),
    ]);
  }
}

class _TodayLeave extends ConsumerWidget {
  const _TodayLeave({required this.w, required this.day});
  final Worker w;
  final DateTime day;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Wrap(spacing: 8, children: [
        for (final (v, label) in [(0.0, context.tr('Present')), (0.5, context.tr('Half day')), (1.0, context.tr('Day off'))])
          ChoiceChip(label: Text(label), selected: w.leaveOn(day) == v, onSelected: (_) => ref.read(dailyBookProvider.notifier).markLeave(w.id, day, v)),
      ]);
}

class WorkerScreen extends ConsumerStatefulWidget {
  const WorkerScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<WorkerScreen> createState() => _WorkerScreenState();
}

class _WorkerScreenState extends ConsumerState<WorkerScreen> {
  int _back = 0;

  @override
  Widget build(BuildContext context) {
    final w = ref.watch(dailyBookProvider).value?.workers.where((x) => x.id == widget.id).firstOrNull;
    if (w == null) return Scaffold(appBar: ZAppBar(), body: EmptyState(icon: Icons.delete_outline, text: context.tr('This record was deleted.')));
    final fmt = ref.watch(fmtProvider);
    final cur = ref.watch(settingsProvider.select((x) => x.currency));
    final today = ref.watch(todayProvider);
    final m = DateTime(today.year, today.month - _back);
    final ym = Dates.ym(m);
    final due = w.dueFor(m);
    return Scaffold(
      appBar: ZAppBar(title: Text(w.name), actions: [
        IconButton(tooltip: context.tr('Edit'), icon: const Icon(Icons.edit_outlined), onPressed: () => showFormSheet<void>(context, (_) => _WorkerForm(existing: w))),
        IconButton(
          tooltip: context.tr('Delete'),
          icon: const Icon(Icons.delete_outline),
          onPressed: () async {
            if (!await confirmDialog(context,
                title: context.tr('Delete {name}?', {'name': w.name}),
                body: context.tr('All its days are deleted. Expenses already in Money stay.'),
                confirm: context.tr('Delete'),
                danger: true)) {
              return;
            }
            await ref.read(dailyBookProvider.notifier).deleteWorker(w.id);
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ]),
      body: ListView(padding: const EdgeInsets.only(top: 6, bottom: 96), children: [
        SectionCard(
          accent: Brand.indigo,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _MonthBar(label: fmt.month(m), onBack: () => setState(() => _back++), onNext: _back == 0 ? null : () => setState(() => _back--)),
            _MonthGrid(
              month: m,
              today: today,
              text: (d) => switch (w.leaveOn(d)) { 0 => null, 0.5 => '½', _ => '✕' },
              color: (d) => w.leaveOn(d) == 0 ? null : (w.leaveOn(d) == 0.5 ? Brand.warning : Brand.danger),
              // Tapping goes round: present, day off, half day.
              onTap: (d) => ref.read(dailyBookProvider.notifier).markLeave(w.id, d, switch (w.leaveOn(d)) { 0 => 1, 1 => 0.5, _ => 0 }),
            ),
            const SizedBox(height: 6),
            Text(context.tr('Tap a day: once for a day off, twice for a half day.'), style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
        SectionCard(
          title: context.tr('Salary'),
          icon: Icons.payments_outlined,
          accent: Brand.emerald,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              _Fact(context.tr('This month'), fmt.money(w.salaryFor(m))),
              _Fact(context.tr('Paid'), fmt.money(w.paidFor(ym))),
              _Fact(context.tr('Left'), fmt.money(due), color: due > 0 ? Brand.danger : Brand.green),
            ]),
            const SizedBox(height: 6),
            Text(w.cutLeaves
                ? context.tr('Salary is cut after {n} days off.', {'n': w.freeLeaves})
                : context.tr('Days off do not cut the salary.')),
            ..._payments(context, ref, w.payments, ym, cur),
            const SizedBox(height: 10),
            FilledButton.icon(
              icon: const Icon(Icons.payments_outlined),
              label: Text(context.tr('Give salary or advance')),
              onPressed: () async {
                final note = '${context.tr('Salary')}: ${w.name} · ${fmt.month(m)}';
                final a = await _askMoney(context, cur,
                    title: context.tr('Pay for {month}', {'month': fmt.month(m)}), initial: due > 0 ? due : 0, note: context.tr('It is also written as an expense in Money.'));
                if (a == null) return;
                await ref.read(dailyBookProvider.notifier).pay(workerId: w.id, month: ym, amountMinor: a, note: note);
                if (context.mounted) showSnack(context, context.tr('Paid and added to Money.'));
              },
            ),
          ]),
        ),
      ]),
    );
  }
}

class _WorkerForm extends ConsumerStatefulWidget {
  const _WorkerForm({this.existing});
  final Worker? existing;
  @override
  ConsumerState<_WorkerForm> createState() => _WorkerFormState();
}

class _WorkerFormState extends ConsumerState<_WorkerForm> {
  late final String _cur = ref.read(settingsProvider).currency;
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _role = TextEditingController(text: widget.existing?.role);
  late final _salary = TextEditingController(text: _plainMoney(widget.existing?.salaryMinor ?? 0, _cur));
  late final _free = TextEditingController(text: '${widget.existing?.freeLeaves ?? 2}');
  late bool _cut = widget.existing?.cutLeaves ?? false;
  late DateTime _joined = widget.existing == null ? Dates.startOfMonth(DateTime.now()) : DateTime.parse(widget.existing!.joined);

  @override
  void dispose() {
    for (final c in [_name, _role, _salary, _free]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim(), sal = Money.parse(_salary.text, _cur), free = readInt(_free.text) ?? 0;
    if (name.isEmpty || sal == null) {
      showSnack(context, context.tr('Write the name and the monthly salary.'));
      return;
    }
    final e = widget.existing;
    await ref.read(dailyBookProvider.notifier).saveWorker(Worker(
          id: e?.id ?? newId(),
          name: name,
          role: _role.text.trim().isEmpty ? null : _role.text.trim(),
          salaryMinor: sal,
          joined: Dates.ymd(_joined),
          cutLeaves: _cut,
          freeLeaves: free.clamp(0, 31),
          leaves: e?.leaves ?? const {},
          payments: e?.payments ?? const [],
        ));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    final fmt = ref.watch(fmtProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.existing == null ? context.tr('Add person') : context.tr('Edit'), style: Theme.of(context).textTheme.titleLarge),
      gap,
      TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: context.tr('Name'))),
      gap,
      TextField(controller: _role, decoration: InputDecoration(labelText: context.tr('Work (maid, driver, cook)'))),
      gap,
      TextField(
          controller: _salary,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: context.tr('Monthly salary'), suffixText: _cur)),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event),
        title: Text(context.tr('Started: {date}', {'date': fmt.date(_joined)})),
        onTap: () async {
          final d = await pickDateTime(context, initial: _joined, withTime: false);
          if (d != null) setState(() => _joined = d);
        },
      ),
      SwitchListTile(
          contentPadding: EdgeInsets.zero, value: _cut, onChanged: (v) => setState(() => _cut = v), title: Text(context.tr('Cut salary for extra days off'))),
      if (_cut)
        TextField(controller: _free, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: context.tr('Days off allowed each month'))),
      const SizedBox(height: 16),
      FilledButton(onPressed: _save, child: Text(context.tr('Save'))),
    ]);
  }
}

// -------------------------------------------------------------------- meters

IconData _meterIcon(String k) => switch (k) {
      'gas' => Icons.local_fire_department_outlined,
      'water' => Icons.water_drop_outlined,
      _ => Icons.bolt,
    };

class _MetersTab extends ConsumerWidget {
  const _MetersTab(this.book);
  final DailyBook book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.watch(fmtProvider);
    final n = ref.read(dailyBookProvider.notifier);
    return ListView(padding: const EdgeInsets.only(top: 8, bottom: 96), children: [
      if (book.meters.isEmpty)
        EmptyState(
          icon: Icons.bolt,
          text: context.tr('Write the meter reading every few days. You see the units used since the last bill and get a warning before you cross your limit.'),
          actionLabel: context.tr('Add meter'),
          onAction: () => showFormSheet<void>(context, (_) => const _MeterForm()),
        ),
      for (final m in book.meters)
        SectionCard(
          title: m.name,
          icon: _meterIcon(m.kind),
          accent: m.overLimit ? Brand.danger : Brand.amber,
          action: PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'edit') await showFormSheet<void>(context, (_) => _MeterForm(existing: m));
              if (v == 'undo' && m.readings.isNotEmpty) await n.saveMeter(m.copy(readings: m.readings.sublist(0, m.readings.length - 1)));
              if (v == 'delete' &&
                  context.mounted &&
                  await confirmDialog(context, title: context.tr('Delete {name}?', {'name': m.name}), confirm: context.tr('Delete'), danger: true)) {
                await n.deleteMeter(m.id);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: Text(context.tr('Edit'))),
              if (m.readings.isNotEmpty) PopupMenuItem(value: 'undo', child: Text(context.tr('Delete the last reading'))),
              PopupMenuItem(value: 'delete', child: Text(context.tr('Delete'))),
            ],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (m.readings.isEmpty)
              Text(context.tr('Write today\'s reading to start.'))
            else ...[
              Row(children: [
                _Fact(context.tr('Units used'), qtyText(m.used), color: m.overLimit ? Brand.danger : null),
                _Fact(context.tr('A day'), m.perDay == null ? '—' : m.perDay!.toStringAsFixed(1)),
                _Fact(context.tr('In 30 days'), m.month == null ? '—' : '≈ ${m.month}'),
              ]),
              if (m.limit case final l?) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                      value: l == 0 ? 1 : (m.used / l).clamp(0, 1).toDouble(), minHeight: 10, color: m.overLimit ? Brand.danger : (m.used > l * 0.8 ? Brand.warning : Brand.green)),
                ),
                const SizedBox(height: 6),
                Text(m.overLimit
                    ? context.tr('Your limit of {n} units is crossed.', {'n': l})
                    : m.limitDay != null
                        ? context.tr('At this speed {n} units will be crossed on {date}.', {'n': l, 'date': fmt.date(m.limitDay!)})
                        : context.tr('{n} units left before your limit.', {'n': qtyText(l - m.used)})),
              ],
              const SizedBox(height: 6),
              Text(
                context.tr('Last reading {value} on {date}', {'value': qtyText(m.last!.value), 'date': fmt.date(DateTime.parse(m.last!.day))}),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () => showFormSheet<void>(context, (_) => _ReadingForm(meter: m)),
              icon: const Icon(Icons.add),
              label: Text(context.tr('Write reading')),
            ),
          ]),
        ),
      if (book.meters.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: OutlinedButton.icon(
              onPressed: () => showFormSheet<void>(context, (_) => const _MeterForm()), icon: const Icon(Icons.add), label: Text(context.tr('Add meter'))),
        ),
    ]);
  }
}

class _MeterForm extends ConsumerStatefulWidget {
  const _MeterForm({this.existing});
  final Meter? existing;
  @override
  ConsumerState<_MeterForm> createState() => _MeterFormState();
}

class _MeterFormState extends ConsumerState<_MeterForm> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _limit = TextEditingController(text: widget.existing == null ? '200' : '${widget.existing!.limit ?? ''}');
  late String _kind = widget.existing?.kind ?? 'electricity';

  @override
  void dispose() {
    _name.dispose();
    _limit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kinds = {'electricity': context.tr('Electricity'), 'gas': context.tr('Gas'), 'water': context.tr('Water')};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.existing == null ? context.tr('Add meter') : context.tr('Edit'), style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [for (final e in kinds.entries) ButtonSegment(value: e.key, label: Text(e.value))],
        selected: {_kind},
        onSelectionChanged: (s) => setState(() => _kind = s.first),
      ),
      const SizedBox(height: 12),
      TextField(controller: _name, decoration: InputDecoration(labelText: context.tr('Name (optional, for example: upper floor)'))),
      const SizedBox(height: 12),
      TextField(
        controller: _limit,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
            labelText: context.tr('Warn me before this many units (optional)'),
            helperText: context.tr('Counted from the last bill reading. Leave empty for no warning.'),
            helperMaxLines: 2),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () async {
          final e = widget.existing;
          final limit = _limit.text.trim().isEmpty ? null : readInt(_limit.text);
          if (_limit.text.trim().isNotEmpty && (limit == null || limit <= 0)) {
            showSnack(context, context.tr('Please check the numbers.'));
            return;
          }
          final name = _name.text.trim();
          await ref.read(dailyBookProvider.notifier).saveMeter(
              Meter(id: e?.id ?? newId(), name: name.isEmpty ? kinds[_kind]! : name, kind: _kind, limit: limit, readings: e?.readings ?? const []));
          if (context.mounted) Navigator.pop(context);
        },
        child: Text(context.tr('Save')),
      ),
    ]);
  }
}

class _ReadingForm extends ConsumerStatefulWidget {
  const _ReadingForm({required this.meter});
  final Meter meter;
  @override
  ConsumerState<_ReadingForm> createState() => _ReadingFormState();
}

class _ReadingFormState extends ConsumerState<_ReadingForm> {
  final _c = TextEditingController();
  DateTime _day = DateTime.now();
  bool _bill = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.meter.name, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      TextField(
        controller: _c,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: context.tr('Meter reading'),
          helperText: widget.meter.last == null ? null : context.tr('Last time: {value}', {'value': qtyText(widget.meter.last!.value)}),
        ),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event),
        title: Text(fmt.date(_day)),
        onTap: () async {
          final d = await pickDateTime(context, initial: _day, withTime: false);
          if (d != null) setState(() => _day = d);
        },
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _bill,
        onChanged: (v) => setState(() => _bill = v),
        title: Text(context.tr('This is the reading on the bill')),
        subtitle: Text(context.tr('Units are counted from here again.')),
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: () async {
          final v = readDouble(_c.text);
          if (v == null || v < 0) {
            showSnack(context, context.tr('Please check the numbers.'));
            return;
          }
          if (_day.isAfter(DateTime.now())) {
            showSnack(context, context.tr('This date has not come yet.'));
            return;
          }
          final next = widget.meter.add(MeterReading(Dates.ymd(_day), v, bill: _bill));
          if (next == null) {
            showSnack(context, context.tr('A meter only goes up. Check the reading and the date.'));
            return;
          }
          await ref.read(dailyBookProvider.notifier).saveMeter(next);
          if (context.mounted) Navigator.pop(context);
        },
        child: Text(context.tr('Save')),
      ),
    ]);
  }
}

// ------------------------------------------------------------------ messages

class _MessagesForm extends ConsumerWidget {
  const _MessagesForm();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(dayMessagesProvider).value ?? const DayMessages();
    final fmt = ref.watch(fmtProvider);
    final n = ref.read(dayMessagesProvider.notifier);
    Future<void> set(DayMessages Function(DayMessages s) f, {bool on = false}) async {
      if (on && !await ref.read(notificationServiceProvider).requestPermission()) {
        if (context.mounted) showSnack(context, context.tr('Notifications are off for Zahi Life. Turn them on in the phone settings.'));
        return;
      }
      await n.change((s) => f(s).copy(asked: true));
    }

    Widget row(String title, String sub, bool on, int min, ValueChanged<bool> toggle, ValueChanged<int> time) => Column(children: [
          SwitchListTile(contentPadding: EdgeInsets.zero, value: on, onChanged: toggle, title: Text(title), subtitle: Text(sub)),
          if (on)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: Text(fmt.minutes(min)),
              onTap: () async {
                final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: min ~/ 60, minute: min % 60));
                if (t != null) time(t.hour * 60 + t.minute);
              },
            ),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('Morning and evening messages'), style: Theme.of(context).textTheme.titleLarge),
      row(context.tr('Morning'), context.tr('Tasks, reminders and bills of the day'), s.morning, s.morningMin, (v) => set((s) => s.copy(morning: v), on: v),
          (m) => set((s) => s.copy(morningMin: m))),
      row(context.tr('Evening'), context.tr('Write expenses and tick what is done'), s.evening, s.eveningMin, (v) => set((s) => s.copy(evening: v), on: v),
          (m) => set((s) => s.copy(eveningMin: m))),
    ]);
  }
}
