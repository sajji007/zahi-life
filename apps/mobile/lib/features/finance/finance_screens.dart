import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/runtime_text.dart';
import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/recurrence.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/live.dart';
import '../../shared/widgets.dart';
import 'finance_repository.dart';

/// Category names are stored in English and translated for display.
String categoryLabel(BuildContext context, String name) =>
    context.tr(name.isEmpty ? name : name[0].toUpperCase() + name.substring(1).replaceAll('_', ' '));

class FinanceOverview {
  FinanceOverview(this.balance, this.month, this.today, this.categories, this.budgets, this.series);
  final int balance;
  final PeriodSummary month;
  final PeriodSummary today;
  final List<CategoryTotal> categories;
  final List<BudgetStatus> budgets;
  final List<int> series;
}

/// The Money screen with the add-expense sheet opened once, for the home
/// screen widget's "+ Expense" button.
class FinanceAddOnOpen extends ConsumerStatefulWidget {
  const FinanceAddOnOpen({super.key});
  @override
  ConsumerState<FinanceAddOnOpen> createState() => _FinanceAddOnOpenState();
}

class _FinanceAddOnOpenState extends ConsumerState<FinanceAddOnOpen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showTransactionSheet(context, ref);
    });
  }

  @override
  Widget build(BuildContext context) => const FinanceScreen();
}

class FinanceScreen extends ConsumerWidget {
  const FinanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(financeRepoProvider);
    final db = ref.watch(databaseProvider);
    final f = ref.watch(fmtProvider);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Money')), actions: [
        if (ref.watch(flagsProvider).value?.bankSms ?? true)
          IconButton(
          tooltip: context.tr('Add from bank SMS'),
          icon: const Icon(Icons.sms_outlined),
          onPressed: () => context.push('/more/finance/sms'),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showTransactionSheet(context, ref),
        icon: const Icon(Icons.add),
        label: Text(context.tr('Add entry')),
      ),
      body: StreamWidget<FinanceOverview>(
        create: () => liveQuery(db, {db.transactions, db.budgets, db.financialAccounts}, () async {
          final now = DateTime.now();
          return FinanceOverview(
            await repo.totalBalance(),
            await repo.monthSummary(now),
            await repo.todaySummary(now),
            await repo.totalsByCategory(Dates.startOfMonth(now), Dates.startOfNextMonth(now)),
            await repo.budgetStatus(now),
            await repo.dailyExpenseSeries(7, now),
          );
        }),
        builder: (context, o) => ListView(padding: const EdgeInsets.only(bottom: 96), children: [
          SectionCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('Cash in hand (all accounts)'), style: Theme.of(context).textTheme.labelLarge),
              Text(f.money(o.balance), style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _stat(context, context.tr('This month in'), f.money(o.month.incomeMinor), Brand.green)),
                Expanded(child: _stat(context, context.tr('This month out'), f.money(o.month.expenseMinor), Brand.danger)),
              ]),
              const SizedBox(height: 8),
              Text(context.tr('Spent today: {amount}', {'amount': f.money(o.today.expenseMinor)})),
            ]),
          ),
          SectionCard(
            title: context.tr('Last 7 days spending'),
            child: BarChart(
              values: o.series,
              labels: [
                for (var i = 6; i >= 0; i--) '${DateTime.now().subtract(Duration(days: i)).day}',
              ],
              semanticsLabel: context.tr('Bar chart of daily spending for the last 7 days'),
            ),
          ),
          if (o.categories.isNotEmpty)
            SectionCard(
              title: context.tr('Where money went this month'),
              child: ShareBars(items: [
                for (final c in o.categories.take(6)) (categoryLabel(context, c.name), c.totalMinor, f.money(c.totalMinor)),
              ]),
            ),
          if (o.budgets.isNotEmpty)
            SectionCard(
              title: context.tr('Budgets'),
              child: Column(children: [
                for (final b in o.budgets) _BudgetBar(status: b),
              ]),
            ),
          SectionCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              _link(context, Icons.receipt_long_outlined, context.tr('All entries'), '/more/finance/transactions'),
              _link(context, Icons.pie_chart_outline, context.tr('Budgets'), '/more/finance/budgets'),
              _link(context, Icons.handshake_outlined, context.tr('Loans and udhaar'), '/more/finance/debts'),
              _link(context, Icons.savings_outlined, context.tr('Savings goals'), '/more/finance/goals'),
              _link(context, Icons.receipt_outlined, context.tr('Bills'), '/more/finance/bills'),
              _link(context, Icons.autorenew, context.tr('Subscriptions'), '/more/finance/subscriptions'),
              _link(context, Icons.account_balance_outlined, context.tr('Accounts'), '/more/finance/accounts'),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              context.tr('Zahi Life only keeps records. It does not move money, connect to banks or give financial advice.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ]),
      ),
    );
  }

  Widget _stat(BuildContext c, String label, String value, Color color) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: Theme.of(c).textTheme.labelMedium),
        Text(value, style: Theme.of(c).textTheme.titleMedium?.copyWith(color: color, fontWeight: FontWeight.w600)),
      ]);

  Widget _link(BuildContext c, IconData icon, String text, String route) => ListTile(
        leading: Icon(icon),
        title: Text(text),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => c.push(route),
      );
}

