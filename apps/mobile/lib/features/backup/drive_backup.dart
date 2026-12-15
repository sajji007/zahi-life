import 'dart:convert';
import 'dart:typed_data';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as gdrive;

import '../../app/providers.dart';
import 'backup_screen.dart' show backupServiceProvider;
import 'backup_service.dart';

/// Automatic and one-tap backups to the user's own Google Drive.
///
/// The backup is the same password-locked file as a manual backup, so Google
/// cannot read it. It goes into the app's private Drive folder
/// (appDataFolder): only Zahi Life can see these files, and the user's other
/// Drive files are never read. The newest [keep] backups are kept.
///
/// The backup password is kept in the phone's secure storage (Android
/// Keystore), never in the database and never sent anywhere.

enum DriveSchedule { off, daily, weekly }

class DriveBackupSettings {
  const DriveBackupSettings({this.connected = false, this.schedule = DriveSchedule.off, this.lastAt, this.lastError});
  final bool connected;
  final DriveSchedule schedule;
  final DateTime? lastAt;

  /// A short error code from the last try, or null when it worked.
  final String? lastError;

  DriveBackupSettings copyWith({bool? connected, DriveSchedule? schedule, DateTime? lastAt, String? lastError, bool clearError = false}) =>
      DriveBackupSettings(
        connected: connected ?? this.connected,
        schedule: schedule ?? this.schedule,
        lastAt: lastAt ?? this.lastAt,
        lastError: clearError ? null : (lastError ?? this.lastError),
      );

  Map<String, Object?> toJson() => {
        'connected': connected,
        'schedule': schedule.name,
        'lastAt': lastAt?.toIso8601String(),
        'lastError': lastError,
      };

  static DriveBackupSettings fromJson(Object? m) {
    if (m is! Map) return const DriveBackupSettings();
    final sched = DriveSchedule.values.where((s) => s.name == m['schedule']).firstOrNull ?? DriveSchedule.off;
    final err = m['lastError'];
    return DriveBackupSettings(
      connected: m['connected'] == true,
      schedule: sched,
      lastAt: m['lastAt'] is String ? DateTime.tryParse(m['lastAt'] as String) : null,
      lastError: err is String && err.length <= 40 ? err : null,
    );
  }

  /// Whether an automatic backup should run now.
  bool isDue(DateTime now) {
    if (!connected || schedule == DriveSchedule.off) return false;
    final last = lastAt;
    if (last == null || now.isBefore(last)) return true;
    final gap = schedule == DriveSchedule.daily ? const Duration(hours: 23) : const Duration(days: 7) - const Duration(hours: 1);
    return now.difference(last) >= gap;
  }
}

class DriveFile {
  const DriveFile({required this.id, required this.name, this.createdAt, this.sizeBytes});
  final String id, name;
  final DateTime? createdAt;
  final int? sizeBytes;
}

/// The few Drive calls the backup needs. A fake is used in tests.
abstract class DriveClient {
  Future<List<DriveFile>> list();
  Future<void> upload(String name, Uint8List bytes);
  Future<Uint8List> download(String id);
  Future<void> delete(String id);
}

/// Where the backup password lives. Secure storage on the phone.
abstract class SecretStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

class SecureStorageSecret implements SecretStore {
  static const _key = 'drive_backup_password';
  static const _s = FlutterSecureStorage();
  @override
  Future<String?> read() => _s.read(key: _key);
  @override
  Future<void> write(String value) => _s.write(key: _key, value: value);
  @override
  Future<void> delete() => _s.delete(key: _key);
}

class DriveBackupException implements Exception {
  const DriveBackupException(this.code);

  /// no_password, not_connected, sign_in_needed, network, drive_error
  final String code;
  @override
  String toString() => 'DriveBackupException($code)';
}

typedef DriveClientFactory = Future<DriveClient?> Function({required bool interactive});

class DriveBackupService {
  DriveBackupService({
    required this.loadSettings,
    required this.saveSettings,
    required this.secret,
    required this.clientFactory,
    required this.createBackup,
  });

