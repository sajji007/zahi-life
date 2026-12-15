import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/core/file_crypto.dart';
import 'package:zahi_life/features/documents/documents_repository.dart';
import 'package:zahi_life/features/records/records_repository.dart';
import 'package:zahi_life/features/reminders/reminder_repository.dart';

import '../support/test_db.dart';

void main() {
  late RecordsRepository records;
  setUp(() {
    final db = openTestDb();
    records = RecordsRepository(db, ReminderRepository(db));
  });
  tearDown(() => records.db.close());

  Future<List<String>> linkedTitles(String entity) async {
    final db = records.db;
    final rows = await (db.select(db.reminders)..where((r) => r.linkedEntity.equals(entity) & r.deletedAt.isNull())).get();
    return rows.map((r) => r.title).toList();
  }

  test('vehicle expiry dates create one reminder each and update cleanly', () async {
    final soon = DateTime.now().add(const Duration(days: 60));
    final id = await records.saveVehicle(name: 'Corolla', insuranceExpiry: soon, registrationExpiry: soon);
    expect(await linkedTitles('vehicle_insurance'), ['Insurance due: Corolla']);
    expect(await linkedTitles('vehicle_registration'), hasLength(1));
    // Saving again replaces, never duplicates; clearing a date removes it.
    await records.saveVehicle(id: id, name: 'Corolla', insuranceExpiry: soon);
    expect(await linkedTitles('vehicle_insurance'), hasLength(1));
    expect(await linkedTitles('vehicle_registration'), isEmpty);
    await records.deleteVehicle(id);
    expect(await linkedTitles('vehicle_insurance'), isEmpty);
  });

  test('past expiry dates schedule nothing', () async {
    await records.saveVehicle(name: 'Old bike', insuranceExpiry: DateTime(2020));
    expect(await linkedTitles('vehicle_insurance'), isEmpty);
  });

  test('service logs raise the odometer and give fuel average', () async {
    final id = await records.saveVehicle(name: 'Car', odometerKm: 1000);
    await records.addService(vehicleId: id, kind: 'fuel', occurredAt: DateTime(2026, 12, 1), odometerKm: 1000, liters: 30);
    await records.addService(vehicleId: id, kind: 'fuel', occurredAt: DateTime(2026, 12, 10), odometerKm: 1420, liters: 35, costMinor: 1000000);
    await records.addService(vehicleId: id, kind: 'service', occurredAt: DateTime(2026, 12, 11), odometerKm: 900);
    final v = await (records.db.select(records.db.vehicles)..where((x) => x.id.equals(id))).getSingle();
    expect(v.odometerKm, 1420, reason: 'a lower reading never lowers the odometer');
    final logs = await records.watchServices(id).first;
    expect(RecordsRepository.kmPerLiter(logs), closeTo(12, 0.001));
    expect(() => records.addService(vehicleId: id, kind: 'party', occurredAt: DateTime.now()), throwsArgumentError);
  });

  test('next birthday handles 29 February', () {
    expect(RecordsRepository.nextBirthday(DateTime(2000, 2, 29), DateTime(2026, 12, 15)), DateTime(2027, 2, 28, 9));
    expect(RecordsRepository.nextBirthday(DateTime(1990, 12, 20), DateTime(2026, 12, 15)), DateTime(2026, 12, 20, 9));
  });

  test('warranty cannot end before purchase', () async {
    expect(
        () => records.saveWarranty(itemName: 'Fridge', purchaseDate: DateTime(2026, 5), expiresAt: DateTime(2026, 1)), throwsArgumentError);
    final id = await records.saveWarranty(itemName: 'Fridge', expiresAt: DateTime.now().add(const Duration(days: 400)));
    expect(await linkedTitles('warranty'), ['Warranty ends: Fridge']);
    await records.deleteWarranty(id);
    expect(await linkedTitles('warranty'), isEmpty);
  });

  test('documents are stored encrypted and read back', () async {
    final dir = await Directory.systemTemp.createTemp('zl_docs');
    addTearDown(() => dir.delete(recursive: true));
    final key = List<int>.generate(32, (i) => i);
    final docs = DocumentsRepository(records.db, records, baseDir: () async => dir, loadKey: () async => key);
    final secret = Uint8List.fromList('ID 12345-6789012-3 secret text'.codeUnits);
    final id = await docs.add(title: 'CNIC', category: 'identity', bytes: secret, mimeType: 'text/plain', extension: 'txt');
    final row = (await docs.byId(id))!;
    expect(row.encrypted, isTrue);
    final onDisk = await File('${dir.path}/${row.filePath}').readAsBytes();
    expect(String.fromCharCodes(onDisk).contains('secret'), isFalse);
    expect(await docs.readBytes(row), secret);

    // Wrong key fails loudly rather than returning garbage.
    final other = DocumentsRepository(records.db, records, baseDir: () async => dir, loadKey: () async => List<int>.filled(32, 7));
    expect(() => other.readBytes(row), throwsA(isA<FileCryptoException>()));

    await docs.moveToTrash(id);
    expect(await docs.watch().first, isEmpty);
    await docs.restore(id);
    expect(await docs.watch().first, hasLength(1));
    await docs.deleteForever(id);
    expect(await File('${dir.path}/${row.filePath}').exists(), isFalse);
    expect(() => docs.add(title: 'x', category: 'nope'), throwsArgumentError);
  });
}
