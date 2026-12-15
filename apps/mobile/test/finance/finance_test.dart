import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/core/money.dart';
import 'package:zahi_life/core/recurrence.dart';
import 'package:zahi_life/features/finance/finance_repository.dart';
import 'package:zahi_life/features/shopping/shopping_repository.dart';

import '../support/test_db.dart';

void main() {
  late FinanceRepository fin;
  setUp(() => fin = FinanceRepository(openTestDb()));
  tearDown(() => fin.db.close());

  final day = DateTime(2025, 12, 15, 12);

  test('expense and income creation update summaries and balance', () async {
    await fin.addTransaction(kind: 'income', amountMinor: Money.toMinor(50000, 'PKR'), currency: 'PKR', occurredAt: day, categoryId: 'cat_salary');
    await fin.addTransaction(kind: 'expense', amountMinor: Money.toMinor(1500, 'PKR'), currency: 'PKR', occurredAt: day, categoryId: 'cat_fuel');
    await fin.addTransaction(kind: 'expense', amountMinor: Money.toMinor(500, 'PKR'), currency: 'PKR', occurredAt: day, categoryId: 'cat_groceries');
    final s = await fin.todaySummary(day);
    expect(s.incomeMinor, 5000000);
    expect(s.expenseMinor, 200000);
    expect(s.netMinor, 4800000);
    expect(await fin.totalBalance(), 4800000);
    final cats = await fin.totalsByCategory(DateTime(2025, 12), DateTime(2026, 1));
    expect(cats.first.name, 'fuel');
    expect(cats.first.totalMinor, 150000);
  });

  test('rejects zero / negative amounts', () async {
    expect(() => fin.addTransaction(kind: 'expense', amountMinor: 0, currency: 'PKR'), throwsArgumentError);
  });

  test('soft delete excludes from reports and can be undone', () async {
    final id = await fin.addTransaction(kind: 'expense', amountMinor: 1000, currency: 'PKR', occurredAt: day);
    await fin.deleteTransaction(id);
    expect((await fin.todaySummary(day)).expenseMinor, 0);
    await fin.restoreTransaction(id);
    expect((await fin.todaySummary(day)).expenseMinor, 1000);
  });

  test('budget comparison', () async {
    await fin.setBudget(categoryId: 'cat_food', month: '2025-12', amountMinor: 10000);
    await fin.setBudget(month: '2025-12', amountMinor: 50000);
    await fin.addTransaction(kind: 'expense', amountMinor: 12000, currency: 'PKR', occurredAt: day, categoryId: 'cat_food');
    final st = await fin.budgetStatus(day);
    final food = st.firstWhere((b) => b.categoryName == 'food');
    expect(food.over, isTrue);
    expect(st.firstWhere((b) => b.categoryName == 'overall').spentMinor, 12000);
    // setting again updates instead of duplicating
    await fin.setBudget(categoryId: 'cat_food', month: '2025-12', amountMinor: 20000);
    expect((await fin.budgetStatus(day)).length, 2);
  });

  test('debt installments settle the debt and cannot overpay', () async {
    final id = await fin.addDebt(person: 'Ahmed', direction: 'receivable', amountMinor: 500000, currency: 'PKR');
    await fin.addInstallment(id, 200000);
    expect(await fin.debtPaidMinor(id), 200000);
    expect(() => fin.addInstallment(id, 400000), throwsArgumentError);
    await fin.addInstallment(id, 300000);
    final d = (await fin.watchDebts().first).single;
    expect(d.status, 'settled');
  });

  test('paying a bill records exactly one expense; recurring bill rolls forward', () async {
    final id = await fin.addBill(name: 'Electricity', amountMinor: 800000, currency: 'PKR', dueAt: DateTime(2025, 12, 20), recurrence: RecurrenceRule.monthly);
    await fin.payBill(id, paidAt: day);
    final bill = (await fin.watchBills().first).single;
    expect(bill.status, 'unpaid');
    expect(bill.dueAt, DateTime(2026, 1, 20));
    expect((await fin.todaySummary(day)).expenseMinor, 800000);
    final once = await fin.addBill(name: 'Water', amountMinor: 100000, currency: 'PKR', dueAt: DateTime(2025, 12, 16));
    await fin.payBill(once, paidAt: day);
    expect(() => fin.payBill(once), throwsA(isA<DuplicateEntryException>()));
  });

  test('duplicate source references are rejected', () async {
    await fin.addTransaction(kind: 'expense', amountMinor: 100, currency: 'PKR', source: 'x', sourceRef: 'r1');
    expect(() => fin.addTransaction(kind: 'expense', amountMinor: 100, currency: 'PKR', source: 'x', sourceRef: 'r1'),
        throwsA(isA<DuplicateEntryException>()));
  });

  test('savings goal reaches target', () async {
    final id = await fin.addSavingsGoal('Bike', 100000);
    await fin.contributeToGoal(id, 60000);
    await fin.contributeToGoal(id, 40000);
    expect((await fin.watchSavingsGoals().first).single.status, 'reached');
  });

  test('subscription monthly cost normalises cycles', () async {
    await fin.addSubscription('Netflix', 120000, 'PKR', 'monthly', null);
    await fin.addSubscription('Domain', 360000, 'PKR', 'yearly', null);
    expect(await fin.monthlySubscriptionCost(), 150000);
  });

  test('shopping purchases convert to one expense without duplicates', () async {
    final shop = ShoppingRepository(fin.db, fin);
    final list = await shop.createList('Weekly');
    final a = await shop.addItem(list, 'milk', estimatedMinor: 30000);
    final b = await shop.addItem(list, 'sugar', estimatedMinor: 20000);
    await shop.addItem(list, 'tea');
    await shop.setPurchased(a, true, actualMinor: 32000);
    await shop.setPurchased(b, true, actualMinor: 18000);
    final totals = await shop.totals(list);
    expect(totals.estimatedMinor, 50000);
    expect(totals.actualMinor, 50000);
    expect(totals.purchasedCount, 2);
    final txn = await shop.recordPurchasesAsExpense(list, currency: 'PKR');
    expect(txn, isNotNull);
    expect(await shop.recordPurchasesAsExpense(list, currency: 'PKR'), isNull); // second run: nothing new
    expect((await fin.monthSummary()).expenseMinor, 50000);
    expect(await shop.shareText(list), contains('☑ milk'));
  });

  test('grocery template instantiates a new list', () async {
    final shop = ShoppingRepository(fin.db, fin);
    final t = await shop.createGroceryTemplate();
    final copy = await shop.instantiate(t, name: 'December');
    expect((await shop.totals(copy)).itemCount, ShoppingRepository.groceryTemplate.length);
  });

  test('money parsing and formatting', () {
    expect(Money.parse('1,500', 'PKR'), 150000);
    expect(Money.parse('-3', 'PKR'), isNull);
    expect(Money.parse('abc', 'PKR'), isNull);
    expect(Money.format(150000, 'PKR', locale: 'en'), contains('1,500'));
  });
}
