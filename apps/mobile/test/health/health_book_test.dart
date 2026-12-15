import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/health/health_book.dart';

void main() {
  final now = DateTime(2026, 12, 15, 10);
  final book = HealthBook(
    doctors: const [Doctor(id: 'd1', name: 'Dr Amna', specialty: 'Heart', phone: '0300-1234567')],
    appointments: [
      Appointment(id: 'a1', at: DateTime(2026, 12, 20, 17), doctorId: 'd1'),
      Appointment(id: 'a2', at: DateTime(2026, 12, 1, 11), title: 'Blood test'),
      Appointment(id: 'a3', at: DateTime(2026, 12, 18, 9), done: true),
    ],
  );

  test('round trip keeps everything', () {
    final b = HealthBook.fromJson(book.toJson());
    expect(b.doctors.single.name, 'Dr Amna');
    expect(b.doctors.single.phone, '0300-1234567');
    expect(b.appointments.length, 3);
    expect(b.appointments.first.at, DateTime(2026, 12, 20, 17));
    expect(b.doctor('d1')?.specialty, 'Heart');
  });

  test('broken entries are skipped, not crashing', () {
    final b = HealthBook.fromJson({
      'doctors': [{'id': 'x'}, 'junk', {'id': 'y', 'name': '  '}],
      'appointments': [{'id': 'z', 'at': 'not a date'}, null],
    });
    expect(b.doctors, isEmpty);
    expect(b.appointments, isEmpty);
    expect(HealthBook.fromJson('nope').doctors, isEmpty);
  });

  test('upcoming and past', () {
    expect(book.upcoming(now).map((a) => a.id), ['a1']);
    expect(book.past(now).map((a) => a.id), ['a3', 'a2']);
  });

  test('phone numbers are cleaned for the dialer', () {
    expect(dialable('0300-123 4567'), '03001234567');
    expect(dialable('+92 (300) 1234567'), '+923001234567');
    expect(dialable('call me'), isNull);
    expect(dialable(null), isNull);
    expect(dialable('1122'), '1122');
  });
}
