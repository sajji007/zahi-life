import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import 'tools_logic.dart';

class _Tool {
  const _Tool(this.title, this.icon, this.builder);
  final String title;
  final IconData icon;
  final Widget Function() builder;
}

final _tools = <_Tool>[
  _Tool('Calculator', Icons.calculate_outlined, () => const CalculatorTool()),
  _Tool('Unit converter', Icons.straighten, () => const UnitConverterTool()),
  _Tool('Loan instalment', Icons.account_balance_outlined, () => const EmiTool()),
  _Tool('Percent & discount', Icons.percent, () => const PercentTool()),
  _Tool('Split a bill', Icons.groups_outlined, () => const SplitBillTool()),
  _Tool('Age & dates', Icons.cake_outlined, () => const DateTool()),
  _Tool('BMI', Icons.monitor_weight_outlined, () => const BmiTool()),
  _Tool('Zakat', Icons.volunteer_activism_outlined, () => const ZakatTool()),
  _Tool('Make a QR code', Icons.qr_code_2, () => const QrMakeTool()),
  _Tool('Scan a QR code', Icons.qr_code_scanner, () => const QrScanTool()),
];

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: ZAppBar(title: Text(context.tr('Tools'))),
        body: GridView.extent(
          maxCrossAxisExtent: 180,
          padding: const EdgeInsets.all(16),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.25,
          children: [
            for (final t in _tools)
              Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => t.builder())),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(t.icon, size: 32, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(height: 8),
                      Text(context.tr(t.title), textAlign: TextAlign.center),
                    ]),
                  ),
                ),
              ),
          ],
        ),
      );
}

double? _num(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '').trim());

String _fixed(num v, [int digits = 2]) {
  final s = v.toStringAsFixed(digits);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}

/// Shared page layout: inputs on top, result card below, recalculated on edit.
class _ToolPage extends StatelessWidget {
  const _ToolPage({required this.title, required this.children, this.note});
  final String title;
  final List<Widget> children;
  final String? note;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: ZAppBar(title: Text(context.tr(title))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          ...children,
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(context.tr(note!), style: Theme.of(context).textTheme.bodySmall),
            ),
        ]),
      );
}

Widget _field(BuildContext context, TextEditingController c, String label, VoidCallback onChanged, {String? suffix}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: context.tr(label), suffixText: suffix, border: const OutlineInputBorder()),
        onChanged: (_) => onChanged(),
      ),
    );

class _Result extends StatelessWidget {
  const _Result(this.lines);
  final List<(String, String)> lines;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    if (lines.isEmpty) return const SizedBox.shrink();
    return Card(
      color: t.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          for (final (label, value) in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(child: Text(context.tr(label))),
                SelectableText(value, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
              ]),
            ),
        ]),
      ),
    );
  }
}

// Calculator ----------------------------------------------------------------

class CalculatorTool extends StatefulWidget {
  const CalculatorTool({super.key});
  @override
  State<CalculatorTool> createState() => _CalculatorToolState();
}

class _CalculatorToolState extends State<CalculatorTool> {
  String _expr = '';
  String _last = '';

