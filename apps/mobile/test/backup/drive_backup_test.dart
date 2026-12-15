import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/backup/backup_service.dart';
import 'package:zahi_life/features/backup/drive_backup.dart';

class FakeDrive implements DriveClient {
  final files = <String, (String, Uint8List)>{};
  var n = 0;
  bool fail = false;
  @override
  Future<void> delete(String id) async => files.remove(id);
  @override
  Future<Uint8List> download(String id) async => files[id]!.$2;
  @override
  Future<List<DriveFile>> list() async => [for (final e in files.entries) DriveFile(id: e.key, name: e.value.$1)];
  @override
  Future<void> upload(String name, Uint8List bytes) async {
    if (fail) throw Exception('offline');
    files['f${n++}'] = (name, bytes);
  }
}

class MemSecret implements SecretStore {
  String? v;
  @override
  Future<void> delete() async => v = null;
  @override
  Future<String?> read() async => v;
  @override
  Future<void> write(String value) async => v = value;
}

void main() {
  late FakeDrive drive;
  late MemSecret secret;
  late DriveBackupSettings stored;
  late bool signInWorks;
  late List<String> passwordsUsed;
  late DriveBackupService svc;

  setUp(() {
    drive = FakeDrive();
    secret = MemSecret();
    stored = const DriveBackupSettings();
    signInWorks = true;
    passwordsUsed = [];
    svc = DriveBackupService(
      loadSettings: () async => stored,
      saveSettings: (s) async => stored = s,
      secret: secret,
      clientFactory: ({required bool interactive}) async => signInWorks ? drive : null,
      createBackup: (pw) async {
        passwordsUsed.add(pw);
        return Uint8List.fromList([1, 2, 3]);
      },
    );
  });

  test('connect keeps the password in secure storage, not in settings', () async {
    await svc.connect('long-password', schedule: DriveSchedule.daily);
    expect(secret.v, 'long-password');
    expect(stored.connected, isTrue);
    expect(stored.schedule, DriveSchedule.daily);
    expect(stored.toJson().toString().contains('long-password'), isFalse);
  });

  test('a short password is refused and nothing is saved', () async {
    await expectLater(svc.connect('short'), throwsA(isA<BackupException>()));
    expect(secret.v, isNull);
    expect(stored.connected, isFalse);
  });

  test('backup now uploads a locked file and keeps only the newest 5', () async {
    await svc.connect('long-password');
    for (var i = 0; i < 7; i++) {
      await svc.backupNow(now: DateTime(2026, 12, 1 + i, 9));
    }
    final names = (await svc.listBackups()).map((f) => f.name).toList();
    expect(names.length, 5);
    expect(names.first, contains('20261207'));
    expect(names.last, contains('20261203'));
    expect(passwordsUsed.toSet(), {'long-password'});
    expect(stored.lastAt, DateTime(2026, 12, 7, 9));
    expect(stored.lastError, isNull);
  });

  test('automatic backup runs only when due', () async {
    await svc.connect('long-password', schedule: DriveSchedule.daily);
    final day = DateTime(2026, 12, 15, 9);
    expect(await svc.runIfDue(now: day), isTrue);
    expect(await svc.runIfDue(now: day.add(const Duration(hours: 5))), isFalse);
    expect(await svc.runIfDue(now: day.add(const Duration(days: 1))), isTrue);
    await svc.setSchedule(DriveSchedule.off);
    expect(await svc.runIfDue(now: day.add(const Duration(days: 9))), isFalse);
  });

  test('weekly schedule waits a week', () {
    final s = DriveBackupSettings(connected: true, schedule: DriveSchedule.weekly, lastAt: DateTime(2026, 12, 1));
    expect(s.isDue(DateTime(2026, 12, 5)), isFalse);
    expect(s.isDue(DateTime(2026, 12, 8)), isTrue);
    expect(const DriveBackupSettings(schedule: DriveSchedule.daily).isDue(DateTime(2026)), isFalse, reason: 'not connected');
  });

  test('when Google needs the user, the automatic run stops quietly and the screen shows why', () async {
    await svc.connect('long-password', schedule: DriveSchedule.daily);
    signInWorks = false;
    expect(await svc.runIfDue(now: DateTime(2026, 12, 15)), isFalse);
    expect(stored.lastError, 'sign_in_needed');
    expect(drive.files, isEmpty);
  });

  test('a network failure is recorded without details', () async {
    await svc.connect('long-password');
    drive.fail = true;
    await expectLater(svc.backupNow(), throwsA(isA<DriveBackupException>()));
    expect(stored.lastError, 'drive_error');
  });

  test('disconnect forgets the password', () async {
    await svc.connect('long-password');
    await svc.disconnect();
    expect(secret.v, isNull);
    expect(stored.connected, isFalse);
    await expectLater(svc.backupNow(), throwsA(isA<DriveBackupException>()));
  });

  test('restore downloads the chosen file', () async {
    await svc.connect('long-password');
    await svc.backupNow(now: DateTime(2026, 12, 1));
    final f = (await svc.listBackups()).single;
    expect(await svc.download(f.id), [1, 2, 3]);
  });

  test('settings survive a round trip and junk is ignored', () {
    final s = DriveBackupSettings(connected: true, schedule: DriveSchedule.weekly, lastAt: DateTime(2026, 12, 1), lastError: 'drive_error');
    final back = DriveBackupSettings.fromJson(s.toJson());
    expect(back.connected, isTrue);
    expect(back.schedule, DriveSchedule.weekly);
    expect(back.lastAt, DateTime(2026, 12, 1));
    expect(back.lastError, 'drive_error');
    expect(DriveBackupSettings.fromJson('junk').connected, isFalse);
    expect(DriveBackupSettings.fromJson({'schedule': 'hourly'}).schedule, DriveSchedule.off);
  });
}
