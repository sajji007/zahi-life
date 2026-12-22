import 'package:drift/drift.dart';

import '../../core/dates.dart';
import '../../core/ids.dart';
import '../../core/recurrence.dart';
import '../../database/app_database.dart';

class CategoryTotal {
  CategoryTotal(this.categoryId, this.name, this.totalMinor);
  final String? categoryId;
  final String name;
  final int totalMinor;
}

class PeriodSummary {
  PeriodSummary(this.incomeMinor, this.expenseMinor);
  final int incomeMinor;
  final int expenseMinor;
  int get netMinor => incomeMinor - expenseMinor;
}

class BudgetStatus {
  BudgetStatus(this.budget, this.categoryName, this.spentMinor);
  final BudgetRow budget;
  final String categoryName;
  final int spentMinor;
  double get ratio => budget.amountMinor == 0 ? 0 : spentMinor / budget.amountMinor;
  bool get over => spentMinor > budget.amountMinor;
}

class DuplicateEntryException implements Exception {
  const DuplicateEntryException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Personal record keeping only: no banking, lending or payments.
class FinanceRepository {
  FinanceRepository(this.db);
  final AppDatabase db;

  // ---- accounts & categories ---------------------------------------------
  Stream<List<AccountRow>> watchAccounts() =>
      (db.select(db.financialAccounts)..where((a) => a.isArchived.equals(false))).watch();

  Future<List<TxnCategoryRow>> categories(String kind) => (db.select(db.transactionCategories)
        ..where((c) => c.kind.equals(kind) & c.isArchived.equals(false))
        ..orderBy([(c) => OrderingTerm.asc(c.name)]))
      .get();

  Future<String> addAccount({required String name, required String kind, required String currency, int openingMinor = 0}) async {
    final id = newId();
    final now = DateTime.now();
    await db.into(db.financialAccounts).insert(FinancialAccountsCompanion.insert(
        id: id, name: name.trim(), kind: Value(kind), currency: currency, openingBalanceMinor: Value(openingMinor),
        createdAt: now, updatedAt: now));
    return id;
  }

  Future<String> addCategory(String name, String kind) async {
    final clean = name.trim().toLowerCase();
    if (clean.isEmpty) throw ArgumentError('name');
    final existing = await (db.select(db.transactionCategories)
          ..where((c) => c.name.equals(clean) & c.kind.equals(kind)))
        .getSingleOrNull();
    if (existing != null) return existing.id;
    final id = newId();
    final now = DateTime.now();
    await db.into(db.transactionCategories).insert(TransactionCategoriesCompanion.insert(
        id: id, name: clean, kind: kind, createdAt: now, updatedAt: now));
    return id;
  }

  Future<String?> categoryIdByName(String? name, String kind) async {
    if (name == null) return null;
    final row = await (db.select(db.transactionCategories)
          ..where((c) => c.name.equals(name) & c.kind.equals(kind)))
        .getSingleOrNull();
    return row?.id;
  }

  // ---- transactions -------------------------------------------------------
  Future<String> addTransaction({
    required String kind,
    required int amountMinor,
    required String currency,
    String accountId = 'acc_cash',
    String? categoryId,
    DateTime? occurredAt,
    String? note,
    String? payee,
    String source = 'manual',
    String? sourceRef,
    bool isCharity = false,
  }) async {
    if (amountMinor <= 0) throw ArgumentError.value(amountMinor, 'amountMinor', 'must be positive');
    if (kind != 'expense' && kind != 'income') throw ArgumentError.value(kind, 'kind');
    if (sourceRef != null && await existsSource(source, sourceRef)) {
      throw DuplicateEntryException('Already recorded ($source)');
    }
    final id = newId();
    final now = DateTime.now();
    await db.into(db.transactions).insert(TransactionsCompanion.insert(
          id: id,
          accountId: accountId,
          categoryId: Value(categoryId),
          kind: kind,
          amountMinor: amountMinor,
          currency: currency,
          occurredAt: occurredAt ?? now,
          note: Value(note?.trim().isEmpty ?? true ? null : note!.trim()),
          payee: Value(payee),
          source: Value(source),
          sourceRef: Value(sourceRef),
          isCharity: Value(isCharity || categoryId == 'cat_charity'),
          createdAt: now,
          updatedAt: now,
        ));
    return id;
  }