  void _press(String k) {
    setState(() {
      switch (k) {
        case 'C':
          _expr = '';
          _last = '';
        case '⌫':
          if (_expr.isNotEmpty) _expr = _expr.substring(0, _expr.length - 1);
        case '=':
          final v = evaluateExpression(_expr);
          if (v != null) {
            _last = '$_expr =';
            _expr = _fixed(v, 8);
          } else {
            _last = '';
          }
        default:
          if (_expr.length < 60) _expr += k;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final preview = evaluateExpression(_expr);
    const keys = ['C', '(', ')', '÷', '7', '8', '9', '×', '4', '5', '6', '-', '1', '2', '3', '+', '%', '0', '.', '⌫'];
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Calculator'))),
      body: Column(children: [
        Expanded(
          child: Container(
            alignment: AlignmentDirectional.bottomEnd,
            padding: const EdgeInsets.all(20),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(_last, style: t.textTheme.bodyLarge),
                SelectableText(_expr.isEmpty ? '0' : _expr, style: t.textTheme.displaySmall),
                if (preview != null && _expr.isNotEmpty && _fixed(preview, 8) != _expr)
                  Text('= ${_fixed(preview, 8)}', style: t.textTheme.titleMedium?.copyWith(color: t.colorScheme.outline)),
              ]),
            ),
          ),
        ),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.6,
                children: [
                  for (final k in keys)
                    FilledButton.tonal(
                      onPressed: () => _press(k),
                      child: Text(k, style: const TextStyle(fontSize: 22)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: FilledButton(onPressed: () => _press('='), child: const Text('=', style: TextStyle(fontSize: 24))),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

// Unit converter -----------------------------------------------------------

class UnitConverterTool extends StatefulWidget {
  const UnitConverterTool({super.key});
  @override
  State<UnitConverterTool> createState() => _UnitConverterToolState();
}

class _UnitConverterToolState extends State<UnitConverterTool> {
  var _cat = Units.categories.first;
  late String _from = _cat.units[2].key;
  late String _to = _cat.units[5].key;
  final _value = TextEditingController(text: '1');

  @override
  Widget build(BuildContext context) {
    final v = _num(_value);
    final out = v == null ? null : Units.convert(_cat.key, _from, _to, v);
    DropdownButtonFormField<String> unitPicker(String value, String label, ValueChanged<String> on) => DropdownButtonFormField<String>(
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: context.tr(label), border: const OutlineInputBorder()),
          items: [for (final u in _cat.units) DropdownMenuItem(value: u.key, child: Text(context.tr(u.label)))],
          onChanged: (k) => k == null ? null : setState(() => on(k)),
        );
    return _ToolPage(
      title: 'Unit converter',
      note: 'Marla and kanal sizes differ by area; this uses 225 sq ft per marla.',
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in Units.categories)
            ChoiceChip(
              label: Text(context.tr(c.label)),
              selected: c.key == _cat.key,
              onSelected: (_) => setState(() {
                _cat = c;
                _from = c.units.first.key;
                _to = c.units[1].key;
              }),
            ),
        ]),
        const SizedBox(height: 16),
        _field(context, _value, 'Value', () => setState(() {})),
        Row(children: [
          Expanded(child: unitPicker(_from, 'From', (k) => _from = k)),
          IconButton(
            tooltip: context.tr('Swap'),
            icon: const Icon(Icons.swap_horiz),
            onPressed: () => setState(() {
              final f = _from;
              _from = _to;
              _to = f;
            }),
          ),
          Expanded(child: unitPicker(_to, 'To', (k) => _to = k)),
        ]),
        const SizedBox(height: 16),
        if (out != null) _Result([('Result', _fixed(out, 6))]),
      ],
    );
  }
}

// EMI ------------------------------------------------------------------------

class EmiTool extends ConsumerStatefulWidget {
  const EmiTool({super.key});
  @override
  ConsumerState<EmiTool> createState() => _EmiToolState();
}

class _EmiToolState extends ConsumerState<EmiTool> {
  final _p = TextEditingController();
  final _r = TextEditingController();
  final _m = TextEditingController(text: '12');

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final p = _num(_p), r = _num(_r), m = int.tryParse(_m.text.trim());
    List<(String, String)> lines = const [];
    if (p != null && p > 0 && r != null && r >= 0 && m != null && m > 0 && m <= 600) {
      final e = Calc.emi(p, r, m);
      lines = [
        ('Monthly instalment', fmt.number(double.parse(e.toStringAsFixed(2)))),
        ('Total paid', fmt.number(double.parse((e * m).toStringAsFixed(2)))),
        ('Total interest', fmt.number(double.parse((e * m - p).toStringAsFixed(2)))),
      ];
    }
    return _ToolPage(
      title: 'Loan instalment',
      note: 'An estimate with a fixed yearly rate. Your lender\'s schedule, fees and rounding may differ.',
      children: [
        _field(context, _p, 'Loan amount', () => setState(() {})),
        _field(context, _r, 'Yearly interest rate', () => setState(() {}), suffix: '%'),
        _field(context, _m, 'Months', () => setState(() {})),
        _Result(lines),
      ],
    );
  }
}

// Percent & discount -----------------------------------------------------------

class PercentTool extends ConsumerStatefulWidget {
  const PercentTool({super.key});
  @override
  ConsumerState<PercentTool> createState() => _PercentToolState();
}

class _PercentToolState extends ConsumerState<PercentTool> {
  final _price = TextEditingController();
  final _pct = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final price = _num(_price), pct = _num(_pct), from = _num(_from), to = _num(_to);
    final lines = <(String, String)>[];
    if (price != null && pct != null && price >= 0 && pct >= 0 && pct <= 100) {
      final d = Calc.discount(price, pct);
      lines
        ..add(('Discount amount', fmt.number(double.parse(d.saved.toStringAsFixed(2)))))
        ..add(('Price after discount', fmt.number(double.parse(d.finalPrice.toStringAsFixed(2)))));
    }
    final change = (from != null && to != null) ? Calc.percentChange(from, to) : null;
    return _ToolPage(title: 'Percent & discount', children: [
      Text(context.tr('Discount'), style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      _field(context, _price, 'Amount', () => setState(() {})),
      _field(context, _pct, 'Percent', () => setState(() {}), suffix: '%'),
      _Result(lines),
      const SizedBox(height: 24),
      Text(context.tr('Change between two numbers'), style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      _field(context, _from, 'From', () => setState(() {})),
      _field(context, _to, 'To', () => setState(() {})),
      if (change != null) _Result([('Change', '${change >= 0 ? '+' : ''}${_fixed(change)}%')]),
    ]);
  }
}

// Split bill ----------------------------------------------------------------------

class SplitBillTool extends ConsumerStatefulWidget {
  const SplitBillTool({super.key});
  @override
  ConsumerState<SplitBillTool> createState() => _SplitBillToolState();
}

class _SplitBillToolState extends ConsumerState<SplitBillTool> {
  final _amount = TextEditingController();
  final _tip = TextEditingController(text: '0');
  int _people = 2;

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final a = _num(_amount), tip = _num(_tip) ?? 0;
    List<(String, String)> lines = const [];
    if (a != null && a >= 0 && tip >= 0) {
      final r = Calc.splitBill(a, _people, tipPct: tip);
      lines = [
        if (tip > 0) ('Tip', fmt.number(double.parse(r.tip.toStringAsFixed(2)))),
        ('Total', fmt.number(double.parse(r.total.toStringAsFixed(2)))),
        ('Each person pays', fmt.number(double.parse(r.perPerson.toStringAsFixed(2)))),
      ];
    }
    return _ToolPage(title: 'Split a bill', children: [
      _field(context, _amount, 'Bill amount', () => setState(() {})),
      _field(context, _tip, 'Tip', () => setState(() {}), suffix: '%'),
      Row(children: [
        Expanded(child: Text(context.tr('People'))),
        IconButton(onPressed: _people > 1 ? () => setState(() => _people--) : null, icon: const Icon(Icons.remove)),
        Text('$_people', style: Theme.of(context).textTheme.titleMedium),
        IconButton(onPressed: _people < 100 ? () => setState(() => _people++) : null, icon: const Icon(Icons.add)),
      ]),
      const SizedBox(height: 8),
      _Result(lines),
    ]);
  }
}

// Dates -----------------------------------------------------------------------------

class DateTool extends ConsumerStatefulWidget {
  const DateTool({super.key});
  @override
  ConsumerState<DateTool> createState() => _DateToolState();
}

class _DateToolState extends ConsumerState<DateTool> {
  DateTime? _birth;
  DateTime _a = DateTime.now();
  DateTime _b = DateTime.now().add(const Duration(days: 30));

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final now = DateTime.now();
    Widget pick(String label, DateTime? v, ValueChanged<DateTime> on, {DateTime? first}) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: Text(context.tr(label)),
          subtitle: Text(v == null ? context.tr('Tap to choose') : fmt.date(v)),
          onTap: () async {
            final d = await pickDateTime(context, initial: v, withTime: false, first: first ?? DateTime(1900));
            if (d != null) setState(() => on(d));
          },
        );
    final age = (_birth != null && !_birth!.isAfter(now)) ? Calc.age(_birth!, now) : null;
    return _ToolPage(title: 'Age & dates', children: [
      Text(context.tr('Age'), style: Theme.of(context).textTheme.titleMedium),
      pick('Date of birth', _birth, (d) => _birth = d),
      if (age != null)
        _Result([
          ('Age', context.tr('{y} years, {m} months, {d} days', {'y': age.years, 'm': age.months, 'd': age.days})),
        ]),
      const SizedBox(height: 24),
      Text(context.tr('Days between two dates'), style: Theme.of(context).textTheme.titleMedium),
      pick('From', _a, (d) => _a = d),
      pick('To', _b, (d) => _b = d),
      _Result([('Days', '${Calc.daysBetween(_a, _b)}')]),
    ]);
  }
}