class _BudgetBar extends ConsumerWidget {
  const _BudgetBar({required this.status});
  final BudgetStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = ref.watch(fmtProvider);
    final ratio = status.spentMinor / status.budget.amountMinor;
    final color = ratio >= 1 ? Brand.danger : (ratio >= 0.8 ? Brand.warning : Brand.green);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(status.categoryName == 'overall' ? context.tr('All spending') : categoryLabel(context, status.categoryName))),
          Text('${f.money(status.spentMinor)} / ${f.money(status.budget.amountMinor)}'),
        ]),
        const SizedBox(height: 4),
        LinearProgressIndicator(value: ratio.clamp(0, 1).toDouble(), color: color, minHeight: 8),
      ]),
    );
  }
}

/// Add or edit an income/expense entry.
Future<void> showTransactionSheet(BuildContext context, WidgetRef ref, {TxnRow? existing, String kind = 'expense'}) =>
    showFormSheet(context, (c) => _TransactionForm(existing: existing, initialKind: existing?.kind ?? kind));

class _TransactionForm extends ConsumerStatefulWidget {
  const _TransactionForm({this.existing, required this.initialKind});
  final TxnRow? existing;
  final String initialKind;
  @override
  ConsumerState<_TransactionForm> createState() => _TransactionFormState();
}

class _TransactionFormState extends ConsumerState<_TransactionForm> {
  late String _kind = widget.initialKind;
  late final _amount = TextEditingController(
      text: widget.existing == null ? '' : _plain(Money.toMajor(widget.existing!.amountMinor, widget.existing!.currency)));
  late final _note = TextEditingController(text: widget.existing?.note ?? '');
  late String? _category = widget.existing?.categoryId;
  late String _account = widget.existing?.accountId ?? 'acc_cash';
  late DateTime _date = widget.existing?.occurredAt ?? DateTime.now();
  late bool _charity = widget.existing?.isCharity ?? false;
  List<TxnCategoryRow> _cats = [];
  bool _busy = false;

