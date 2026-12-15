import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/database/app_database.dart';
import 'package:zahi_life/features/habits/habits_repository.dart';

import '../support/test_db.dart';

HabitRow _habit({String freq = 'daily', int target = 1, bool streaks = true}) => HabitRow(
      id: 'h',
      name: 'Read',
      frequency: freq,
      targetPerPeriod: target,
      reminderTimeMin: null,
      streaksEnabled: streaks,
      isArchived: false,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  // Wednesday 16 Dec 2026.
  final now = DateTime(2026, 12, 16, 10);

  test('daily streak counts back from today, or yesterday if today not done yet', () {
    final counts = {'2026-12-16': 1, '2026-12-15': 1, '2026-12-14': 1, '2026-12-12': 1};
    final s = HabitsRepository.statusFor(_habit(), counts, now);
    expect(s.streak, 3);
    expect(s.today, 1);
    expect(s.doneForPeriod, isTrue);
    expect(s.last7, [0, 0, 1, 0, 1, 1, 1]);

    final notYet = HabitsRepository.statusFor(_habit(), {'2026-12-15': 1, '2026-12-14': 1}, now);
    expect(notYet.streak, 2, reason: 'an unfinished today does not break the streak');
    expect(notYet.doneForPeriod, isFalse);
  });

  test('target above one needs that many logs per day', () {
    final s = HabitsRepository.statusFor(_habit(target: 2), {'2026-12-16': 1, '2026-12-15': 2}, now);
    expect(s.streak, 1);
    expect(s.doneForPeriod, isFalse);
  });

  test('weekly habit counts the Monday-based week', () {
    // Week of 14 Dec (Mon) has 3; previous week (7-13 Dec) has 3.
    final counts = {'2026-12-14': 1, '2026-12-15': 1, '2026-12-16': 1, '2026-12-08': 2, '2026-12-13': 1};
    final s = HabitsRepository.statusFor(_habit(freq: 'weekly', target: 3), counts, now);
    expect(s.thisWeek, 3);
    expect(s.doneForPeriod, isTrue);
    expect(s.streak, 2);
  });

  test('streaks can be turned off', () {
    final s = HabitsRepository.statusFor(_habit(streaks: false), {'2026-12-16': 1}, now);
    expect(s.streak, 0);
  });

  test('logging, undo and statuses through the database', () async {
    final repo = HabitsRepository(openTestDb());
    addTearDown(repo.db.close);
    final id = await repo.addHabit(name: ' Walk ', target: 1);
    expect(await repo.increment(id, day: now), 1);
    expect(await repo.increment(id, day: now), 2);
    await repo.setCount(id, now, 1);
    expect(await repo.countOn(id, now), 1);
    await repo.setCount(id, now, 0);
    expect(await repo.countOn(id, now), 0);
    final list = await repo.statuses(now: now);
    expect(list.single.habit.name, 'Walk');
    await repo.setArchived(id, true);
    expect(await repo.statuses(now: now), isEmpty);
    expect(await repo.statuses(archived: true, now: now), hasLength(1));
    expect(() => repo.addHabit(name: '  '), throwsArgumentError);
    expect(() => repo.addHabit(name: 'x', target: 0), throwsArgumentError);
  });

  test('goals with steps track progress', () async {
    final repo = HabitsRepository(openTestDb());
    addTearDown(repo.db.close);
    final id = await repo.addGoal(title: 'Learn Python', milestones: ['Install', '', 'First script']);
    var g = (await repo.goals()).single;
    expect(g.milestones.map((m) => m.title), ['Install', 'First script']);
    expect(g.progress, 0);
    await repo.setMilestoneDone(g.milestones.first.id, true);
    await repo.addMilestone(id, 'Small project');
    g = (await repo.goals()).single;
    expect(g.done, 1);
    expect(g.milestones.length, 3);
    expect(g.milestones.last.title, 'Small project');
    await repo.setGoalStatus(id, 'archived');
    expect(await repo.goals(), isEmpty);
    expect(await repo.goals(includeArchived: true), hasLength(1));
    await repo.deleteGoal(id);
    expect(await repo.goals(includeArchived: true), isEmpty);
  });
}