  static const keep = 5;
  static const settingsKey = 'drive_backup';
  static const filePrefix = 'zahi-life-backup-';

  final Future<DriveBackupSettings> Function() loadSettings;
  final Future<void> Function(DriveBackupSettings) saveSettings;
  final SecretStore secret;
  final DriveClientFactory clientFactory;
  final Future<Uint8List> Function(String password) createBackup;

  /// Connects to Google (shows Google's own permission screen) and saves the
  /// backup password. Nothing is uploaded yet.
  Future<void> connect(String password, {DriveSchedule schedule = DriveSchedule.weekly}) async {
    if (password.length < BackupService.minPasswordLength) throw const BackupException('weak_password');
    final client = await clientFactory(interactive: true);
    if (client == null) throw const DriveBackupException('sign_in_needed');
    await secret.write(password);
    final s = await loadSettings();
    await saveSettings(s.copyWith(connected: true, schedule: schedule, clearError: true));
  }

  Future<void> disconnect() async {
    await secret.delete();
    final s = await loadSettings();
    await saveSettings(DriveBackupSettings(lastAt: s.lastAt));
  }

  Future<void> setSchedule(DriveSchedule schedule) async {
    final s = await loadSettings();
    await saveSettings(s.copyWith(schedule: schedule));
  }

  /// Makes a backup and uploads it now. Keeps the newest [keep] backups.
  Future<DriveFile?> backupNow({bool interactive = true, DateTime? now}) async {
    final s = await loadSettings();
    try {
      if (!s.connected) throw const DriveBackupException('not_connected');
      final password = await secret.read();
      if (password == null || password.isEmpty) throw const DriveBackupException('no_password');
      final client = await clientFactory(interactive: interactive);
      if (client == null) throw const DriveBackupException('sign_in_needed');
      final bytes = await createBackup(password);
      final name = BackupService.suggestedFileName(now);
      await client.upload(name, bytes);
      await _prune(client);
      await saveSettings(s.copyWith(lastAt: now ?? DateTime.now(), clearError: true));
      return DriveFile(id: '', name: name, createdAt: now, sizeBytes: bytes.length);
    } on DriveBackupException catch (e) {
      await saveSettings(s.copyWith(lastError: e.code));
      rethrow;
    } on BackupException catch (e) {
      await saveSettings(s.copyWith(lastError: e.code));
      rethrow;
    } catch (_) {
      // Network or Drive trouble. Details are not kept (they may hold tokens).
      await saveSettings(s.copyWith(lastError: 'drive_error'));
      throw const DriveBackupException('drive_error');
    }
  }

  Future<void> _prune(DriveClient client) async {
    final files = (await client.list()).where((f) => f.name.startsWith(filePrefix)).toList()
      ..sort((a, b) => b.name.compareTo(a.name)); // names carry the date, newest first
    for (final f in files.skip(keep)) {
      await client.delete(f.id);
    }
  }