  static String _plain(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  void initState() {
    super.initState();
    _loadCats();
  }

  Future<void> _loadCats() async {
    final cats = await ref.read(financeRepoProvider).categories(_kind);
    if (!mounted) return;
    setState(() {
      _cats = cats;
      if (!cats.any((c) => c.id == _category)) _category = cats.isEmpty ? null : cats.first.id;
    });
  }

  Future<void> _save() async {
    final currency = widget.existing?.currency ?? ref.read(settingsProvider).currency;
    final minor = Money.parse(_amount.text, currency);
    if (minor == null || minor <= 0) {
      showSnack(context, context.tr('Enter an amount greater than zero.'));
      return;
    }
    setState(() => _busy = true);
    final repo = ref.read(financeRepoProvider);
    try {
      if (widget.existing == null) {
        await repo.addTransaction(
          kind: _kind,
          amountMinor: minor,
          currency: currency,
          accountId: _account,
          categoryId: _category,
          occurredAt: _date,
          note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          isCharity: _charity,
        );
      } else {
        await repo.updateTransaction(widget.existing!.copyWith(
          kind: _kind,
          amountMinor: minor,
          accountId: _account,
          categoryId: Value(_category),
          occurredAt: _date,
          note: Value(_note.text.trim().isEmpty ? null : _note.text.trim()),
          isCharity: _charity,
        ));
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = ref.watch(fmtProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.existing == null ? context.tr('New entry') : context.tr('Edit entry'), style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      SegmentedButton<String>(
        segments: [
          ButtonSegment(value: 'expense', label: Text(context.tr('Expense')), icon: const Icon(Icons.arrow_upward)),
          ButtonSegment(value: 'income', label: Text(context.tr('Income')), icon: const Icon(Icons.arrow_downward)),
        ],
        selected: {_kind},
        onSelectionChanged: (s) {
          setState(() => _kind = s.first);
          _loadCats();
        },
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _amount,
        autofocus: widget.existing == null,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: context.tr('Amount'), suffixText: widget.existing?.currency ?? ref.read(settingsProvider).currency),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        isExpanded: true,
        key: ValueKey('cat$_kind${_cats.length}'),
        initialValue: _category,
        decoration: InputDecoration(labelText: context.tr('Category')),
        items: [for (final c in _cats) DropdownMenuItem(value: c.id, child: Text(categoryLabel(context, c.name)))],
        onChanged: (v) => setState(() => _category = v),
      ),
      const SizedBox(height: 12),
      StreamWidget<List<AccountRow>>(
        create: () => ref.read(financeRepoProvider).watchAccounts(),
        builder: (c, accounts) => DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: accounts.any((a) => a.id == _account) ? _account : null,
          decoration: InputDecoration(labelText: context.tr('Account')),
          items: [for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(context.tr(a.name)))],
          onChanged: (v) => setState(() => _account = v ?? 'acc_cash'),
        ),
      ),
      const SizedBox(height: 12),
      TextField(controller: _note, decoration: InputDecoration(labelText: context.tr('Note (optional)'))),
      const SizedBox(height: 8),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event),
        title: Text(f.date(_date)),
        trailing: TextButton(
          onPressed: () async {
            final d = await pickDateTime(context, initial: _date, withTime: false);
            if (d != null) setState(() => _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute));
          },
          child: Text(context.tr('Change date')),
        ),
      ),
      if (_kind == 'expense')
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _charity,
          onChanged: (v) => setState(() => _charity = v),
          title: Text(context.tr('Charity / sadqa')),
          subtitle: Text(context.tr('Optional. Helps you see charity totals separately.')),
        ),
      const SizedBox(height: 12),
      FilledButton(onPressed: _busy ? null : _save, child: Text(context.tr('Save'))),
    ]);
  }
}

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});
  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepoProvider);
    final f = ref.watch(fmtProvider);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('All entries'))),
      floatingActionButton: FloatingActionButton(
          onPressed: () => showTransactionSheet(context, ref), tooltip: context.tr('Add entry'), child: const Icon(Icons.add)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: context.tr('Search notes')),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: FutureWidget<Map<String, String>>(
            create: () async => {for (final k in ['expense', 'income']) for (final c in await repo.categories(k)) c.id: c.name},
            builder: (context, cats) => StreamWidget<List<TxnRow>>(
              keys: [_query],
              create: () => repo.watchTransactions(query: _query, limit: 500),
              builder: (context, rows) {
                if (rows.isEmpty) {
                  return EmptyState(
                      icon: Icons.receipt_long_outlined,
                      text: context.tr('No entries yet.'),
                      actionLabel: context.tr('Add entry'),
                      onAction: () => showTransactionSheet(context, ref));
                }
                final items = <Widget>[];
                DateTime? day;
                for (final t in rows) {
                  if (day == null || !Dates.sameDay(day, t.occurredAt)) {
                    day = t.occurredAt;
                    items.add(Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                      child: Text(f.weekdayDate(day), style: Theme.of(context).textTheme.labelLarge),
                    ));
                  }
                  final expense = t.kind == 'expense';
                  items.add(Dismissible(
                    key: ValueKey(t.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                        color: Brand.danger, alignment: AlignmentDirectional.centerEnd, padding: const EdgeInsets.all(16),
                        child: const Icon(Icons.delete, color: Colors.white)),
                    onDismissed: (_) async {
                      await repo.deleteTransaction(t.id);
                      if (context.mounted) {
                        showSnack(context, context.tr('Entry deleted'),
                            actionLabel: context.tr('Undo'), onAction: () => repo.restoreTransaction(t.id));
                      }
                    },
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: (expense ? Brand.danger : Brand.green).withValues(alpha: 0.12),
                        child: Icon(expense ? Icons.arrow_upward : Icons.arrow_downward, color: expense ? Brand.danger : Brand.green),
                      ),
                      title: Text(categoryLabel(context, cats[t.categoryId] ?? '')),
                      subtitle: t.note == null ? null : Text(t.note!, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: Text('${expense ? '-' : '+'}${f.money(t.amountMinor, t.currency)}',
                          style: TextStyle(color: expense ? Brand.danger : Brand.green, fontWeight: FontWeight.w600)),
                      onTap: () => showTransactionSheet(context, ref, existing: t),
                    ),
                  ));
                }
                return ListView(padding: const EdgeInsets.only(bottom: 96), children: items);
              },
            ),
          ),
        ),
      ]),
    );
  }
}

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(financeRepoProvider);
    final db = ref.watch(databaseProvider);
    final now = DateTime.now();
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Budgets'))),
      floatingActionButton: FloatingActionButton(
        tooltip: context.tr('Set budget'),
        onPressed: () => showFormSheet(context, (c) => _BudgetForm(month: now)),
        child: const Icon(Icons.add),
      ),
      body: StreamWidget<List<BudgetStatus>>(
        create: () => liveQuery(db, {db.budgets, db.transactions}, () => repo.budgetStatus(now)),
        builder: (context, list) => list.isEmpty
            ? EmptyState(
                icon: Icons.pie_chart_outline,
                text: context.tr('Set a monthly limit for all spending or for one category.'),
                actionLabel: context.tr('Set budget'),
                onAction: () => showFormSheet(context, (c) => _BudgetForm(month: now)))
            : ListView(padding: const EdgeInsets.all(16), children: [
                Text(ref.watch(fmtProvider).month(now), style: Theme.of(context).textTheme.titleMedium),
                for (final b in list) _BudgetBar(status: b),
              ]),
      ),
    );
  }
}

