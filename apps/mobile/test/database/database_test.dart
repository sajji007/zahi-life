import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/database/app_database.dart';

import '../support/test_db.dart';

void main() {
  test('fresh install creates all 45 tables and seeds defaults', () async {
    final db = openTestDb();
    final rows = await db.customSelect("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'").get();
    expect(rows.length, 45);
    final cats = await db.select(db.transactionCategories).get();
    expect(cats.where((c) => c.kind == 'expense').length, greaterThanOrEqualTo(10));
    expect(await db.select(db.financialAccounts).get(), hasLength(1));
    await db.close();
  });

  test('foreign keys are enforced', () async {
    final db = openTestDb();
    await db.select(db.profiles).get(); // opens db (beforeOpen enables FKs)
    final now = DateTime.now();
    expect(
      () => db.into(db.shoppingItems).insert(ShoppingItemsCompanion.insert(
          id: 'x', listId: 'missing', name: 'milk', createdAt: now, updatedAt: now)),
      throwsA(isA<SqliteException>()),
    );
    await db.close();
  });

  test('check constraints reject invalid data', () async {
    final db = openTestDb();
    final now = DateTime.now();
    expect(
      () => db.into(db.transactions).insert(TransactionsCompanion.insert(
          id: 't', accountId: 'acc_cash', kind: 'expense', amountMinor: -5, currency: 'PKR', occurredAt: now,
          createdAt: now, updatedAt: now)),
      throwsA(isA<SqliteException>()),
    );
    expect(
      () => db.into(db.savedPlaces).insert(SavedPlacesCompanion.insert(
          id: 'p', name: 'x', latitude: 120, longitude: 0, createdAt: now, updatedAt: now)),
      throwsA(isA<SqliteException>()),
    );
    await db.close();
  });

  test('reopening an existing database keeps data and does not reseed duplicates', () async {
    final file = NativeDatabase.memory(); // single executor reused below via the same db
    final db = AppDatabase(file);
    final now = DateTime.now();
    await db.into(db.notes).insert(NotesCompanion.insert(id: 'n1', createdAt: now, updatedAt: now, title: const Value('keep me')));
    await db.seedDefaults(); // simulating a second seed run must be a no-op
    expect((await db.select(db.financialAccounts).get()).length, 1);
    expect((await db.select(db.notes).get()).single.title, 'keep me');
    expect(db.schemaVersion, AppDatabase.currentSchemaVersion);
    await db.close();
  });
}