  /// Runs the automatic backup when it is due. Never shows a Google screen;
  /// if Google needs the user again, the error is shown on the Backup screen.
  Future<bool> runIfDue({DateTime? now}) async {
    final s = await loadSettings();
    if (!s.isDue(now ?? DateTime.now())) return false;
    try {
      await backupNow(interactive: false, now: now);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Backups on Drive, newest first.
  Future<List<DriveFile>> listBackups({bool interactive = true}) async {
    final client = await clientFactory(interactive: interactive);
    if (client == null) throw const DriveBackupException('sign_in_needed');
    final files = (await client.list()).where((f) => f.name.startsWith(filePrefix)).toList()
      ..sort((a, b) => b.name.compareTo(a.name));
    return files;
  }

  Future<Uint8List> download(String id) async {
    final client = await clientFactory(interactive: true);
    if (client == null) throw const DriveBackupException('sign_in_needed');
    return client.download(id);
  }
}

// ---------- Google Drive ----------

const driveScopes = [gdrive.DriveApi.driveAppdataScope];

class GoogleDriveClient implements DriveClient {
  GoogleDriveClient(this._api);
  final gdrive.DriveApi _api;

  @override
  Future<List<DriveFile>> list() async {
    final res = await _api.files.list(
      spaces: 'appDataFolder',
      q: "name contains '${DriveBackupService.filePrefix}' and trashed = false",
      $fields: 'files(id,name,createdTime,size)',
      pageSize: 100,
    );
    return [
      for (final f in res.files ?? const <gdrive.File>[])
        if (f.id != null && f.name != null)
          DriveFile(id: f.id!, name: f.name!, createdAt: f.createdTime, sizeBytes: int.tryParse(f.size ?? '')),
    ];
  }

  @override
  Future<void> upload(String name, Uint8List bytes) async {
    final meta = gdrive.File()
      ..name = name
      ..parents = ['appDataFolder'];
    await _api.files.create(meta, uploadMedia: gdrive.Media(Stream.value(bytes), bytes.length));
  }

  @override
  Future<Uint8List> download(String id) async {
    final media = await _api.files.get(id, downloadOptions: gdrive.DownloadOptions.fullMedia) as gdrive.Media;
    final b = BytesBuilder(copy: false);
    await for (final chunk in media.stream) {
      b.add(chunk);
    }
    return b.takeBytes();
  }

  @override
  Future<void> delete(String id) => _api.files.delete(id);
}

bool _signInReady = false;

/// Gets a Drive client for the user's Google account. With [interactive]
/// false it never shows a screen and returns null when Google needs the user.
Future<DriveClient?> googleDriveClient({required bool interactive}) async {
  try {
    if (!_signInReady) {
      await GoogleSignIn.instance.initialize();
      _signInReady = true;
    }
    final authz = GoogleSignIn.instance.authorizationClient;
    var a = await authz.authorizationForScopes(driveScopes);
    if (a == null) {
      if (!interactive) return null;
      a = await authz.authorizeScopes(driveScopes);
    }
    return GoogleDriveClient(gdrive.DriveApi(a.authClient(scopes: driveScopes)));
  } on GoogleSignInException {
    if (!interactive) return null;
    throw const DriveBackupException('sign_in_needed');
  }
}

// ---------- Providers ----------

final driveBackupSettingsProvider = FutureProvider<DriveBackupSettings>((ref) async {
  final raw = await ref.watch(settingsRepoProvider).getRaw(DriveBackupService.settingsKey);
  try {
    return DriveBackupSettings.fromJson(raw == null ? null : jsonDecode(raw));
  } catch (_) {
    return const DriveBackupSettings();
  }
});

final driveBackupServiceProvider = Provider<DriveBackupService>((ref) {
  final repo = ref.watch(settingsRepoProvider);
  return DriveBackupService(
    loadSettings: () async {
      final raw = await repo.getRaw(DriveBackupService.settingsKey);
      try {
        return DriveBackupSettings.fromJson(raw == null ? null : jsonDecode(raw));
      } catch (_) {
        return const DriveBackupSettings();
      }
    },
    saveSettings: (s) async {
      await repo.setRaw(DriveBackupService.settingsKey, jsonEncode(s.toJson()));
      ref.invalidate(driveBackupSettingsProvider);
    },
    secret: SecureStorageSecret(),
    clientFactory: googleDriveClient,
    createBackup: (pw) => ref.read(backupServiceProvider).create(pw),
  );
});

/// Called from app housekeeping: runs the automatic Drive backup when due and
/// the admin has not switched the feature off.
final driveAutoBackupProvider = Provider<Future<bool> Function()>((ref) => () async {
      try {
        final flags = await ref.read(flagsProvider.future);
        if (!flags.backup || !flags.driveBackup) return false;
        return await ref.read(driveBackupServiceProvider).runIfDue();
      } catch (_) {
        return false;
      }
    });
