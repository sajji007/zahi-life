import 'package:drift/drift.dart' show Value;

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/recurrence.dart';
import '../finance/finance_repository.dart';
import '../notes/notes_repository.dart';
import '../places/places_repository.dart';
import '../reminders/reminder_repository.dart';
import '../shopping/shopping_line.dart';
import '../shopping/shopping_repository.dart';
import '../tasks/task_repository.dart';
import '../wellness/wellness_repository.dart';
import 'engine/intent.dart';

/// Editable copy of a parsed command shown in the confirmation preview.
/// Nothing is saved until the user confirms it.
class CommandDraft {
  CommandDraft({
    required this.intent,
    this.amountText = '',
    required this.currency,
    this.category,
    this.title = '',
    this.person = '',
    this.when,
    this.recurrence,
    this.placeKind,
    this.transition = 'enter',
    this.items = const [],
    this.debtDirection = DebtDirection.payable,
    this.quantity,
    this.windowStartMin,
  });

  factory CommandDraft.from(ParsedCommand c, {required String defaultCurrency}) {
    String amountText = '';
    if (c.amount != null) {
      amountText = c.amount! == c.amount!.roundToDouble() ? c.amount!.toInt().toString() : c.amount!.toString();
    }
    DateTime? when = c.dateTime();
    if (c.intent == Intent.addExpense || c.intent == Intent.addIncome) when ??= c.date;
    return CommandDraft(
      intent: c.intent,
      amountText: amountText,
      currency: c.currency ?? defaultCurrency,
      category: c.category,
      title: c.description ?? (c.items.isNotEmpty ? c.items.join(', ') : ''),
      person: c.person ?? '',
      when: c.intent == Intent.createLocationReminder ? null : when,
      recurrence: c.recurrence,
      placeKind: c.placeKind,
      transition: c.placeTransition ?? 'enter',
      items: List.of(c.items),
      debtDirection: c.debtDirection ?? DebtDirection.payable,
      quantity: c.quantity,
      windowStartMin: c.intent == Intent.createLocationReminder && c.afterTime ? c.time : null,
    );
  }

  Intent intent;
  String amountText;
  String currency;
  String? category;
  String title;
  String person;
  DateTime? when;
  String? recurrence;
  String? placeKind;
  String transition;
  List<String> items;
  DebtDirection debtDirection;
  double? quantity;
  int? windowStartMin;

  int? get amountMinor => Money.parse(amountText, currency);

  /// Fields that must be filled before saving. Never guessed.
  List<String> problems() {
    final p = <String>[];
    switch (intent) {
      case Intent.addExpense || Intent.addIncome || Intent.addSavingsGoal:
        if ((amountMinor ?? 0) <= 0) p.add('amount');
        if (intent == Intent.addSavingsGoal && title.trim().isEmpty) p.add('description');
      case Intent.addDebt:
        if ((amountMinor ?? 0) <= 0) p.add('amount');
        if (person.trim().isEmpty) p.add('person');
      case Intent.addBill:
        if ((amountMinor ?? 0) <= 0) p.add('amount');
        if (when == null) p.add('dueDate');
      case Intent.addReminder || Intent.addMedicationReminder:
        if (title.trim().isEmpty) p.add('description');
        if (when == null) p.add('time');
      case Intent.addTask || Intent.addNote:
        if (title.trim().isEmpty) p.add('description');
      case Intent.addShoppingItem:
        if (items.where((i) => i.trim().isNotEmpty).isEmpty) p.add('items');
      case Intent.createLocationReminder:
        if (placeKind == null) p.add('place');
        if (title.trim().isEmpty) p.add('description');
      case Intent.recordWater || Intent.recordWeight:
        if ((quantity ?? 0) <= 0) p.add('amount');
      case Intent.searchRecords:
        if (title.trim().isEmpty) p.add('query');
      case Intent.unknown:
        p.add('intent');
    }
    return p;
  }
}

