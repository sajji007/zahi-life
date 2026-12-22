import 'package:drift/drift.dart';

import '../../database/app_database.dart';
import '../finance/finance_repository.dart';
import '../wellness/wellness_repository.dart';
import 'reminder_planner.dart';
import 'reminder_repository.dart';
import '../tasks/task_repository.dart';

/// Applies a button pressed on a reminder notification (Done, Snooze, Taken,
/// Paid, Skip). Safe to run twice for the same press: the occurrence key is
/// unique and a bill is paid only once per due date.
class ReminderActionHandler {
  ReminderActionHandler({required this.db, required this.reminders, required this.finance, required this.wellness});
  final AppDatabase db;
  final ReminderRepository reminders;
  final FinanceRepository finance;
  final WellnessRepository wellness;

  /// Returns true if something changed.
  Future<bool> apply(String action, String payload, {DateTime? at}) async {
    final parsed = PlannedNotification.parsePayload(payload);
    if (parsed == null) return false;
    final (reminderId, occurrence) = parsed;
    final r = await reminders.byId(reminderId);
    if (r == null || r.deletedAt != null) return false;
    final now = at ?? DateTime.now();
    final existing = await (db.select(db.reminderOccurrences)
          ..where((o) => o.reminderId.equals(reminderId) & o.scheduledAt.equals(occurrence)))
        .getSingleOrNull();
    const finalStates = {'done', 'taken', 'paid', 'skipped'};
    if (existing != null && finalStates.contains(existing.status)) return false;

    switch (action) {
      case 'snooze':
        await reminders.snooze(reminderId, occurrence, now: now);
      case 'done':
        await reminders.recordOccurrence(reminderId, occurrence, 'done', at: now);
        // "Done" on a task's notification finishes the task itself.
        if (r.linkedEntity == 'task' && r.linkedId != null) {
          final t = await (db.select(db.tasks)..where((x) => x.id.equals(r.linkedId!))).getSingleOrNull();
          if (t != null && t.deletedAt == null) await TaskRepository(db).complete(t.id, at: now);
        }
      case 'skip':
        await reminders.recordOccurrence(reminderId, occurrence, 'skipped', at: now);
        await _logMedication(r, occurrence, 'skipped');
      case 'taken':
        await reminders.recordOccurrence(reminderId, occurrence, 'taken', at: now);
        await _logMedication(r, occurrence, 'taken');
      case 'paid':
        if (r.linkedEntity == 'bill' && r.linkedId != null) {
          final bill = await (db.select(db.bills)..where((b) => b.id.equals(r.linkedId!))).getSingleOrNull();
          // Only pay the bill whose due date this reminder was for.
          if (bill != null &&
              bill.deletedAt == null &&
              bill.status == 'unpaid' &&
              !bill.dueAt.isAfter(occurrence.add(const Duration(days: 2)))) {
            try {
              await finance.payBill(bill.id, paidAt: now);
            } on DuplicateEntryException {
              // already recorded
            }
          }
        }
        await reminders.recordOccurrence(reminderId, occurrence, 'paid', at: now);
      default:
        return false;
    }
    return true;
  }

  Future<void> _logMedication(ReminderRow r, DateTime occurrence, String status) async {
    MedicationScheduleRow? m;
    if (r.linkedEntity == 'medication' && r.linkedId != null) {
      m = await (db.select(db.medicationSchedules)..where((x) => x.id.equals(r.linkedId!))).getSingleOrNull();
    }
    m ??= await (db.select(db.medicationSchedules)..where((x) => x.reminderId.equals(r.id))..limit(1)).getSingleOrNull();
    if (m != null) await wellness.logMedication(m.id, occurrence, status);
  }
}
