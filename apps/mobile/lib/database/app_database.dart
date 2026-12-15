import 'package:drift/drift.dart';

import '../core/ids.dart';

part 'app_database.g.dart';

/// Central local database. Schema lives in `schema.drift` so it doubles as
/// documentation. Every upgrade must be additive: never drop user data.
@DriftDatabase(include: {'schema.drift'})
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Bump this and add a step in [_upgrade] for every schema change.
  static const int currentSchemaVersion = 1;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await seedDefaults();
        },
        onUpgrade: (m, from, to) async {
          await transaction(() async {
            for (var v = from; v < to; v++) {
              await _upgrade(m, v, v + 1);
            }
          });
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          if (details.hadUpgrade) {
            await insertAudit('db_upgrade', meta: '${details.versionBefore}->${details.versionNow}');
          }
        },
      );

  /// Step-wise, additive migrations. Example for a future v2:
  /// `if (to == 2) await m.addColumn(tasks, tasks.someNewColumn);`
  Future<void> _upgrade(Migrator m, int from, int to) async {
    switch (to) {
      default:
        throw StateError('No migration defined from $from to $to');
    }
  }

  /// Default categories, a cash wallet and a few task categories.
  Future<void> seedDefaults({String currency = 'PKR'}) async {
    final now = DateTime.now();
    await batch((b) {
      const expense = [
        'food', 'groceries', 'transport', 'fuel', 'bills', 'health', 'education',
        'shopping', 'rent', 'family', 'charity', 'entertainment', 'other_expense'
      ];
      const income = ['salary', 'business', 'gift', 'other_income'];
      for (final c in expense) {
        b.insert(
            transactionCategories,
            TransactionCategoriesCompanion.insert(
                id: 'cat_$c', name: c, kind: 'expense', isSystem: const Value(true), createdAt: now, updatedAt: now),
            mode: InsertMode.insertOrIgnore);
      }
      for (final c in income) {
        b.insert(
            transactionCategories,
            TransactionCategoriesCompanion.insert(
                id: 'cat_$c', name: c, kind: 'income', isSystem: const Value(true), createdAt: now, updatedAt: now),
            mode: InsertMode.insertOrIgnore);
      }
      b.insert(
          financialAccounts,
          FinancialAccountsCompanion.insert(
              id: 'acc_cash', name: 'Cash', currency: currency, createdAt: now, updatedAt: now),
          mode: InsertMode.insertOrIgnore);
      for (final t in ['personal', 'work', 'home', 'study']) {
        b.insert(taskCategories,
            TaskCategoriesCompanion.insert(id: 'tcat_$t', name: t, createdAt: now, updatedAt: now),
            mode: InsertMode.insertOrIgnore);
      }
    });
  }

  /// Deletes every row in every table (user asked to erase all data), then
  /// restores the default categories and cash wallet.
  Future<void> wipeAllData({String currency = 'PKR'}) async {
    await customStatement('PRAGMA foreign_keys = OFF');
    try {
      await transaction(() async {
        for (final t in allTables) {
          await delete(t).go();
        }
      });
    } finally {
      await customStatement('PRAGMA foreign_keys = ON');
    }
    await seedDefaults(currency: currency);
  }

  Future<void> insertAudit(String event, {String? entity, String? entityId, String? meta}) {
    return into(auditEvents).insert(AuditEventsCompanion.insert(
        id: newId(), event: event, entity: Value(entity), entityId: Value(entityId), meta: Value(meta),
        occurredAt: DateTime.now()));
  }

  /// Names of every user-data table, used by backup/restore and data deletion.
  List<TableInfo> get userTables => allTables.whereType<TableInfo>().toList();
}