class _BudgetForm extends ConsumerStatefulWidget {
  const _BudgetForm({required this.month});
  final DateTime month;
  @override
  ConsumerState<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends ConsumerState<_BudgetForm> {
  String? _category;
  final _amount = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(financeRepoProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('Set budget'), style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      FutureWidget<List<TxnCategoryRow>>(
        create: () => repo.categories('expense'),
        builder: (c, cats) => DropdownButtonFormField<String?>(
          isExpanded: true,
          initialValue: _category,
          decoration: InputDecoration(labelText: context.tr('Category')),
          items: [
            DropdownMenuItem(value: null, child: Text(context.tr('All spending'))),
            for (final cat in cats) DropdownMenuItem(value: cat.id, child: Text(categoryLabel(context, cat.name))),
          ],
          onChanged: (v) => setState(() => _category = v),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _amount,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: context.tr('Monthly limit')),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () async {
          final minor = Money.parse(_amount.text, ref.read(settingsProvider).currency);
          if (minor == null || minor <= 0) {
            showSnack(context, context.tr('Enter an amount greater than zero.'));
            return;
          }
          await repo.setBudget(categoryId: _category, month: Dates.ym(widget.month), amountMinor: minor);
          if (context.mounted) Navigator.pop(context);
        },
        child: Text(context.tr('Save')),
      ),
    ]);
  }
}