// BMI ---------------------------------------------------------------------------------

class BmiTool extends StatefulWidget {
  const BmiTool({super.key});
  @override
  State<BmiTool> createState() => _BmiToolState();
}

class _BmiToolState extends State<BmiTool> {
  final _kg = TextEditingController();
  final _cm = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final kg = _num(_kg), cm = _num(_cm);
    List<(String, String)> lines = const [];
    if (kg != null && cm != null && kg > 0 && kg < 700 && cm > 40 && cm < 260) {
      final b = Calc.bmi(kg, cm);
      lines = [('BMI', _fixed(b, 1)), ('Range', context.tr(Calc.bmiCategory(b)))];
    }
    return _ToolPage(
      title: 'BMI',
      note: 'BMI is a rough guide for adults and does not account for muscle, age or pregnancy. '
          'It is not a diagnosis. Talk to a doctor about your health.',
      children: [
        _field(context, _kg, 'Weight', () => setState(() {}), suffix: 'kg'),
        _field(context, _cm, 'Height', () => setState(() {}), suffix: 'cm'),
        _Result(lines),
      ],
    );
  }
}

// Zakat -------------------------------------------------------------------------------

class ZakatTool extends ConsumerStatefulWidget {
  const ZakatTool({super.key});
  @override
  ConsumerState<ZakatTool> createState() => _ZakatToolState();
}

