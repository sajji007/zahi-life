import 'package:drift/drift.dart';

import '../../core/ids.dart';
import '../../database/app_database.dart';
import '../finance/finance_repository.dart';
import 'shopping_categories.dart';

class ListTotals {
  ListTotals(this.estimatedMinor, this.actualMinor, this.itemCount, this.purchasedCount);
  final int estimatedMinor;
  final int actualMinor;
  final int itemCount;
  final int purchasedCount;
}

class ShoppingRepository {
  ShoppingRepository(this.db, this.finance);
  final AppDatabase db;
  final FinanceRepository finance;

  static const groceryTemplate = ['atta', 'rice', 'sugar', 'cooking oil', 'milk', 'eggs', 'tea', 'lentils', 'vegetables', 'fruit'];

  Future<String> createList(String name, {String? placeId, bool isTemplate = false, String? recurrence}) async {
    if (name.trim().isEmpty) throw ArgumentError('name');
    final id = newId();
    final now = DateTime.now();
    await db.into(db.shoppingLists).insert(ShoppingListsCompanion.insert(
        id: id, name: name.trim(), placeId: Value(placeId), isTemplate: Value(isTemplate), recurrence: Value(recurrence),
        createdAt: now, updatedAt: now));
    return id;
  }

  /// Returns the default list, creating it on first use.
  Future<String> defaultListId() async {
    final existing = await (db.select(db.shoppingLists)
          ..where((l) => l.isArchived.equals(false) & l.isTemplate.equals(false))
          ..orderBy([(l) => OrderingTerm.asc(l.createdAt)])
          ..limit(1))
        .getSingleOrNull();
    return existing?.id ?? await createList('Shopping');
  }

  Stream<List<ShoppingListRow>> watchLists({bool templates = false, bool archived = false}) => (db.select(db.shoppingLists)
        ..where((l) => l.isTemplate.equals(templates) & l.isArchived.equals(archived))
        ..orderBy([(l) => OrderingTerm.desc(l.updatedAt)]))
      .watch();

  Future<void> renameList(String id, String name) => (db.update(db.shoppingLists)..where((l) => l.id.equals(id)))
      .write(ShoppingListsCompanion(name: Value(name.trim()), updatedAt: Value(DateTime.now())));
  Future<void> linkPlace(String id, String? placeId) =>
      (db.update(db.shoppingLists)..where((l) => l.id.equals(id))).write(ShoppingListsCompanion(placeId: Value(placeId)));
  Future<void> archiveList(String id, [bool archived = true]) =>
      (db.update(db.shoppingLists)..where((l) => l.id.equals(id))).write(ShoppingListsCompanion(isArchived: Value(archived)));
  Future<void> deleteList(String id) => (db.delete(db.shoppingLists)..where((l) => l.id.equals(id))).go();

  Future<String> addItem(String listId, String name,
      {double quantity = 1, String? unit, int? estimatedMinor, String? category, int priority = 1}) async {
    if (name.trim().isEmpty) throw ArgumentError('name');
    if (quantity <= 0) throw ArgumentError('quantity');
    category ??= guessShoppingCategory(name);
    if (estimatedMinor == null) {
      final unitPrice = await lastUnitPrice(name);
      if (unitPrice != null) estimatedMinor = (unitPrice * quantity).round();
    }
    final id = newId();
    final now = DateTime.now();
    final pos = await _nextPosition(listId);
    await db.into(db.shoppingItems).insert(ShoppingItemsCompanion.insert(
        id: id, listId: listId, name: name.trim(), quantity: Value(quantity), unit: Value(unit),
        estimatedMinor: Value(estimatedMinor), category: Value(category), priority: Value(priority), position: Value(pos),
        createdAt: now, updatedAt: now));
    await _touch(listId);
    return id;
  }

  /// Price for one of [name], from the newest earlier item with the same name
  /// (the price paid if known, else the estimate). Null if never bought.
  Future<int?> lastUnitPrice(String name) async {
    final rows = await db.customSelect(
      'SELECT quantity, actual_minor, estimated_minor FROM shopping_items '
      'WHERE lower(trim(name)) = lower(trim(?)) AND (actual_minor IS NOT NULL OR estimated_minor IS NOT NULL) '
      'ORDER BY updated_at DESC LIMIT 1',
      variables: [Variable.withString(name)],
    ).get();
    if (rows.isEmpty) return null;
    final r = rows.first;
    final q = (r.data['quantity'] as num?)?.toDouble() ?? 1;
    final m = r.readNullable<int>('actual_minor') ?? r.readNullable<int>('estimated_minor');
    if (m == null || q <= 0) return null;
    return (m / q).round();
  }

  /// Items the user adds most often across all lists, most frequent first,
  /// leaving out those already open in [listId].
  Future<List<String>> frequentItems(String listId, {int limit = 12}) async {
    final rows = await db.customSelect(
      'SELECT max(name) AS name, count(*) AS n FROM shopping_items '
      'WHERE lower(trim(name)) NOT IN (SELECT lower(trim(name)) FROM shopping_items WHERE list_id = ? AND purchased = 0) '
      'GROUP BY lower(trim(name)) HAVING count(*) >= 1 ORDER BY n DESC, max(updated_at) DESC LIMIT ?',
      variables: [Variable.withString(listId), Variable.withInt(limit)],
    ).get();
    return [for (final r in rows) r.read<String>('name')];
  }