  Future<bool> existsSource(String source, String sourceRef) async {
    final row = await (db.select(db.transactions)
          ..where((t) => t.source.equals(source) & t.sourceRef.equals(sourceRef) & t.deletedAt.isNull()))
        .getSingleOrNull();
    return row != null;
  }

  Future<void> updateTransaction(TxnRow row) =>
      db.update(db.transactions).replace(row.copyWith(updatedAt: DateTime.now()));

  /// Soft delete so undo and reports stay consistent.
  Future<void> deleteTransaction(String id) => (db.update(db.transactions)..where((t) => t.id.equals(id)))
      .write(TransactionsCompanion(deletedAt: Value(DateTime.now()), updatedAt: Value(DateTime.now())));

  Future<void> restoreTransaction(String id) =>
      (db.update(db.transactions)..where((t) => t.id.equals(id))).write(const TransactionsCompanion(deletedAt: Value(null)));

  Stream<List<TxnRow>> watchTransactions({DateTime? from, DateTime? to, String? query, int limit = 200}) {
    final q = db.select(db.transactions)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)])
      ..limit(limit);
    if (from != null) q.where((t) => t.occurredAt.isBiggerOrEqualValue(from));
    if (to != null) q.where((t) => t.occurredAt.isSmallerThanValue(to));
    if (query != null && query.trim().isNotEmpty) {
      final like = '%${query.trim()}%';
      q.where((t) => t.note.like(like) | t.payee.like(like));
    }
    return q.watch();
  }

  Future<PeriodSummary> summary(DateTime from, DateTime to) async {
    final rows = await db.customSelect(
      'SELECT kind, COALESCE(SUM(amount_minor),0) AS total FROM transactions '
      'WHERE deleted_at IS NULL AND occurred_at >= ? AND occurred_at < ? GROUP BY kind',
      variables: [Variable.withDateTime(from), Variable.withDateTime(to)],
      readsFrom: {db.transactions},
    ).get();
    var inc = 0, exp = 0;
    for (final r in rows) {
      if (r.read<String>('kind') == 'income') inc = r.read<int>('total');
      if (r.read<String>('kind') == 'expense') exp = r.read<int>('total');
    }
    return PeriodSummary(inc, exp);
  }

  Future<PeriodSummary> todaySummary([DateTime? now]) {
    final d = now ?? DateTime.now();
    return summary(Dates.startOfDay(d), Dates.startOfDay(d).add(const Duration(days: 1)));
  }

  Future<PeriodSummary> monthSummary([DateTime? now]) {
    final d = now ?? DateTime.now();
    return summary(Dates.startOfMonth(d), Dates.startOfNextMonth(d));
  }

  /// Opening balances + income − expense across all non-archived accounts.
  Future<int> totalBalance() async {
    final r = await db.customSelect(
      "SELECT (SELECT COALESCE(SUM(opening_balance_minor),0) FROM financial_accounts WHERE is_archived = 0) + "
      "(SELECT COALESCE(SUM(CASE WHEN kind='income' THEN amount_minor ELSE -amount_minor END),0) "
      " FROM transactions WHERE deleted_at IS NULL) AS bal",
      readsFrom: {db.transactions, db.financialAccounts},
    ).getSingle();
    return r.read<int>('bal');
  }

  /// Money in each account: opening balance + income - expense.
  Future<Map<String, int>> accountBalances() async {
    final rows = await db.customSelect(
      "SELECT a.id AS id, a.opening_balance_minor + COALESCE(SUM(CASE WHEN t.kind='income' THEN t.amount_minor ELSE -t.amount_minor END),0) AS bal "
      'FROM financial_accounts a LEFT JOIN transactions t ON t.account_id = a.id AND t.deleted_at IS NULL GROUP BY a.id',
      readsFrom: {db.transactions, db.financialAccounts},
    ).get();
    return {for (final r in rows) r.read<String>('id'): r.read<int>('bal')};
  }

  Future<List<CategoryTotal>> totalsByCategory(DateTime from, DateTime to, {String kind = 'expense'}) async {
    final rows = await db.customSelect(
      'SELECT t.category_id AS cid, COALESCE(c.name, ?) AS name, SUM(t.amount_minor) AS total '
      'FROM transactions t LEFT JOIN transaction_categories c ON c.id = t.category_id '
      'WHERE t.deleted_at IS NULL AND t.kind = ? AND t.occurred_at >= ? AND t.occurred_at < ? '
      'GROUP BY t.category_id ORDER BY total DESC',
      variables: [
        Variable.withString(kind == 'expense' ? 'other_expense' : 'other_income'),
        Variable.withString(kind),
        Variable.withDateTime(from),
        Variable.withDateTime(to),
      ],
      readsFrom: {db.transactions, db.transactionCategories},
    ).get();
    return rows.map((r) => CategoryTotal(r.readNullable<String>('cid'), r.read<String>('name'), r.read<int>('total'))).toList();
  }

  /// Daily expense totals for the last [days] days (oldest first).
  Future<List<int>> dailyExpenseSeries(int days, [DateTime? now]) async {
    final end = Dates.startOfDay(now ?? DateTime.now()).add(const Duration(days: 1));
    final start = end.subtract(Duration(days: days));
    final txns = await (db.select(db.transactions)
          ..where((t) =>
              t.deletedAt.isNull() & t.kind.equals('expense') & t.occurredAt.isBiggerOrEqualValue(start) &
              t.occurredAt.isSmallerThanValue(end)))
        .get();
    final out = List<int>.filled(days, 0);
    for (final t in txns) {
      final idx = Dates.startOfDay(t.occurredAt).difference(start).inDays;
      if (idx >= 0 && idx < days) out[idx] += t.amountMinor;
    }
    return out;
  }

  // ---- budgets ------------------------------------------------------------
  Future<void> setBudget({String? categoryId, required String month, required int amountMinor}) async {
    final now = DateTime.now();
    final existing = await (db.select(db.budgets)
          ..where((b) => (categoryId == null ? b.categoryId.isNull() : b.categoryId.equals(categoryId)) & b.month.equals(month)))
        .getSingleOrNull();
    if (existing != null) {
      await (db.update(db.budgets)..where((b) => b.id.equals(existing.id)))
          .write(BudgetsCompanion(amountMinor: Value(amountMinor), updatedAt: Value(now)));
    } else {
      await db.into(db.budgets).insert(BudgetsCompanion.insert(
          id: newId(), categoryId: Value(categoryId), month: month, amountMinor: amountMinor, createdAt: now, updatedAt: now));
    }
  }

  Future<List<BudgetStatus>> budgetStatus(DateTime monthDate) async {
    final month = Dates.ym(monthDate);
    final budgets = await (db.select(db.budgets)..where((b) => b.month.equals(month))).get();
    final totals = await totalsByCategory(Dates.startOfMonth(monthDate), Dates.startOfNextMonth(monthDate));
    final all = totals.fold<int>(0, (s, t) => s + t.totalMinor);
    final cats = {for (final c in await db.select(db.transactionCategories).get()) c.id: c.name};
    return budgets.map((b) {
      final spent = b.categoryId == null
          ? all
          : totals.where((t) => t.categoryId == b.categoryId).fold<int>(0, (s, t) => s + t.totalMinor);
      return BudgetStatus(b, b.categoryId == null ? 'overall' : (cats[b.categoryId] ?? '?'), spent);
    }).toList();
  }

  // ---- debts --------------------------------------------------------------
  Future<String> addDebt({
    required String person,
    required String direction,
    required int amountMinor,
    required String currency,
    DateTime? dueAt,
    String? note,
  }) async {
    if (person.trim().isEmpty) throw ArgumentError('person');
    if (amountMinor <= 0) throw ArgumentError('amount');
    final id = newId();
    final now = DateTime.now();
    await db.into(db.debts).insert(DebtsCompanion.insert(
        id: id, personName: person.trim(), direction: direction, amountMinor: amountMinor, currency: currency,
        dueAt: Value(dueAt), note: Value(note), createdAt: now, updatedAt: now));
    return id;
  }

  Stream<List<DebtRow>> watchDebts() => (db.select(db.debts)
        ..where((d) => d.deletedAt.isNull())
        ..orderBy([(d) => OrderingTerm.asc(d.status), (d) => OrderingTerm.desc(d.createdAt)]))
      .watch();

  Future<int> debtPaidMinor(String debtId) async {
    final r = await db.customSelect('SELECT COALESCE(SUM(amount_minor),0) AS s FROM installments WHERE debt_id = ?',
        variables: [Variable.withString(debtId)], readsFrom: {db.installments}).getSingle();
    return r.read<int>('s');
  }

  /// Records a part payment; settles the debt automatically when fully paid.
  Future<void> addInstallment(String debtId, int amountMinor, {DateTime? paidAt, String? note}) async {
    if (amountMinor <= 0) throw ArgumentError('amount');
    await db.transaction(() async {
      final debt = await (db.select(db.debts)..where((d) => d.id.equals(debtId))).getSingle();
      final paid = await debtPaidMinor(debtId);
      if (paid + amountMinor > debt.amountMinor) throw ArgumentError('Installment exceeds remaining amount');
      final now = DateTime.now();
      await db.into(db.installments).insert(InstallmentsCompanion.insert(
          id: newId(), debtId: debtId, amountMinor: amountMinor, paidAt: paidAt ?? now, note: Value(note), createdAt: now));
      if (paid + amountMinor == debt.amountMinor) {
        await (db.update(db.debts)..where((d) => d.id.equals(debtId)))
            .write(DebtsCompanion(status: const Value('settled'), settledAt: Value(now), updatedAt: Value(now)));
      }
    });
  }

  Future<void> deleteDebt(String id) => (db.update(db.debts)..where((d) => d.id.equals(id)))
      .write(DebtsCompanion(deletedAt: Value(DateTime.now())));

  // ---- savings goals ------------------------------------------------------
  Future<String> addSavingsGoal(String name, int targetMinor, {DateTime? targetDate}) async {
    if (name.trim().isEmpty || targetMinor <= 0) throw ArgumentError('invalid goal');
    final id = newId();
    final now = DateTime.now();
    await db.into(db.savingsGoals).insert(SavingsGoalsCompanion.insert(
        id: id, name: name.trim(), targetMinor: targetMinor, targetDate: Value(targetDate), createdAt: now, updatedAt: now));
    return id;
  }

  Stream<List<SavingsGoalRow>> watchSavingsGoals() =>
      (db.select(db.savingsGoals)..where((g) => g.status.isNotValue('archived'))).watch();

  Future<void> contributeToGoal(String id, int amountMinor) async {
    await db.transaction(() async {
      final g = await (db.select(db.savingsGoals)..where((x) => x.id.equals(id))).getSingle();
      final saved = (g.savedMinor + amountMinor).clamp(0, 1 << 52);
      await (db.update(db.savingsGoals)..where((x) => x.id.equals(id))).write(SavingsGoalsCompanion(
          savedMinor: Value(saved),
          status: Value(saved >= g.targetMinor ? 'reached' : 'active'),
          updatedAt: Value(DateTime.now())));
    });
  }

  // ---- bills & subscriptions ---------------------------------------------
  Future<String> addBill({
    required String name,
    required int amountMinor,
    required String currency,
    required DateTime dueAt,
    RecurrenceRule recurrence = RecurrenceRule.once,
    String? categoryId = 'cat_bills',
    String? reminderId,
  }) async {
    if (name.trim().isEmpty || amountMinor <= 0) throw ArgumentError('invalid bill');
    final id = newId();
    final now = DateTime.now();
    await db.into(db.bills).insert(BillsCompanion.insert(
        id: id, name: name.trim(), amountMinor: amountMinor, currency: currency, dueAt: dueAt,
        recurrence: Value(recurrence.encode()), categoryId: Value(categoryId), reminderId: Value(reminderId),
        createdAt: now, updatedAt: now));
    return id;
  }

  Future<void> linkBillReminder(String billId, String reminderId) => (db.update(db.bills)..where((b) => b.id.equals(billId)))
      .write(BillsCompanion(reminderId: Value(reminderId)));

  Stream<List<BillRow>> watchBills({bool unpaidOnly = false}) {
    final q = db.select(db.bills)
      ..where((b) => b.deletedAt.isNull())
      ..orderBy([(b) => OrderingTerm.asc(b.dueAt)]);
    if (unpaidOnly) q.where((b) => b.status.equals('unpaid'));
    return q.watch();
  }

  Future<List<BillRow>> upcomingBills({int days = 7, DateTime? now}) {
    final until = (now ?? DateTime.now()).add(Duration(days: days));
    return (db.select(db.bills)
          ..where((b) => b.deletedAt.isNull() & b.status.equals('unpaid') & b.dueAt.isSmallerOrEqualValue(until))
          ..orderBy([(b) => OrderingTerm.asc(b.dueAt)]))
        .get();
  }

  /// Marks a bill paid and records exactly one expense for it. Recurring bills
  /// roll forward to the next due date. Runs in one database transaction.
  Future<String> payBill(String billId, {String accountId = 'acc_cash', DateTime? paidAt}) async {
    return db.transaction(() async {
      final bill = await (db.select(db.bills)..where((b) => b.id.equals(billId))).getSingle();
      if (bill.status == 'paid') throw const DuplicateEntryException('Bill already paid');
      final ref = '${bill.id}@${bill.dueAt.millisecondsSinceEpoch}';
      final txnId = await addTransaction(
        kind: 'expense',
        amountMinor: bill.amountMinor,
        currency: bill.currency,
        accountId: accountId,
        categoryId: bill.categoryId,
        occurredAt: paidAt,
        note: bill.name,
        source: 'bill',
        sourceRef: ref,
      );
      final now = DateTime.now();
      final rule = RecurrenceRule.decode(bill.recurrence);
      if (rule.repeats) {
        final next = rule.nextAfter(bill.dueAt, bill.dueAt);
        await (db.update(db.bills)..where((b) => b.id.equals(billId))).write(BillsCompanion(
            dueAt: Value(next ?? bill.dueAt), status: Value(next == null ? 'paid' : 'unpaid'),
            paidAt: Value(now), transactionId: Value(txnId), updatedAt: Value(now)));
      } else {
        await (db.update(db.bills)..where((b) => b.id.equals(billId))).write(BillsCompanion(
            status: const Value('paid'), paidAt: Value(now), transactionId: Value(txnId), updatedAt: Value(now)));
      }
      return txnId;
    });
  }

  Future<void> deleteBill(String id) =>
      (db.update(db.bills)..where((b) => b.id.equals(id))).write(BillsCompanion(deletedAt: Value(DateTime.now())));

  Future<String> addSubscription(String name, int amountMinor, String currency, String cycle, DateTime? next) async {
    final id = newId();
    final now = DateTime.now();
    await db.into(db.subscriptions).insert(SubscriptionsCompanion.insert(
        id: id, name: name.trim(), amountMinor: amountMinor, currency: currency, billingCycle: cycle,
        nextChargeAt: Value(next), createdAt: now, updatedAt: now));
    return id;
  }

  Stream<List<SubscriptionRow>> watchSubscriptions() => db.select(db.subscriptions).watch();

  /// Monthly-equivalent cost of active subscriptions.
  Future<int> monthlySubscriptionCost() async {
    final subs = await (db.select(db.subscriptions)..where((s) => s.active.equals(true))).get();
    return subs.fold<int>(0, (sum, s) => sum + switch (s.billingCycle) {
          'weekly' => (s.amountMinor * 52 / 12).round(),
          'yearly' => (s.amountMinor / 12).round(),
          _ => s.amountMinor,
        });
  }
}

extension FinanceDeletes on FinanceRepository {
  Future<void> deleteSubscription(String id) => (db.delete(db.subscriptions)..where((s) => s.id.equals(id))).go();
  Future<void> deleteSavingsGoal(String id) => (db.delete(db.savingsGoals)..where((g) => g.id.equals(id))).go();
}
