import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/finance/finance_repository.dart';
import 'package:zahi_life/features/shopping/shopping_categories.dart';
import 'package:zahi_life/features/shopping/shopping_repository.dart';

import '../support/test_db.dart';

void main() {
  group('category guess', () {
    for (final (name, cat) in [
      ('aloo', 'vegetables'),
      ('Pyaz', 'vegetables'),
      ('kela', 'fruit'),
      ('doodh', 'dairy'),
      ('anday', 'dairy'),
      ('desi ghee', 'dairy'),
      ('cooking oil', 'grocery'),
      ('ghee', 'grocery'),
      ('cheeni', 'grocery'),
      ('chicken', 'meat'),
      ('double roti', 'bakery'),
      ('surf', 'household'),
      ('toothpaste', 'personal'),
      ('panadol', 'medicine'),
      ('pampers', 'baby'),
      ('bananas', 'fruit'),
      ('something odd', 'other'),
    ]) {
      test('$name -> $cat', () => expect(guessShoppingCategory(name), cat));
    }
  });

  late ShoppingRepository shop;
  setUp(() {
    final db = openTestDb();
    shop = ShoppingRepository(db, FinanceRepository(db));
  });
  tearDown(() => shop.db.close());

  test('new items get a category and the last price per unit', () async {
    final l1 = await shop.createList('Last week');
    final a = await shop.addItem(l1, 'Cheeni', quantity: 2, unit: 'kg');
    await shop.setPurchased(a, true, actualMinor: 32000); // 160 per kg
    final l2 = await shop.createList('This week');
    final b = await shop.addItem(l2, 'cheeni', quantity: 5, unit: 'kg');
    final items = await shop.watchItems(l2).first;
    final item = items.singleWhere((i) => i.id == b);
    expect(item.category, 'grocery');
    expect(item.estimatedMinor, 80000);
  });

  test('a price the user gives is kept as is', () async {
    final l = await shop.createList('x');
    final a = await shop.addItem(l, 'doodh', estimatedMinor: 22000);
    await shop.setPurchased(a, true, actualMinor: 25000);
    final b = await shop.addItem(l, 'doodh', quantity: 2, estimatedMinor: 1000);
    final item = (await shop.watchItems(l).first).singleWhere((i) => i.id == b);
    expect(item.estimatedMinor, 1000);
  });

  test('often bought lists frequent items not already open in the list', () async {
    final l1 = await shop.createList('a');
    for (final n in ['doodh', 'doodh', 'doodh', 'anday', 'anday', 'aloo']) {
      await shop.addItem(l1, n);
    }
    final l2 = await shop.createList('b');
    await shop.addItem(l2, 'Anday');
    final f = await shop.frequentItems(l2);
    expect(f.first, 'doodh');
    expect(f.map((e) => e.toLowerCase()), isNot(contains('anday')));
    expect(f.map((e) => e.toLowerCase()), contains('aloo'));
  });
}
