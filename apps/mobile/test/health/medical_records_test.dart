import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/app/providers.dart';
import 'package:zahi_life/features/health/medical_records.dart';

import '../support/test_db.dart';

void main() {
  final book = MedicalBook(
    people: const [HealthPerson(id: 'me', name: '', blood: 'O+'), HealthPerson(id: 'p2', name: 'Ammi')],
    records: [
      MedicalRecord(id: 'a', type: 'report', title: 'Blood test', date: DateTime(2026, 12, 1), documentIds: const ['doc1']),
      MedicalRecord(id: 'b', type: 'vaccine', title: 'Polio', date: DateTime(2026, 12, 10)),
      MedicalRecord(id: 'c', type: 'report', title: 'X-ray', date: DateTime(2026, 11, 1), personId: 'p2', place: 'City Hospital'),
    ],
  );

  test('round trip keeps everything', () {
    final b = MedicalBook.fromJson(book.toJson());
    expect(b.toJson(), book.toJson());
  });

  test('lists are newest first and filtered by person, type and text', () {
    expect(book.list(personId: 'me').map((r) => r.id), ['b', 'a']);
    expect(book.list(type: 'report').map((r) => r.id), ['a', 'c']);
    expect(book.list(query: 'city').map((r) => r.id), ['c']);
  });

  test('broken data is skipped; "me" always exists', () {
    final b = MedicalBook.fromJson({
      'people': [{'id': 'x'}, 3, {'id': 'p', 'name': 'Ali', 'blood': 'Z+'}],
      'records': [{'id': 'r'}, {'id': 'q', 'title': 'T', 'date': '2026-01-01', 'type': 'weird', 'personId': 'gone'}, {'id': 's', 'title': 'T', 'date': '2026-01-01', 'type': 'weird'}],
    });
    expect(b.people.map((p) => p.id), ['me', 'p']);
    expect(b.person('p').blood, isNull);
    expect(b.records.single.type, 'other');
  });

  test('a next date makes one reminder; editing replaces it and deleting removes it', () async {
    final db = openTestDb();
    final c = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
    addTearDown(() async {
      c.dispose();
      await db.close();
    });
    final n = c.read(medicalBookProvider.notifier);
    final due = DateTime.now().add(const Duration(days: 20));
    MedicalRecord rec(DateTime? d) => MedicalRecord(id: 'r', type: 'vaccine', title: 'Dose', date: DateTime(2026), nextDue: d);
    await n.saveRecord(rec(due), reminderTitle: 'Medical: Dose');
    final repo = c.read(reminderRepoProvider);
    expect((await repo.activeReminders()).single.title, 'Medical: Dose');
    await n.saveRecord(rec(due.add(const Duration(days: 5))), reminderTitle: 'Medical: Dose');
    expect((await repo.activeReminders()).length, 1);
    expect(c.read(medicalBookProvider).value!.records.length, 1);
    await n.deleteRecord('r');
    expect(await repo.activeReminders(), isEmpty);
  });
}
