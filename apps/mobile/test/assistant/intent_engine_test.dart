import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/assistant/engine/intent.dart';
import 'package:zahi_life/features/assistant/engine/intent_engine.dart';

void main() {
  // Monday 15 Dec 2025, 10:00
  final now = DateTime(2025, 12, 15, 10);
  final engine = IntentEngine(clock: () => now);
  final today = DateTime(2025, 12, 15);
  final tomorrow = DateTime(2025, 12, 16);

  test('Roman Urdu expense: Aaj 1500 rupay petrol par kharch kiye', () {
    final p = engine.parse('Aaj 1500 rupay petrol par kharch kiye.');
    expect(p.intent, Intent.addExpense);
    expect(p.amount, 1500);
    expect(p.currency, 'PKR');
    expect(p.category, 'fuel');
    expect(p.date, today);
    expect(p.missing, isEmpty);
    expect(p.needsConfirmation, isTrue); // money is always previewed
  });

  test('Urdu script expense with number words', () {
    final p = engine.parse('آج پانچ سو روپے سبزی پر خرچ کیے۔');
    expect(p.intent, Intent.addExpense);
    expect(p.amount, 500);
    expect(p.category, 'groceries');
    expect(p.date, today);
  });

  test('English reminder with date and time', () {
    final p = engine.parse('Tomorrow at 9 AM remind me to visit the doctor.');
    expect(p.intent, Intent.addReminder);
    expect(p.date, tomorrow);
    expect(p.time, 9 * 60);
    expect(p.description, 'visit the doctor');
    expect(p.missing, isEmpty);
  });

  test('Daily medication reminder at night', () {
    final p = engine.parse('Har raat 10 bajay dawa yaad dilana.');
    expect(p.intent, Intent.addMedicationReminder);
    expect(p.recurrence, 'daily');
    expect(p.time, 22 * 60);
    expect(p.description, 'dawa');
  });

  test('Shopping items split on aur', () {
    final p = engine.parse('Ghar ke liye doodh aur cheeni leni hai.');
    expect(p.intent, Intent.addShoppingItem);
    expect(p.items, ['doodh', 'cheeni']);
  });

  test('Receivable debt with person', () {
    final p = engine.parse('Ahmed se 5000 rupay lene hain.');
    expect(p.intent, Intent.addDebt);
    expect(p.debtDirection, DebtDirection.receivable);
    expect(p.person, 'Ahmed');
    expect(p.amount, 5000);
  });

  test('Payable debt', () {
    final p = engine.parse('Bilal ko 2000 rupay dene hain');
    expect(p.intent, Intent.addDebt);
    expect(p.debtDirection, DebtDirection.payable);
    expect(p.person, 'Bilal');
    expect(p.amount, 2000);
  });

  test('Location reminder at market (no place invented)', () {
    final p = engine.parse('Bazar pohanch kar shopping yaad dilana.');
    expect(p.intent, Intent.createLocationReminder);
    expect(p.placeKind, 'market');
    expect(p.placeTransition, 'enter');
    expect(p.description, 'shopping');
  });

  test('Shopping with kal subah is not water logging', () {
    final p = engine.parse('Kal subah pani ki bottle leni hai.');
    expect(p.intent, Intent.addShoppingItem);
    expect(p.items, ['pani ki bottle']);
    expect(p.date, tomorrow);
    expect(p.assumptions, contains('date:tomorrow'));
  });

  test('Bill with amount but no due date asks for it', () {
    final p = engine.parse('Add electricity bill of 8000 rupees.');
    expect(p.intent, Intent.addBill);
    expect(p.amount, 8000);
    expect(p.description, 'electricity bill');
    expect(p.missing, ['dueDate']);
  });

  test('Note', () {
    final p = engine.parse('Save a note about my meeting.');
    expect(p.intent, Intent.addNote);
    expect(p.description, 'meeting');
  });

  test('Never invents an amount', () {
    final p = engine.parse('petrol par kharch kiye');
    expect(p.intent, Intent.addExpense);
    expect(p.amount, isNull);
    expect(p.missing, contains('amount'));
    expect(p.needsConfirmation, isTrue);
  });

  test('kal with past tense means yesterday', () {
    final p = engine.parse('kal 300 rupay chai par kharch kiye');
    expect(p.date, DateTime(2025, 12, 14));
    expect(p.category, 'food');
  });

  test('Income', () {
    final p = engine.parse('Aaj salary 85000 mili');
    expect(p.intent, Intent.addIncome);
    expect(p.amount, 85000);
    expect(p.category, 'salary');
  });

  test('Water intake in glasses', () {
    final p = engine.parse('2 glass pani piya');
    expect(p.intent, Intent.recordWater);
    expect(p.quantity, 500);
    expect(p.assumptions, contains('glass:250ml'));
  });

  test('Weight', () {
    expect(engine.parse('mera wazan 72.5 kg').quantity, 72.5);
    expect(engine.parse('my weight is 160 lbs').quantity, 72.6);
  });

  test('Number words: paanch hazar', () {
    final p = engine.parse('Ahmed se paanch hazar rupay lene hain');
    expect(p.amount, 5000);
  });

  test('"do" in English is not an amount', () {
    final p = engine.parse('remind me to do laundry at 6 pm');
    expect(p.intent, Intent.addReminder);
    expect(p.amount, isNull);
    expect(p.time, 18 * 60);
  });

  test('Location reminder with after-time window', () {
    final p = engine.parse('When I reach home after 6 PM, remind me to complete a task.');
    expect(p.intent, Intent.createLocationReminder);
    expect(p.placeKind, 'home');
    expect(p.time, 18 * 60);
    expect(p.afterTime, isTrue);
  });

  test('Leaving office is an exit trigger', () {
    final p = engine.parse('When I leave the office, remind me to collect my parcel.');
    expect(p.intent, Intent.createLocationReminder);
    expect(p.placeTransition, 'exit');
    expect(p.description, contains('collect'));
  });

  test('Mixed Urdu English with weekday recurrence', () {
    final p = engine.parse('har monday 8 am gym yaad dilana');
    expect(p.intent, Intent.addReminder);
    expect(p.recurrence, 'weekday:1');
    expect(p.time, 8 * 60);
  });

  test('Hindi devanagari expense', () {
    final p = engine.parse('आज 200 रुपये दूध पर खर्च किए');
    expect(p.intent, Intent.addExpense);
    expect(p.amount, 200);
    expect(p.category, 'groceries');
  });

  test('Unknown text returns unknown intent', () {
    expect(engine.parse('hello there').intent, Intent.unknown);
    expect(engine.parse('').intent, Intent.unknown);
  });

  test('Search', () {
    final p = engine.parse('search petrol');
    expect(p.intent, Intent.searchRecords);
    expect(p.description, 'petrol');
  });

  group('Phone test sentences (Dec 15)', () {
    for (final t in [
      '6250 ki shopping Ki Hai General Store se',
      '6250 ki shopping ki hha generel store se',
      '6250 ki shopping ki hai nasht aur se isko add kar do',
    ]) {
      test(t, () {
        final p = engine.parse(t);
        expect(p.intent, Intent.addExpense);
        expect(p.amount, 6250);
        expect(p.category, anyOf('shopping', 'groceries'));
      });
    }
    test('description keeps the shop name', () {
      final p = engine.parse('6250 ki shopping Ki Hai General Store se');
      expect(p.description, contains('general store'));
    });
    test('500 ka petrol liya', () {
      final p = engine.parse('500 ka petrol liya');
      expect(p.intent, Intent.addExpense);
      expect(p.category, 'fuel');
    });
    test('amount alone becomes a guessed expense', () {
      final p = engine.parse('1200 Ali bhai');
      expect(p.intent, Intent.addExpense);
      expect(p.assumptions, contains('kind:expense_guess'));
    });
    test('future shopping stays a shopping list item', () {
      expect(engine.parse('kal doodh aur anday lene hain').intent, Intent.addShoppingItem);
    });
  });

  test('Hindi script from the phone keyboard or microphone is understood', () {
    final e = IntentEngine(clock: () => DateTime(2026, 12, 22, 12));
    final p = e.parse('आज पांच सौ रुपये का पेट्रोल');
    expect(p.intent, Intent.addExpense);
    expect(p.amount, 500);
    expect(p.category, 'fuel');
    expect(e.parse('कल दूध और चीनी लेनी है').intent, Intent.addShoppingItem);
  });
}