class DebtsScreen extends ConsumerWidget {
  const DebtsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(financeRepoProvider);
    final db = ref.watch(databaseProvider);
    final f = ref.watch(fmtProvider);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Loans and udhaar'))),
      floatingActionButton: FloatingActionButton(
          tooltip: context.tr('Add record'), onPressed: () => showFormSheet(context, (c) => const _DebtForm()), child: const Icon(Icons.add)),
      body: StreamWidget<List<(DebtRow, int)>>(
        create: () => liveQuery(db, {db.debts, db.installments}, () async {
          final list = await (db.select(db.debts)..where((d) => d.deletedAt.isNull())).get();
          return [for (final d in list) (d, await repo.debtPaidMinor(d.id))];
        }),
        builder: (context, list) {
          if (list.isEmpty) {
            return EmptyState(
                icon: Icons.handshake_outlined,
                text: context.tr('Keep track of money you lent or borrowed.'),
                actionLabel: context.tr('Add record'),
                onAction: () => showFormSheet(context, (c) => const _DebtForm()));
          }
          final receivable = list.where((e) => e.$1.direction == 'receivable' && e.$1.status == 'open').fold<int>(0, (s, e) => s + e.$1.amountMinor - e.$2);
          final payable = list.where((e) => e.$1.direction == 'payable' && e.$1.status == 'open').fold<int>(0, (s, e) => s + e.$1.amountMinor - e.$2);
          return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            SectionCard(
              child: Row(children: [
                Expanded(child: ListTile(title: Text(context.tr('Others owe you')), subtitle: Text(f.money(receivable), style: const TextStyle(color: Brand.green)))),
                Expanded(child: ListTile(title: Text(context.tr('You owe')), subtitle: Text(f.money(payable), style: const TextStyle(color: Brand.danger)))),
              ]),
            ),
            for (final (d, paid) in list)
              SectionCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text(d.personName, style: Theme.of(context).textTheme.titleMedium)),
                    Chip(label: Text(d.direction == 'receivable' ? context.tr('Owes you') : context.tr('You owe'))),
                  ]),
                  Text('${f.money(paid, d.currency)} / ${f.money(d.amountMinor, d.currency)}'),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: (paid / d.amountMinor).clamp(0, 1).toDouble()),
                  if (d.dueAt != null) Text(context.tr('Due {date}', {'date': f.date(d.dueAt!)})),
                  Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
                    if (d.status == 'open' && d.direction == 'receivable')
                      TextButton.icon(
                        icon: const Icon(Icons.send_outlined, size: 18),
                        label: Text(context.tr('Send reminder')),
                        onPressed: () => SharePlus.instance.share(ShareParams(
                            text: context.tr('Assalam-o-Alaikum {name}, a small reminder that {amount} is still due. Thank you.',
                                {'name': d.personName, 'amount': f.money(d.amountMinor - paid, d.currency)}))),
                      ),
                    TextButton(
                      onPressed: () async {
                        if (await confirmDialog(context, title: context.tr('Delete this record?'), danger: true, confirm: context.tr('Delete'))) {
                          await repo.deleteDebt(d.id);
                        }
                      },
                      child: Text(context.tr('Delete')),
                    ),
                    if (d.status == 'open')
                      FilledButton.tonal(
                        onPressed: () => _installment(context, ref, d, d.amountMinor - paid),
                        child: Text(context.tr('Add payment')),
                      )
                    else
                      Chip(avatar: const Icon(Icons.check, size: 18), label: Text(context.tr('Settled'))),
                  ]),
                ]),
              ),
          ]);
        },
      ),
    );
  }

  Future<void> _installment(BuildContext context, WidgetRef ref, DebtRow d, int remaining) async {
    final ctrl = TextEditingController();
    final f = ref.read(fmtProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.tr('Add payment')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: c.tr('Amount'), helperText: c.tr('Remaining: {amount}', {'amount': f.money(remaining, d.currency)})),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.tr('Save'))),
        ],
      ),
    );
    if (ok != true) return;
    final minor = Money.parse(ctrl.text, d.currency);
    if (minor == null || minor <= 0) {
      if (context.mounted) showSnack(context, context.tr('Enter an amount greater than zero.'));
      return;
    }
    try {
      await ref.read(financeRepoProvider).addInstallment(d.id, minor);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}

class _DebtForm extends ConsumerStatefulWidget {
  const _DebtForm();
  @override
  ConsumerState<_DebtForm> createState() => _DebtFormState();
}

class _DebtFormState extends ConsumerState<_DebtForm> {
  String _direction = 'receivable';
  final _person = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime? _due;