RecurrenceRule recurrenceFromKeyword(String? k) {
  if (k == null) return RecurrenceRule.once;
  if (k.startsWith('{')) return RecurrenceRule.decode(k); // edited in the preview
  if (k.startsWith('weekday:')) {
    final d = int.tryParse(k.substring(8));
    if (d != null && d >= 1 && d <= 7) return RecurrenceRule(freq: RecurrenceFreq.weekly, weekdays: [d]);
  }
  return switch (k) {
    'daily' => RecurrenceRule.daily,
    'weekly' => RecurrenceRule.weekly,
    'monthly' => RecurrenceRule.monthly,
    'yearly' => RecurrenceRule.yearly,
    _ => RecurrenceRule.once,
  };
}

class ExecutionResult {
  ExecutionResult(this.message, {this.undo, this.route, this.args = const {}, this.searchQuery});
  final String message; // English source text; translate in UI
  final Map<String, Object?> args;
  final Future<void> Function()? undo;
  final String? route;
  final String? searchQuery;
}

class CommandFailure implements Exception {
  CommandFailure(this.message, {this.route, this.args = const {}});
  final String message;
  final String? route;
  final Map<String, Object?> args;
  @override
  String toString() => message;
}

/// Saves a confirmed command through the normal repositories, so voice-made
/// records follow the same validation as records typed by hand.
class CommandExecutor {
  CommandExecutor({
    required this.finance,
    required this.tasks,
    required this.notes,
    required this.shopping,
    required this.reminders,
    required this.places,
    required this.wellness,
    this.onRemindersChanged,
    this.onGeofencesChanged,
  });

  final FinanceRepository finance;
  final TaskRepository tasks;
  final NotesRepository notes;
  final ShoppingRepository shopping;
  final ReminderRepository reminders;
  final PlacesRepository places;
  final WellnessRepository wellness;
  final Future<void> Function()? onRemindersChanged;
  final Future<void> Function()? onGeofencesChanged;

