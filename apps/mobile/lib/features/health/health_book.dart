import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/ids.dart';

/// A doctor or clinic the user visits. Stored only on the phone (inside the
/// encrypted database) and included in backups.
class Doctor {
  const Doctor({required this.id, required this.name, this.specialty, this.clinic, this.phone, this.notes});
  final String id;
  final String name;
  final String? specialty;
  final String? clinic;
  final String? phone;
  final String? notes;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'specialty': specialty, 'clinic': clinic, 'phone': phone, 'notes': notes};

  static Doctor? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], name = j['name'];
    if (id is! String || name is! String || name.trim().isEmpty) return null;
    String? s(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    return Doctor(id: id, name: name.trim(), specialty: s(j['specialty']), clinic: s(j['clinic']), phone: s(j['phone']), notes: s(j['notes']));
  }
}

class Appointment {
  const Appointment({required this.id, required this.at, this.doctorId, this.title, this.notes, this.reminderId, this.done = false});
  final String id;
  final DateTime at;
  final String? doctorId;
  final String? title;
  final String? notes;
  final String? reminderId;
  final bool done;

  Appointment copyWith({bool? done}) =>
      Appointment(id: id, at: at, doctorId: doctorId, title: title, notes: notes, reminderId: reminderId, done: done ?? this.done);

  Map<String, Object?> toJson() => {
        'id': id,
        'at': at.toIso8601String(),
        'doctorId': doctorId,
        'title': title,
        'notes': notes,
        'reminderId': reminderId,
        'done': done,
      };

  static Appointment? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'];
    final at = j['at'] is String ? DateTime.tryParse(j['at'] as String) : null;
    if (id is! String || at == null) return null;
    String? s(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    return Appointment(
      id: id,
      at: at,
      doctorId: s(j['doctorId']),
      title: s(j['title']),
      notes: s(j['notes']),
      reminderId: s(j['reminderId']),
      done: j['done'] == true,
    );
  }
}

class HealthBook {
  const HealthBook({this.doctors = const [], this.appointments = const []});
  final List<Doctor> doctors;
  final List<Appointment> appointments;

  Doctor? doctor(String? id) {
    for (final d in doctors) {
      if (d.id == id) return d;
    }
    return null;
  }

  List<Appointment> upcoming(DateTime now) =>
      [for (final a in appointments) if (!a.done && a.at.isAfter(now.subtract(const Duration(hours: 2)))) a]..sort((a, b) => a.at.compareTo(b.at));

  List<Appointment> past(DateTime now) =>
      [for (final a in appointments) if (a.done || !a.at.isAfter(now.subtract(const Duration(hours: 2)))) a]..sort((a, b) => b.at.compareTo(a.at));

  Map<String, Object?> toJson() => {
        'doctors': [for (final d in doctors) d.toJson()],
        'appointments': [for (final a in appointments) a.toJson()],
      };

  factory HealthBook.fromJson(Object? j) {
    if (j is! Map) return const HealthBook();
    return HealthBook(
      doctors: [if (j['doctors'] is List) for (final d in j['doctors'] as List) ?Doctor.fromJson(d)],
      appointments: [if (j['appointments'] is List) for (final a in j['appointments'] as List) ?Appointment.fromJson(a)],
    );
  }
}

class HealthBookNotifier extends AsyncNotifier<HealthBook> {
  static const key = 'health_book';

  @override
  Future<HealthBook> build() async {
    final raw = await ref.read(settingsRepoProvider).getRaw(key);
    if (raw == null) return const HealthBook();
    try {
      return HealthBook.fromJson(jsonDecode(raw));
    } catch (_) {
      return const HealthBook();
    }
  }

  Future<void> _change(HealthBook Function(HealthBook b) f) async {
    await future; // never save over data that has not been read yet
    final next = f(state.requireValue);
    state = AsyncData(next);
    await ref.read(settingsRepoProvider).setRaw(key, jsonEncode(next.toJson()));
  }

  Future<void> saveDoctor(Doctor d) => _change((b) => HealthBook(
        doctors: [for (final x in b.doctors) if (x.id != d.id) x, d]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
        appointments: b.appointments,
      ));

  Future<void> deleteDoctor(String id) => _change((b) => HealthBook(
        doctors: [for (final x in b.doctors) if (x.id != id) x],
        appointments: b.appointments,
      ));

  /// Adds an appointment and a reminder for it (a day before and two hours
  /// before), so it shows with the user's other reminders.
  Future<void> addAppointment({required DateTime at, String? doctorId, String? title, String? notes, required String reminderTitle}) async {
    String? reminderId;
    if (at.isAfter(DateTime.now())) {
      reminderId = await ref.read(reminderRepoProvider).create(
            title: reminderTitle,
            startAt: at,
            notes: notes,
            kind: 'appointment',
            alertOffsets: const [24 * 60, 120],
            linkedEntity: 'health_appointment',
          );
      await ref.read(reminderSchedulerProvider).sync();
    }
    final a = Appointment(id: newId(), at: at, doctorId: doctorId, title: title, notes: notes, reminderId: reminderId);
    await _change((b) => HealthBook(doctors: b.doctors, appointments: [...b.appointments, a]));
  }

  Future<void> setDone(String id, bool done) => _change((b) => HealthBook(
        doctors: b.doctors,
        appointments: [for (final a in b.appointments) a.id == id ? a.copyWith(done: done) : a],
      ));

  Future<void> deleteAppointment(String id) async {
    final a = (await future).appointments.where((x) => x.id == id).firstOrNull;
    if (a?.reminderId != null) {
      await ref.read(reminderRepoProvider).softDelete(a!.reminderId!);
      await ref.read(reminderSchedulerProvider).sync();
    }
    await _change((b) => HealthBook(doctors: b.doctors, appointments: [for (final x in b.appointments) if (x.id != id) x]));
  }
}

final healthBookProvider = AsyncNotifierProvider<HealthBookNotifier, HealthBook>(HealthBookNotifier.new);

/// Phone numbers made safe for a tel: link (digits, + only).
String? dialable(String? phone) {
  if (phone == null) return null;
  final d = phone.replaceAll(RegExp(r'[^0-9+]'), '');
  return d.length >= 3 ? d : null;
}