  @override
  Widget build(BuildContext context) {
    final f = ref.watch(fmtProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('Add record'), style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      SegmentedButton<String>(
        segments: [
          ButtonSegment(value: 'receivable', label: Text(context.tr('They owe me'))),
          ButtonSegment(value: 'payable', label: Text(context.tr('I owe them'))),
        ],
        selected: {_direction},
        onSelectionChanged: (s) => setState(() => _direction = s.first),
      ),
      const SizedBox(height: 12),
      TextField(controller: _person, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: context.tr('Person'))),
      const SizedBox(height: 12),
      TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: context.tr('Amount'))),
      const SizedBox(height: 12),
      TextField(controller: _note, decoration: InputDecoration(labelText: context.tr('Note (optional)'))),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(_due == null ? context.tr('No due date') : context.tr('Due {date}', {'date': f.date(_due!)})),
        trailing: TextButton(
          onPressed: () async {
            final d = await pickDateTime(context, withTime: false);
            if (d != null) setState(() => _due = d);
          },
          child: Text(context.tr('Set due date')),
        ),
      ),
      FilledButton(
        onPressed: () async {
          final cur = ref.read(settingsProvider).currency;
          final minor = Money.parse(_amount.text, cur);
          if (_person.text.trim().isEmpty || minor == null || minor <= 0) {
            showSnack(context, context.tr('Enter a name and an amount.'));
            return;
          }
          await ref.read(financeRepoProvider).addDebt(
              person: _person.text, direction: _direction, amountMinor: minor, currency: cur, dueAt: _due,
              note: _note.text.trim().isEmpty ? null : _note.text.trim());
          if (context.mounted) Navigator.pop(context);
        },
        child: Text(context.tr('Save')),
      ),
    ]);
  }
}

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(financeRepoProvider);
    final f = ref.watch(fmtProvider);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Savings goals'))),
      floatingActionButton: FloatingActionButton(tooltip: context.tr('New goal'), onPressed: () => _add(context, ref), child: const Icon(Icons.add)),
      body: StreamWidget<List<SavingsGoalRow>>(
        create: repo.watchSavingsGoals,
        builder: (context, goals) => goals.isEmpty
            ? EmptyState(icon: Icons.savings_outlined, text: context.tr('Save towards something that matters to you.'), actionLabel: context.tr('New goal'), onAction: () => _add(context, ref))
            : ListView(padding: const EdgeInsets.only(bottom: 96), children: [
                for (final g in goals)
                  SectionCard(
                    title: g.name,
                    action: g.status == 'reached' ? const Icon(Icons.emoji_events, color: Brand.green) : null,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('${f.money(g.savedMinor)} / ${f.money(g.targetMinor)}'),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(value: (g.savedMinor / g.targetMinor).clamp(0, 1).toDouble(), minHeight: 8),
                      if (g.targetDate != null) Text(context.tr('Target date: {date}', {'date': f.date(g.targetDate!)})),
                      Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
                        TextButton(
                            onPressed: () async {
                              if (await confirmDialog(context, title: context.tr('Delete this goal?'), danger: true, confirm: context.tr('Delete'))) {
                                await repo.deleteSavingsGoal(g.id);
                              }
                            },
                            child: Text(context.tr('Delete'))),
                        FilledButton.tonal(onPressed: () => _contribute(context, ref, g), child: Text(context.tr('Add money'))),
                      ]),
                    ]),
                  ),
              ]),
      ),
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController(), amount = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.tr('New goal')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: InputDecoration(labelText: c.tr('Goal name'))),
          TextField(controller: amount, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: c.tr('Target amount'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.tr('Save'))),
        ],
      ),
    );
    if (ok != true) return;
    final minor = Money.parse(amount.text, ref.read(settingsProvider).currency);
    try {
      await ref.read(financeRepoProvider).addSavingsGoal(name.text, minor ?? 0);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _contribute(BuildContext context, WidgetRef ref, SavingsGoalRow g) async {
    final amount = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.tr('Add money')),
        content: TextField(controller: amount, autofocus: true, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: c.tr('Amount'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.tr('Save'))),
        ],
      ),
    );
    if (ok != true) return;
    final minor = Money.parse(amount.text, ref.read(settingsProvider).currency);
    if (minor == null || minor <= 0) {
      if (context.mounted) showSnack(context, context.tr('Enter an amount greater than zero.'));
      return;
    }
    await ref.read(financeRepoProvider).contributeToGoal(g.id, minor);
  }
}