class _ZakatToolState extends ConsumerState<ZakatTool> {
  final _assets = TextEditingController();
  final _debts = TextEditingController(text: '0');
  final _nisab = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final a = _num(_assets), d = _num(_debts) ?? 0, n = _num(_nisab);
    List<(String, String)> lines = const [];
    if (a != null && n != null && a >= 0 && d >= 0 && n >= 0) {
      final z = Calc.zakat(assets: a, liabilities: d, nisab: n);
      lines = [
        ('Net wealth', fmt.number(double.parse((a - d).toStringAsFixed(2)))),
        ('Zakat (2.5%)', z == 0 ? context.tr('Below nisab') : fmt.number(double.parse(z.toStringAsFixed(2)))),
      ];
    }
    return _ToolPage(
      title: 'Zakat',
      note: 'Enter today\'s nisab yourself; it changes with gold and silver prices. '
          'Rules differ between scholars, so check with a scholar you trust.',
      children: [
        _field(context, _assets, 'Cash, savings, gold, silver and trade goods', () => setState(() {})),
        _field(context, _debts, 'Debts due now', () => setState(() {})),
        _field(context, _nisab, 'Nisab amount', () => setState(() {})),
        _Result(lines),
      ],
    );
  }
}

// QR ------------------------------------------------------------------------------------

class QrMakeTool extends StatefulWidget {
  const QrMakeTool({super.key});
  @override
  State<QrMakeTool> createState() => _QrMakeToolState();
}

class _QrMakeToolState extends State<QrMakeTool> {
  final _text = TextEditingController();
  @override
  Widget build(BuildContext context) => _ToolPage(
        title: 'Make a QR code',
        note: 'The QR code is made on your phone. Nothing is uploaded.',
        children: [
          TextField(
            controller: _text,
            maxLines: 3,
            maxLength: 1000,
            decoration: InputDecoration(labelText: context.tr('Text or link'), border: const OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          if (_text.text.trim().isNotEmpty)
            Center(
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(16),
                child: QrImageView(
                  data: _text.text.trim(),
                  size: 240,
                  backgroundColor: Colors.white,
                  semanticsLabel: context.tr('QR code'),
                ),
              ),
            ),
        ],
      );
}

class QrScanTool extends StatefulWidget {
  const QrScanTool({super.key});
  @override
  State<QrScanTool> createState() => _QrScanToolState();
}

class _QrScanToolState extends State<QrScanTool> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  String? _value;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: ZAppBar(title: Text(context.tr('Scan a QR code'))),
        body: Column(children: [
          Expanded(
            child: MobileScanner(
              controller: _controller,
              errorBuilder: (c, e) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(c.tr('The camera is not available. Allow camera access in your phone settings to scan.'),
                      textAlign: TextAlign.center),
                ),
              ),
              onDetect: (capture) {
                final v = capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
                if (v != null && v != _value) setState(() => _value = v);
              },
            ),
          ),
          if (_value != null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SelectableText(_value!, maxLines: 6),
                  const SizedBox(height: 4),
                  Text(context.tr('Links are not opened automatically. Check it before you use it.'),
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: _value!));
                      if (context.mounted) showSnack(context, context.tr('Copied'));
                    },
                    icon: const Icon(Icons.copy),
                    label: Text(context.tr('Copy')),
                  ),
                ]),
              ),
            ),
        ]),
      );
}