  Future<int> _nextPosition(String listId) async {
    final r = await db.customSelect('SELECT COALESCE(MAX(position),-1)+1 AS p FROM shopping_items WHERE list_id = ?',
        variables: [Variable.withString(listId)]).getSingle();
    return r.read<int>('p');
  }

  Future<void> _touch(String listId) => (db.update(db.shoppingLists)..where((l) => l.id.equals(listId)))
      .write(ShoppingListsCompanion(updatedAt: Value(DateTime.now())));

  Stream<List<ShoppingItemRow>> watchItems(String listId) => (db.select(db.shoppingItems)
        ..where((i) => i.listId.equals(listId))
        ..orderBy([(i) => OrderingTerm.asc(i.purchased), (i) => OrderingTerm.desc(i.priority), (i) => OrderingTerm.asc(i.position)]))
      .watch();

  Future<void> updateItem(ShoppingItemRow item) =>
      db.update(db.shoppingItems).replace(item.copyWith(updatedAt: DateTime.now()));

  Future<void> setPurchased(String itemId, bool purchased, {int? actualMinor}) =>
      (db.update(db.shoppingItems)..where((i) => i.id.equals(itemId))).write(ShoppingItemsCompanion(
        purchased: Value(purchased),
        purchasedAt: Value(purchased ? DateTime.now() : null),
        actualMinor: actualMinor == null ? const Value.absent() : Value(actualMinor),
        updatedAt: Value(DateTime.now()),
      ));

  Future<void> deleteItem(String itemId) => (db.delete(db.shoppingItems)..where((i) => i.id.equals(itemId))).go();

  Future<ListTotals> totals(String listId) async {
    final items = await (db.select(db.shoppingItems)..where((i) => i.listId.equals(listId))).get();
    var est = 0, act = 0;
    for (final i in items) {
      est += i.estimatedMinor ?? 0;
      act += i.actualMinor ?? 0;
    }
    return ListTotals(est, act, items.length, items.where((i) => i.purchased).length);
  }

  /// Copies a template (or any list) into a fresh list.
  Future<String> instantiate(String sourceListId, {String? name}) async {
    return db.transaction(() async {
      final src = await (db.select(db.shoppingLists)..where((l) => l.id.equals(sourceListId))).getSingle();
      final id = await createList(name ?? src.name, placeId: src.placeId);
      final items = await (db.select(db.shoppingItems)..where((i) => i.listId.equals(sourceListId))).get();
      for (final i in items) {
        await addItem(id, i.name, quantity: i.quantity, unit: i.unit, estimatedMinor: i.estimatedMinor, category: i.category, priority: i.priority);
      }
      return id;
    });
  }

  Future<String> createGroceryTemplate() async {
    return db.transaction(() async {
      final id = await createList('Monthly grocery', isTemplate: true);
      for (final n in groceryTemplate) {
        await addItem(id, n, category: 'groceries');
      }
      return id;
    });
  }

  /// Purchased items that have an actual price and are not yet recorded.
  Future<List<ShoppingItemRow>> unrecordedPurchases(String listId) => (db.select(db.shoppingItems)
        ..where((i) => i.listId.equals(listId) & i.purchased.equals(true) & i.actualMinor.isNotNull() & i.transactionId.isNull()))
      .get();

  /// Converts confirmed purchases into ONE expense. Items already linked to a
  /// transaction are skipped, so running this twice never double-counts.
  Future<String?> recordPurchasesAsExpense(String listId, {required String currency, String accountId = 'acc_cash'}) async {
    return db.transaction(() async {
      final items = await unrecordedPurchases(listId);
      if (items.isEmpty) return null;
      final list = await (db.select(db.shoppingLists)..where((l) => l.id.equals(listId))).getSingle();
      final total = items.fold<int>(0, (s, i) => s + (i.actualMinor ?? 0));
      if (total <= 0) return null;
      final ref = '$listId:${items.map((i) => i.id).join(',')}';
      final txnId = await finance.addTransaction(
        kind: 'expense',
        amountMinor: total,
        currency: currency,
        accountId: accountId,
        categoryId: 'cat_groceries',
        note: '${list.name}: ${items.map((i) => i.name).join(', ')}',
        source: 'shopping',
        sourceRef: ref,
      );
      for (final i in items) {
        await (db.update(db.shoppingItems)..where((x) => x.id.equals(i.id))).write(ShoppingItemsCompanion(transactionId: Value(txnId)));
      }
      return txnId;
    });
  }

  Future<String> shareText(String listId) async {
    final list = await (db.select(db.shoppingLists)..where((l) => l.id.equals(listId))).getSingle();
    final items = await (db.select(db.shoppingItems)..where((i) => i.listId.equals(listId))).get();
    final lines = items.map((i) {
      final q = i.quantity == i.quantity.roundToDouble() ? i.quantity.toInt().toString() : i.quantity.toString();
      return '${i.purchased ? '☑' : '☐'} ${i.name} ($q${i.unit == null ? '' : ' ${i.unit}'})';
    });
    return '${list.name}\n${lines.join('\n')}';
  }

  Future<int> openItemCount() async {
    final r = await db.customSelect(
        'SELECT COUNT(*) AS c FROM shopping_items i JOIN shopping_lists l ON l.id = i.list_id '
        'WHERE i.purchased = 0 AND l.is_archived = 0 AND l.is_template = 0',
        readsFrom: {db.shoppingItems, db.shoppingLists}).getSingle();
    return r.read<int>('c');
  }
}