class BillsScreen extends ConsumerWidget {
  const BillsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(financeRepoProvider);
    final f = ref.watch(fmtProvider);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Bills'))),
      floatingActionButton: FloatingActionButton(
          tooltip: context.tr('Add bill'), onPressed: () => showFormSheet(context, (c) => const BillForm()), child: const Icon(Icons.add)),
      body: StreamWidget<List<BillRow>>(
        create: () => repo.watchBills(),
        builder: (context, bills) => bills.isEmpty
            ? EmptyState(
                icon: Icons.receipt_outlined,
                text: context.tr('Add electricity, gas, internet, school fee or any other bill. You get a reminder before it is due.'),
                actionLabel: context.tr('Add bill'),
                onAction: () => showFormSheet(context, (c) => const BillForm()))
            : ListView(padding: const EdgeInsets.only(bottom: 96), children: [
                for (final b in bills)
                  ListTile(
                    leading: Icon(b.status == 'paid' ? Icons.check_circle : Icons.receipt_outlined,
                        color: b.status == 'paid' ? Brand.green : (b.dueAt.isBefore(Dates.startOfDay(DateTime.now())) ? Brand.danger : null)),
                    title: Text(b.name),
                    subtitle: Text(b.status == 'paid'
                        ? context.tr('Paid')
                        : '${context.tr('Due {date}', {'date': f.date(b.dueAt)})} · ${describeRecurrence(RecurrenceRule.decode(b.recurrence), context.tr)}'),
                    trailing: b.status == 'paid'
                        ? Text(f.money(b.amountMinor, b.currency))
                        : FilledButton.tonal(
                            onPressed: () async {
                              final ok = await confirmDialog(context,
                                  title: context.tr('Mark as paid?'),
                                  body: context.tr('This adds an expense of {amount} to your records.', {'amount': f.money(b.amountMinor, b.currency)}));
                              if (!ok) return;
                              try {
                                await repo.payBill(b.id);
                                await syncRemindersFromWidget(ref);
                              } catch (e) {
                                if (context.mounted) showError(context, e);
                              }
                            },
                            child: Text(context.tr('Paid'))),
                    onLongPress: () async {
                      if (await confirmDialog(context, title: context.tr('Delete this bill?'), danger: true, confirm: context.tr('Delete'))) {
                        await repo.deleteBill(b.id);
                        if (b.reminderId != null) await ref.read(reminderRepoProvider).softDelete(b.reminderId!);
                        await syncRemindersFromWidget(ref);
                      }
                    },
                  ),
              ]),
      ),
    );
  }
}

Future<void> syncRemindersFromWidget(WidgetRef ref) async {
  try {
    await ref.read(reminderSchedulerProvider).sync();
  } catch (_) {}
}

class BillForm extends ConsumerStatefulWidget {
  const BillForm({super.key});
  @override
  ConsumerState<BillForm> createState() => _BillFormState();
}

class _BillFormState extends ConsumerState<BillForm> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  DateTime _due = DateTime.now().add(const Duration(days: 7));
  bool _monthly = true;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final f = ref.watch(fmtProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('Add bill'), style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      TextField(controller: _name, decoration: InputDecoration(labelText: context.tr('Bill name (e.g. Electricity)'))),
      const SizedBox(height: 12),
      TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: context.tr('Amount'))),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(context.tr('Due {date}', {'date': f.date(_due)})),
        trailing: TextButton(
            onPressed: () async {
              final d = await pickDateTime(context, initial: _due, withTime: false, first: DateTime.now().subtract(const Duration(days: 60)));
              if (d != null) setState(() => _due = d);
            },
            child: Text(context.tr('Change date'))),
      ),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: _monthly, onChanged: (v) => setState(() => _monthly = v), title: Text(context.tr('Repeats every month'))),
      Text(context.tr('You will get a reminder one day before and on the due date.'), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: _busy
            ? null
            : () async {
                final cur = ref.read(settingsProvider).currency;
                final minor = Money.parse(_amount.text, cur);
                if (_name.text.trim().isEmpty || minor == null || minor <= 0) {
                  showSnack(context, context.tr('Enter a name and an amount.'));
                  return;
                }
                setState(() => _busy = true);
                final rule = _monthly ? RecurrenceRule.monthly : RecurrenceRule.once;
                final reminders = ref.read(reminderRepoProvider);
                final dueAt = DateTime(_due.year, _due.month, _due.day, 9);
                final rid = await reminders.create(
                    title: _name.text.trim(), startAt: dueAt, kind: 'bill', recurrence: rule, alertOffsets: const [0, 24 * 60]);
                final id = await ref.read(financeRepoProvider).addBill(
                    name: _name.text, amountMinor: minor, currency: cur, dueAt: dueAt, recurrence: rule, reminderId: rid);
                final r = await reminders.byId(rid);
                if (r != null) await reminders.update(r.copyWith(linkedEntity: const Value('bill'), linkedId: Value(id)));
                await ref.read(notificationServiceProvider).requestPermission();
                await syncRemindersFromWidget(ref);
                if (context.mounted) Navigator.pop(context);
              },
        child: Text(context.tr('Save')),
      ),
    ]);
  }
}

