/// Result types of the offline intent engine.
enum Intent {
  addExpense,
  addIncome,
  addDebt,
  addReminder,
  addShoppingItem,
  addTask,
  addNote,
  addMedicationReminder,
  addBill,
  addSavingsGoal,
  createLocationReminder,
  recordWater,
  recordWeight,
  searchRecords,
  unknown,
}

enum DebtDirection { receivable, payable }

class ParsedCommand {
  ParsedCommand({
    required this.intent,
    required this.original,
    required this.normalized,
    this.confidence = 0,
    this.amount,
    this.currency,
    this.category,
    this.person,
    this.date,
    this.time,
    this.recurrence,
    this.placeKind,
    this.placeTransition,
    this.items = const [],
    this.description,
    this.debtDirection,
    this.quantity,
    this.afterTime = false,
    this.showShoppingList = false,
    List<String>? missing,
    List<String>? assumptions,
  })  : missing = missing ?? [],
        assumptions = assumptions ?? [];

  final Intent intent;
  final String original;
  final String normalized;
  final double confidence;
  final double? amount;
  final String? currency;
  final String? category;
  final String? person;

  /// Calendar date only (time component zero) when the user named a day.
  final DateTime? date;

  /// Minutes after midnight when the user named a time.
  final int? time;

  /// Recurrence keyword: daily, weekly, monthly, yearly or weekday:N.
  final String? recurrence;
  final String? placeKind;
  final String? placeTransition;
  final List<String> items;
  final String? description;
  final DebtDirection? debtDirection;
  final double? quantity;

  /// For location reminders: [time] is the start of the allowed window.
  final bool afterTime;
  final bool showShoppingList;

  /// Required fields the user did not give. The UI must ask for them; the
  /// engine never invents amounts, dates or locations.
  final List<String> missing;

  /// Things the engine inferred (e.g. "kal" read as tomorrow). Shown in the
  /// confirmation preview.
  final List<String> assumptions;

  bool get isComplete => intent != Intent.unknown && missing.isEmpty;

  /// Money and health records, anything with assumptions, and anything
  /// incomplete are always confirmed in an editable preview first.
  bool get needsConfirmation =>
      !isComplete ||
      assumptions.isNotEmpty ||
      confidence < 0.75 ||
      const {
        Intent.addExpense,
        Intent.addIncome,
        Intent.addDebt,
        Intent.addBill,
        Intent.addMedicationReminder,
        Intent.recordWeight,
        Intent.createLocationReminder,
        Intent.addSavingsGoal,
      }.contains(intent);

  DateTime? dateTime() {
    if (date == null && time == null) return null;
    final d = date ?? DateTime.now();
    final t = time ?? 0;
    return DateTime(d.year, d.month, d.day, t ~/ 60, t % 60);
  }

  @override
  String toString() =>
      'ParsedCommand($intent, amount: $amount $currency, cat: $category, person: $person, date: $date, time: $time, '
      'rec: $recurrence, place: $placeKind/$placeTransition, items: $items, desc: $description, missing: $missing)';
}