  Future<ExecutionResult> execute(CommandDraft d, {DateTime? now}) async {
    final problems = d.problems();
    if (problems.isNotEmpty) throw CommandFailure('Please fill in: {fields}', args: {'fields': problems.join(', ')});
    final n = now ?? DateTime.now();
    switch (d.intent) {
      case Intent.addExpense:
      case Intent.addIncome:
        final kind = d.intent == Intent.addExpense ? 'expense' : 'income';
        final catId = await finance.categoryIdByName(d.category, kind) ??
            (kind == 'expense' ? 'cat_other_expense' : 'cat_other_income');
        final id = await finance.addTransaction(
          kind: kind,
          amountMinor: d.amountMinor!,
          currency: d.currency,
          categoryId: catId,
          occurredAt: d.when ?? n,
          note: d.title.trim().isEmpty ? null : d.title.trim(),
          source: 'voice',
        );
        return ExecutionResult(kind == 'expense' ? 'Expense saved' : 'Income saved',
            undo: () => finance.deleteTransaction(id), route: '/more/finance');
      case Intent.addDebt:
        final id = await finance.addDebt(
          person: d.person,
          direction: d.debtDirection == DebtDirection.receivable ? 'receivable' : 'payable',
          amountMinor: d.amountMinor!,
          currency: d.currency,
          dueAt: d.when,
          note: d.title.trim().isEmpty ? null : d.title.trim(),
        );
        return ExecutionResult('Debt record saved', undo: () => finance.deleteDebt(id), route: '/more/finance/debts');
      case Intent.addBill:
        final rule = recurrenceFromKeyword(d.recurrence);
        final rid = await reminders.create(
            title: d.title.trim().isEmpty ? 'Bill' : d.title.trim(), startAt: _atMorning(d.when!), kind: 'bill',
            recurrence: rule, alertOffsets: const [0, 24 * 60]);
        final id = await finance.addBill(
            name: d.title.trim().isEmpty ? 'Bill' : d.title.trim(), amountMinor: d.amountMinor!, currency: d.currency,
            dueAt: d.when!, recurrence: rule, reminderId: rid);
        await reminders.update((await reminders.byId(rid))!.copyWith(linkedEntity: const Value('bill'), linkedId: Value(id)));
        await onRemindersChanged?.call();
        return ExecutionResult('Bill and reminder saved', undo: () async {
          await finance.deleteBill(id);
          await reminders.softDelete(rid);
          await onRemindersChanged?.call();
        }, route: '/more/finance/bills');
      case Intent.addSavingsGoal:
        final id = await finance.addSavingsGoal(d.title.trim(), d.amountMinor!, targetDate: d.when);
        return ExecutionResult('Savings goal saved', undo: () => finance.deleteSavingsGoal(id), route: '/more/finance/goals');
      case Intent.addReminder:
      case Intent.addMedicationReminder:
        final med = d.intent == Intent.addMedicationReminder;
        final rule = recurrenceFromKeyword(d.recurrence);
        var start = d.when!;
        if (!rule.repeats && start.isBefore(n)) throw CommandFailure('That time has already passed');
        final id = await reminders.create(
            title: d.title.trim(), startAt: start, kind: med ? 'medication' : 'general', recurrence: rule, now: n);
        String? medId;
        if (med) {
          medId = await wellness.addMedication(
              name: d.title.trim(), timesMin: [start.hour * 60 + start.minute], start: start, reminderId: id);
        }
        await onRemindersChanged?.call();
        return ExecutionResult(med ? 'Medicine reminder saved' : 'Reminder saved', undo: () async {
          if (medId != null) await wellness.deleteMedication(medId);
          await reminders.softDelete(id);
          await onRemindersChanged?.call();
        }, route: '/more/reminders');
      case Intent.addTask:
        final id = await tasks.add(title: d.title.trim(), dueAt: d.when ?? Dates.startOfDay(DateTime.now()), recurrence: recurrenceFromKeyword(d.recurrence));
        if (d.when != null) await tasks.setReminder(id, true);
        return ExecutionResult('Task saved', undo: () => tasks.softDelete(id), route: '/planner');
      case Intent.addNote:
        final id = await notes.save(title: '', body: d.title.trim());
        return ExecutionResult('Note saved', undo: () => notes.deleteForever(id), route: '/more/notes');
      case Intent.addShoppingItem:
        final listId = await shopping.defaultListId();
        final ids = <String>[];
        for (final item in d.items.map((e) => e.trim()).where((e) => e.isNotEmpty)) {
          final line = parseShoppingLine(item); // "2 kg cheeni" -> cheeni, 2, kg
          if (line.name.isEmpty) continue;
          ids.add(await shopping.addItem(listId, line.name, quantity: line.quantity, unit: line.unit));
        }
        return ExecutionResult('{count} items added to shopping list', args: {'count': ids.length}, undo: () async {
          for (final i in ids) {
            await shopping.deleteItem(i);
          }
        }, route: '/more/shopping/$listId');
      case Intent.createLocationReminder:
        final place = await places.placeByKind(d.placeKind!);
        if (place == null) {
          throw CommandFailure('Save your {place} location first', route: '/more/places', args: {'place': d.placeKind});
        }
        String? listId;
        if (d.title.toLowerCase().contains('shopping')) listId = await shopping.defaultListId();
        final id = await places.addGeofence(
            placeId: place.id, title: d.title.trim(), transition: d.transition, windowStartMin: d.windowStartMin,
            shoppingListId: listId);
        await onGeofencesChanged?.call();
        return ExecutionResult('Location reminder saved', undo: () async {
          await places.deleteGeofence(id);
          await onGeofencesChanged?.call();
        }, route: '/more/places');
      case Intent.recordWater:
        final id = await wellness.addWater(d.quantity!.round());
        return ExecutionResult('Water logged', undo: () => wellness.deleteWater(id), route: '/more/wellness');
      case Intent.recordWeight:
        final id = await wellness.addWeight(d.quantity!);
        return ExecutionResult('Weight logged', undo: () => wellness.deleteWeight(id), route: '/more/wellness');
      case Intent.searchRecords:
        return ExecutionResult('Search results', searchQuery: d.title.trim(), route: '/search');
      case Intent.unknown:
        throw CommandFailure('Sorry, I did not understand that');
    }
  }

  static DateTime _atMorning(DateTime d) =>
      (d.hour == 0 && d.minute == 0) ? DateTime(d.year, d.month, d.day, 9) : d;
}
