import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/database/app_database.dart';

void main() {
  test('database file is encrypted with the key (SQLite3MultipleCiphers)', () async {
    final dir = await Directory.systemTemp.createTemp('zl_enc');
    final file = File('${dir.path}/t.db');
    final db = AppDatabase(NativeDatabase(file, setup: (raw) => raw.execute("PRAGMA key = 'test-key-123'")));
    await db.customStatement("INSERT INTO settings (key, value, updated_at) VALUES ('probe', 'secret-value-xyz', 0)");
    await db.close();

    final bytes = await file.readAsBytes();
    expect(String.fromCharCodes(bytes).contains('SQLite format 3'), isFalse, reason: 'plain SQLite header found');
    expect(String.fromCharCodes(bytes).contains('secret-value-xyz'), isFalse);

    // Opens again with the same key.
    final again = AppDatabase(NativeDatabase(file, setup: (raw) => raw.execute("PRAGMA key = 'test-key-123'")));
    final row = await again.customSelect("SELECT value FROM settings WHERE key = 'probe'").getSingle();
    expect(row.read<String>('value'), 'secret-value-xyz');
    await again.close();

    // A wrong key cannot read it.
    final wrong = AppDatabase(NativeDatabase(file, setup: (raw) => raw.execute("PRAGMA key = 'wrong'")));
    expect(() => wrong.customSelect('SELECT COUNT(*) FROM settings').get(), throwsA(anything));
    await wrong.close().catchError((_) {});
    await dir.delete(recursive: true);
  });
}
