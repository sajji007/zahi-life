import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/ids.dart';

/// Kinds of medical record. Keys are stored; labels are translated on screen.
const medicalTypes = ['report', 'prescription', 'vaccine', 'visit', 'procedure', 'other'];

const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

String? _s(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
DateTime? _d(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// One person whose records are kept: the user ("me") or a family member.
/// The fields make up the emergency card.
class HealthPerson {
  const HealthPerson({
    required this.id,
    required this.name,
    this.blood,
    this.allergies,
    this.conditions,
    this.medicines,
    this.contactName,
    this.contactPhone,
  });

  static const meId = 'me';

  final String id;
  final String name; // empty for "me" until the user writes a name
  final String? blood;
  final String? allergies;
  final String? conditions;
  final String? medicines;
  final String? contactName;
  final String? contactPhone;

  bool get isMe => id == meId;
  bool get hasCard =>
      blood != null || allergies != null || conditions != null || medicines != null || contactName != null || contactPhone != null;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'blood': blood,
        'allergies': allergies,
        'conditions': conditions,
        'medicines': medicines,
        'contactName': contactName,
        'contactPhone': contactPhone,
      };

  static HealthPerson? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = _s(j['id']);
    if (id == null) return null;
    final name = _s(j['name']) ?? '';
    if (name.isEmpty && id != meId) return null;
    final blood = _s(j['blood']);
    return HealthPerson(
      id: id,
      name: name,
      blood: bloodGroups.contains(blood) ? blood : null,
      allergies: _s(j['allergies']),
      conditions: _s(j['conditions']),
      medicines: _s(j['medicines']),
      contactName: _s(j['contactName']),
      contactPhone: _s(j['contactPhone']),
    );
  }
}

/// A report, prescription, vaccine or visit. Only what the user writes; the
/// app never reads meaning into it.
class MedicalRecord {
  const MedicalRecord({
    required this.id,
    required this.type,
    required this.title,
    required this.date,
    this.personId = HealthPerson.meId,
    this.doctorId,
    this.place,
    this.notes,
    this.documentIds = const [],
    this.nextDue,
    this.reminderId,
  });

  final String id;
  final String type;
  final String title;
  final DateTime date;
  final String personId;
  final String? doctorId;
  final String? place;
  final String? notes;

  /// Files in the encrypted document locker.
  final List<String> documentIds;

  /// Next dose, test or visit. A reminder is made for it.
  final DateTime? nextDue;
  final String? reminderId;

  MedicalRecord withReminder(String? id) => MedicalRecord(
        id: this.id,
        type: type,
        title: title,
        date: date,
        personId: personId,
        doctorId: doctorId,
        place: place,
        notes: notes,
        documentIds: documentIds,
        nextDue: nextDue,
        reminderId: id,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'date': date.toIso8601String(),
        'personId': personId,
        'doctorId': doctorId,
        'place': place,
        'notes': notes,
        'documentIds': documentIds,
        'nextDue': nextDue?.toIso8601String(),
        'reminderId': reminderId,
      };

  static MedicalRecord? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = _s(j['id']), title = _s(j['title']), date = _d(j['date']);
    if (id == null || title == null || date == null) return null;
    return MedicalRecord(
      id: id,
      type: medicalTypes.contains(j['type']) ? j['type'] as String : 'other',
      title: title,
      date: date,
      personId: _s(j['personId']) ?? HealthPerson.meId,
      doctorId: _s(j['doctorId']),
      place: _s(j['place']),
      notes: _s(j['notes']),
      documentIds: [
        if (j['documentIds'] is List)
          for (final d in j['documentIds'] as List)
            if (d is String && d.isNotEmpty) d,
      ],
      nextDue: _d(j['nextDue']),
      reminderId: _s(j['reminderId']),
    );
  }
}

class MedicalBook {
  const MedicalBook({this.people = const [HealthPerson(id: HealthPerson.meId, name: '')], this.records = const []});
  final List<HealthPerson> people;
  final List<MedicalRecord> records;

  HealthPerson person(String id) => people.firstWhere((p) => p.id == id, orElse: () => people.first);

  /// Newest first, optionally for one person, one type and a search text.
  List<MedicalRecord> list({String? personId, String? type, String query = ''}) {
    final q = query.trim().toLowerCase();
    bool hit(String? s) => s != null && s.toLowerCase().contains(q);
    return [
      for (final r in records)
        if ((personId == null || r.personId == personId) &&
            (type == null || r.type == type) &&
            (q.isEmpty || hit(r.title) || hit(r.place) || hit(r.notes)))
          r,
    ]..sort((a, b) => b.date.compareTo(a.date));
  }

