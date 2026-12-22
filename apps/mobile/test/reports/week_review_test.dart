import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/finance/finance_repository.dart';
import 'package:zahi_life/features/habits/habits_repository.dart';
import 'package:zahi_life/features/reports/week_review.dart';
import 'package:zahi_life/features/tasks/task_repository.dart';
import 'package:zahi_life/features/wellness/wellness_repository.dart';
import 'package:zahi_life/shared/live.dart';

import '../support/test_db.dart';

void main() {
  test('week starts on Monday and steps back by weeks', () {
    final now = DateTime(2026, 12, 22, 15); // Tuesday
    expect(WeekReviewRepository.weekStart(now), DateTime(2026, 12, 21));
    expect(WeekReviewRepository.weekStart(now, weeksBack: 3), DateTime(2026, 11, 30));
  });

  test('figures count only that week, averages only days with entries', () async {
    final db = openTestDb();
    addTearDown(db.close);
    final money = FinanceRepository(db);
    final repo = WeekReviewRepository(db, money);
    final start = DateTime(2026, 12, 14);
    final now = DateTime(2026, 12, 22, 12);
    await money.addTransaction(kind: 'expense', amountMinor: 5000, currency: 'PKR', categoryId: 'cat_bills', occurredAt: DateTime(2026, 12, 14, 0, 5));
    await money.addTransaction(kind: 'expense', amountMinor: 7000, currency: 'PKR', occurredAt: DateTime(2026, 12, 20, 23, 50));
    await money.addTransaction(kind: 'expense', amountMinor: 900, currency: 'PKR', occurredAt: DateTime(2026, 12, 21));
    final tasks = TaskRepository(db);
    await tasks.complete(await tasks.add(title: 'a'), at: DateTime(2026, 12, 16));
    final w = WellnessRepository(db);
    await w.addWater(1000, at: DateTime(2026, 12, 15, 9));
    await w.addWater(500, at: DateTime(2026, 12, 15, 18));
    await w.addWater(500, at: DateTime(2026, 12, 17));
    await w.addSleep(DateTime(2026, 12, 15, 23), DateTime(2026, 12, 16, 6));
    await w.setSteps(DateTime(2026, 12, 18), 3000);
    final f = await repo.load(start, now: now);
    expect(f.expenseMinor, 12000);
    expect(f.tasksDone, 1);
    expect((f.waterDays, f.waterAvgMl), (2, 1000));
    expect((f.sleepNights, f.sleepAvgMin), (1, 420));
    expect((f.stepDays, f.stepsAvg), (1, 3000));
    expect((await repo.load(DateTime(2026, 11, 2), now: now)).isEmpty, isTrue);
  });

  test('habits: days that have not come yet are not counted', () async {
    final db = openTestDb();
    addTearDown(db.close);
    final habits = HabitsRepository(db);
    final now = DateTime.now();
    final id = await habits.addHabit(name: 'Walk');
    await habits.increment(id);
    final f = await WeekReviewRepository(db, FinanceRepository(db)).load(WeekReviewRepository.weekStart(now), now: now);
    expect((f.habitsMet, f.habitsPossible), (1, 1));
  });

  test('account balances and live updates', () async {
    final db = openTestDb();
    addTearDown(db.close);
    final money = FinanceRepository(db);
    final bank = await money.addAccount(name: 'Bank', kind: 'bank', currency: 'PKR', openingMinor: 10000);
    final seen = <int>[];
    final sub = liveQuery(db, {db.transactions}, () async => (await money.accountBalances())[bank]!).listen(seen.add);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await money.addTransaction(kind: 'expense', amountMinor: 2500, currency: 'PKR', accountId: bank);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final gone = await money.addTransaction(kind: 'income', amountMinor: 700, currency: 'PKR', accountId: bank);
    await money.deleteTransaction(gone);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await sub.cancel();
    expect(seen.first, 10000);
    expect(seen.last, 7500);
  });
}
