import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/core/money.dart';
import 'package:zahi_life/features/backup/backup_service.dart';
import 'package:zahi_life/features/documents/documents_repository.dart';
import 'package:zahi_life/features/finance/finance_repository.dart';
import 'package:zahi_life/features/notes/notes_repository.dart';
import 'package:zahi_life/features/records/records_repository.dart';
import 'package:zahi_life/features/reminders/reminder_repository.dart';

import '../support/test_db.dart';

void main() {
  late Directory dir;
  final key = List<int>.generate(32, (i) => 255 - i);
  setUp(() async => dir = await Directory.systemTemp.createTemp('zl_backup'));
  tearDown(() => dir.delete(recursive: true));

  test('backup on one phone restores everything on another, including documents', () async {
    final a = openTestDb();
    addTearDown(a.close);
    final fin = FinanceRepository(a);
    await fin.addTransaction(kind: 'expense', amountMinor: Money.toMinor(1500, 'PKR'), currency: 'PKR', categoryId: 'cat_fuel', note: 'petrol');
    final notes = NotesRepository(a);
    await notes.save(title: 'Secret plan', body: 'buy a plot');
    final records = RecordsRepository(a, ReminderRepository(a));
    final docs = DocumentsRepository(a, records, baseDir: () async => dir, loadKey: () async => key);
    await docs.add(title: 'Passport', category: 'identity', bytes: Uint8List.fromList([1, 2, 3, 4]), mimeType: 'image/png', extension: 'png');

    final svc = BackupService(a, appVersion: 'test', dataDir: () async => dir, loadFileKey: () async => key);
    final file = await svc.create('long password 1', iterations: 20000);
    expect(utf8.decode(file, allowMalformed: true).contains('buy a plot'), isFalse, reason: 'backup is encrypted');
    expect(await a.select(a.backups).get(), hasLength(1));

    // A different phone: new database, new folder, new device key.
    final b = openTestDb();
    addTearDown(b.close);
    final dir2 = await Directory.systemTemp.createTemp('zl_backup2');
    addTearDown(() => dir2.delete(recursive: true));
    final key2 = List<int>.filled(32, 9);
    final svc2 = BackupService(b, appVersion: 'test', dataDir: () async => dir2, loadFileKey: () async => key2);

    await expectLater(svc2.inspect(file, 'wrong password'), throwsA(isA<BackupException>().having((e) => e.code, 'code', 'wrong_password')));
    final preview = await svc2.inspect(file, 'long password 1');
    expect(preview.counts['transactions'], 1);
    expect(preview.counts['notes'], 1);
    expect(preview.fileCount, 1);

    // Nothing changed until restore is called.
    expect(await b.select(b.notes).get(), isEmpty);
    final safety = await svc2.restore(preview);
    expect(await File(safety).exists(), isTrue);

    expect((await b.select(b.notes).get()).single.body, 'buy a plot');
    expect((await b.select(b.transactions).get()).single.note, 'petrol');
    final docs2 = DocumentsRepository(b, RecordsRepository(b, ReminderRepository(b)), baseDir: () async => dir2, loadKey: () async => key2);
    final d = (await docs2.watch().first).single;
    expect(await docs2.readBytes(d), [1, 2, 3, 4]);
  });

  test('rejects weak passwords, foreign files and unknown tables or columns', () async {
    final db = openTestDb();
    addTearDown(db.close);
    final svc = BackupService(db, appVersion: 'test', dataDir: () async => dir, loadFileKey: () async => key);
    expect(() => svc.create('short'), throwsA(isA<BackupException>()));
    await expectLater(svc.inspect(utf8.encode('hello world, not a backup file'), 'whatever1'), throwsA(isA<BackupException>()));

    Map<String, Object?> base() => {
          'format': backupFormat,
          'formatVersion': 1,
          'schemaVersion': 1,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'tables': <String, Object?>{'notes': <Object?>[]},
          'files': <String, Object?>{},
        };
    expect(svc.validate(base()).recordCount, 0);
    expect(() => svc.validate({...base(), 'tables': {'evil_table': []}}), throwsA(isA<BackupException>()));
    expect(
        () => svc.validate({
              ...base(),
              'tables': {
                'notes': [
                  {'id': 'x', 'drop_everything': 1}
                ]
              }
            }),
        throwsA(isA<BackupException>()));
    expect(() => svc.validate({...base(), 'schemaVersion': 99}),
        throwsA(isA<BackupException>().having((e) => e.code, 'code', 'newer_version')));
    expect(() => svc.validate({...base(), 'files': {'../../etc/passwd': 'AA=='}}), throwsA(isA<BackupException>()));
  });
}