  Map<String, Object?> toJson() => {
        'people': [for (final p in people) p.toJson()],
        'records': [for (final r in records) r.toJson()],
      };

  factory MedicalBook.fromJson(Object? j) {
    if (j is! Map) return const MedicalBook();
    final people = [if (j['people'] is List) for (final p in j['people'] as List) ?HealthPerson.fromJson(p)];
    if (!people.any((p) => p.isMe)) people.insert(0, const HealthPerson(id: HealthPerson.meId, name: ''));
    final ids = {for (final p in people) p.id};
    return MedicalBook(
      people: people,
      records: [
        if (j['records'] is List)
          for (final r in j['records'] as List)
            if (MedicalRecord.fromJson(r) case final x? when ids.contains(x.personId)) x,
      ],
    );
  }
}

class MedicalBookNotifier extends AsyncNotifier<MedicalBook> {
  static const key = 'medical_book';

  @override
  Future<MedicalBook> build() async {
    final raw = await ref.read(settingsRepoProvider).getRaw(key);
    if (raw == null) return const MedicalBook();
    try {
      return MedicalBook.fromJson(jsonDecode(raw));
    } catch (_) {
      return const MedicalBook();
    }
  }

  Future<void> _change(MedicalBook Function(MedicalBook b) f) async {
    await future; // never save over data that has not been read yet
    final next = f(state.requireValue);
    state = AsyncData(next);
    await ref.read(settingsRepoProvider).setRaw(key, jsonEncode(next.toJson()));
  }

  Future<void> savePerson(HealthPerson p) => _change((b) => MedicalBook(
        people: b.people.any((x) => x.id == p.id) ? [for (final x in b.people) x.id == p.id ? p : x] : [...b.people, p],
        records: b.records,
      ));

  Future<void> _dropReminder(String? id) async {
    if (id == null) return;
    await ref.read(reminderRepoProvider).softDelete(id);
  }

  Future<void> _syncReminders() async {
    try {
      await ref.read(reminderSchedulerProvider).sync();
    } catch (_) {
      // scheduling problems show on the Reminders screen
    }
  }

  /// Deletes a family member and their records. "Me" cannot be deleted.
  Future<void> deletePerson(String id) async {
    if (id == HealthPerson.meId) return;
    final b = await future;
    for (final r in b.records.where((r) => r.personId == id)) {
      await _dropReminder(r.reminderId);
    }
    await _change((b) => MedicalBook(
          people: [for (final p in b.people) if (p.id != id) p],
          records: [for (final r in b.records) if (r.personId != id) r],
        ));
    await _syncReminders();
  }

  /// Saves a record. When [MedicalRecord.nextDue] is in the future a reminder
  /// is made for that day and the day before; an older one is replaced.
  Future<void> saveRecord(MedicalRecord r, {required String reminderTitle}) async {
    final b = await future;
    final old = b.records.where((x) => x.id == r.id).firstOrNull;
    await _dropReminder(old?.reminderId);
    String? reminderId;
    final due = r.nextDue;
    if (due != null) {
      final at = DateTime(due.year, due.month, due.day, 9);
      if (at.isAfter(DateTime.now())) {
        reminderId = await ref.read(reminderRepoProvider).create(
              title: reminderTitle,
              startAt: at,
              kind: 'appointment',
              alertOffsets: const [0, 24 * 60],
              linkedEntity: 'medical_record',
              linkedId: r.id,
            );
      }
    }
    final saved = r.withReminder(reminderId);
    await _change((b) => MedicalBook(
          people: b.people,
          records: [for (final x in b.records) if (x.id != r.id) x, saved],
        ));
    await _syncReminders();
  }

  Future<void> deleteRecord(String id) async {
    final b = await future;
    await _dropReminder(b.records.where((x) => x.id == id).firstOrNull?.reminderId);
    await _change((b) => MedicalBook(people: b.people, records: [for (final x in b.records) if (x.id != id) x]));
    await _syncReminders();
  }

  static String newPersonId() => newId();
}

final medicalBookProvider = AsyncNotifierProvider<MedicalBookNotifier, MedicalBook>(MedicalBookNotifier.new);