class SubscriptionsScreen extends ConsumerWidget {
  const SubscriptionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(financeRepoProvider);
    final db = ref.watch(databaseProvider);
    final f = ref.watch(fmtProvider);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Subscriptions'))),
      floatingActionButton: FloatingActionButton(tooltip: context.tr('Add subscription'), onPressed: () => _add(context, ref), child: const Icon(Icons.add)),
      body: StreamWidget<(List<SubscriptionRow>, int)>(
        create: () => liveQuery(db, {db.subscriptions}, () async => (await db.select(db.subscriptions).get(), await repo.monthlySubscriptionCost())),
        builder: (context, data) => data.$1.isEmpty
            ? EmptyState(icon: Icons.autorenew, text: context.tr('Track mobile packages, streaming and other repeating payments.'), actionLabel: context.tr('Add subscription'), onAction: () => _add(context, ref))
            : ListView(padding: const EdgeInsets.only(bottom: 96), children: [
                SectionCard(child: Text(context.tr('About {amount} per month', {'amount': f.money(data.$2)}), style: Theme.of(context).textTheme.titleMedium)),
                for (final s in data.$1)
                  SwitchListTile(
                    value: s.active,
                    secondary: IconButton(
                      tooltip: context.tr('Delete'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (await confirmDialog(context,
                            title: context.tr('Delete {name}?', {'name': s.name}), danger: true, confirm: context.tr('Delete'))) {
                          await repo.deleteSubscription(s.id);
                        }
                      },
                    ),
                    title: Text(s.name),
                    subtitle: Text('${f.money(s.amountMinor, s.currency)} · ${context.tr(s.billingCycle[0].toUpperCase() + s.billingCycle.substring(1))}'),
                    onChanged: (v) => (db.update(db.subscriptions)..where((x) => x.id.equals(s.id)))
                        .write(SubscriptionsCompanion(active: Value(v), updatedAt: Value(DateTime.now()))),
                  ),
              ]),
      ),
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController(), amount = TextEditingController();
    var cycle = 'monthly';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(c.tr('Add subscription')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: InputDecoration(labelText: c.tr('Name'))),
            TextField(controller: amount, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: c.tr('Amount'))),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: cycle,
              items: [
                for (final k in ['weekly', 'monthly', 'yearly']) DropdownMenuItem(value: k, child: Text(c.tr(k[0].toUpperCase() + k.substring(1)))),
              ],
              onChanged: (v) => set(() => cycle = v!),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.tr('Save'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final cur = ref.read(settingsProvider).currency;
    final minor = Money.parse(amount.text, cur);
    if (name.text.trim().isEmpty || minor == null || minor <= 0) {
      if (context.mounted) showSnack(context, context.tr('Enter a name and an amount.'));
      return;
    }
    await ref.read(financeRepoProvider).addSubscription(name.text.trim(), minor, cur, cycle, null);
  }
}

class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(financeRepoProvider);
    final db = ref.watch(databaseProvider);
    final f = ref.watch(fmtProvider);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Accounts'))),
      floatingActionButton: FloatingActionButton(tooltip: context.tr('Add account'), onPressed: () => _add(context, ref), child: const Icon(Icons.add)),
      body: StreamWidget<(List<AccountRow>, Map<String, int>)>(
        create: () => liveQuery(db, {db.financialAccounts, db.transactions}, () async => (await repo.watchAccounts().first, await repo.accountBalances())),
        builder: (context, data) => ListView(padding: const EdgeInsets.only(bottom: 96), children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(context.tr('Accounts are labels for where your money is kept (cash, bank, wallet). The app never connects to them.')),
          ),
          for (final a in data.$1)
            ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined),
              trailing: Text(f.money(data.$2[a.id] ?? a.openingBalanceMinor, a.currency),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700, color: (data.$2[a.id] ?? 0) < 0 ? Brand.danger : Brand.green)),
              title: Text(context.tr(a.name)),
              subtitle: Text(context.tr('Opening balance: {amount}', {'amount': f.money(a.openingBalanceMinor, a.currency)})),
            ),
        ]),
      ),
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController(), opening = TextEditingController();
    var kind = 'bank';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(c.tr('Add account')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: InputDecoration(labelText: c.tr('Name (e.g. Meezan, JazzCash)'))),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: kind,
              items: [
                for (final k in ['cash', 'bank', 'wallet', 'card', 'other']) DropdownMenuItem(value: k, child: Text(c.tr(k[0].toUpperCase() + k.substring(1)))),
              ],
              onChanged: (v) => set(() => kind = v!),
            ),
            TextField(controller: opening, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: c.tr('Opening balance (optional)'))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.tr('Save'))),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final cur = ref.read(settingsProvider).currency;
    await ref.read(financeRepoProvider).addAccount(name: name.text.trim(), kind: kind, currency: cur, openingMinor: Money.parse(opening.text, cur) ?? 0);
  }
}
