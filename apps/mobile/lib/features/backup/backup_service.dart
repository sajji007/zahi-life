import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../core/file_crypto.dart';
import '../../core/ids.dart';
import '../../database/app_database.dart';

const backupFormat = 'zahi-life-backup';
const backupFormatVersion = 1;

/// What a backup holds, shown to the user before anything is restored.
class BackupPreview {
  BackupPreview({required this.createdAt, required this.schemaVersion, required this.appVersion, required this.counts, required this.fileCount, required this.payload});
  final DateTime createdAt;
  final int schemaVersion;
  final String appVersion;
  final Map<String, int> counts;
  final int fileCount;
  final Map<String, Object?> payload;

  int get recordCount => counts.values.fold(0, (a, b) => a + b);
}

class BackupException implements Exception {
  const BackupException(this.code);
  /// wrong_password, not_backup, newer_version, invalid
  final String code;
  @override
  String toString() => 'BackupException($code)';
}

/// Encrypted backup and restore of every table plus document files.
///
/// * The backup is one file encrypted with AES-256-GCM under a key derived
///   from the user's backup password (PBKDF2-SHA256). Without the password it
///   cannot be read, by us or anyone else.
/// * Restore first validates and previews; it replaces data only after the
///   caller has the user's confirmation, and keeps a safety copy of the
///   current data (encrypted with the device key) before replacing anything.
class BackupService {
  BackupService(this.db, {required this.appVersion, required this.dataDir, required this.loadFileKey});
  final AppDatabase db;
  final String appVersion;
  final Future<Directory> Function() dataDir;
  final Future<List<int>> Function() loadFileKey;

  static const minPasswordLength = 8;
  static const _skipTables = {'backups'};

  Future<Map<String, Object?>> _snapshot({required bool includeFiles}) async {
    final tables = <String, List<Map<String, Object?>>>{};
    for (final t in db.userTables) {
      final name = t.actualTableName;
      if (_skipTables.contains(name)) continue;
      final rows = await db.customSelect('SELECT * FROM "$name"').get();
      tables[name] = [for (final r in rows) Map<String, Object?>.from(r.data)];
    }
    final files = <String, String>{};
    if (includeFiles) {
      final dir = await dataDir();
      final key = await loadFileKey();
      for (final d in tables['documents'] ?? const <Map<String, Object?>>[]) {
        final rel = d['file_path'] as String?;
        if (rel == null) continue;
        final f = File(p.join(dir.path, rel));
        if (!await f.exists()) continue;
        final raw = await f.readAsBytes();
        final plain = (d['encrypted'] == 1 || d['encrypted'] == true) ? await FileCrypto.decryptWithKey(raw, key) : raw;
        files[rel] = base64Encode(plain);
      }
    }
    return {
      'format': backupFormat,
      'formatVersion': backupFormatVersion,
      'schemaVersion': db.schemaVersion,
      'appVersion': appVersion,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'tables': tables,
      'files': files,
    };
  }

  /// Creates an encrypted backup. Returns the file bytes and records the
  /// backup in the history table.
  Future<Uint8List> create(String password, {bool includeFiles = true, int? iterations}) async {
    if (password.length < minPasswordLength) throw const BackupException('weak_password');
    final snap = await _snapshot(includeFiles: includeFiles);
    final json = utf8.encode(jsonEncode(snap));
    final bytes = await FileCrypto.encryptWithPassword(json, password, iterations: iterations ?? FileCrypto.defaultIterations);
    final count = (snap['tables'] as Map).values.fold<int>(0, (a, b) => a + (b as List).length);
    await db.into(db.backups).insert(BackupsCompanion.insert(
          id: newId(),
          fileName: suggestedFileName(),
          schemaVersion: db.schemaVersion,
          recordCount: count,
          encrypted: true,
          sizeBytes: bytes.length,
          createdAt: DateTime.now(),
        ));
    return bytes;
  }

  static String suggestedFileName([DateTime? at]) {
    final d = at ?? DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return 'zahi-life-backup-${d.year}${two(d.month)}${two(d.day)}-${two(d.hour)}${two(d.minute)}.zlbackup';
  }

  /// Decrypts and validates a backup without changing anything.
  Future<BackupPreview> inspect(List<int> file, String password) async {
    if (!FileCrypto.isPasswordFile(file)) throw const BackupException('not_backup');
    Uint8List plain;
    try {
      plain = await FileCrypto.decryptWithPassword(file, password);
    } on FileCryptoException {
      throw const BackupException('wrong_password');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(plain));
    } catch (_) {
      throw const BackupException('invalid');
    }
    return validate(decoded);
  }

  /// Checks structure, versions, table and column names. Public for tests.
  BackupPreview validate(Object? decoded) {
    if (decoded is! Map<String, Object?>) throw const BackupException('invalid');
    if (decoded['format'] != backupFormat) throw const BackupException('not_backup');
    final fv = decoded['formatVersion'], sv = decoded['schemaVersion'];
    if (fv is! int || sv is! int) throw const BackupException('invalid');
    if (fv > backupFormatVersion || sv > db.schemaVersion) throw const BackupException('newer_version');
    final tables = decoded['tables'];
    final files = decoded['files'] ?? const <String, Object?>{};
    if (tables is! Map<String, Object?> || files is! Map<String, Object?>) throw const BackupException('invalid');
    final known = {for (final t in db.userTables) t.actualTableName: t.$columns.map((c) => c.name).toSet()};
    final counts = <String, int>{};
    for (final e in tables.entries) {
      final cols = known[e.key];
      if (cols == null || _skipTables.contains(e.key)) throw const BackupException('invalid');
      final rows = e.value;
      if (rows is! List) throw const BackupException('invalid');
      for (final r in rows) {
        if (r is! Map<String, Object?>) throw const BackupException('invalid');
        for (final c in r.entries) {
          if (!cols.contains(c.key)) throw const BackupException('invalid');
          final v = c.value;
          if (v != null && v is! num && v is! String && v is! bool) throw const BackupException('invalid');
        }
      }
      counts[e.key] = rows.length;
    }
    for (final e in files.entries) {
      if (e.value is! String || !_safeRelative(e.key)) throw const BackupException('invalid');
    }
    final created = DateTime.tryParse(decoded['createdAt'] as String? ?? '');
    if (created == null) throw const BackupException('invalid');
    return BackupPreview(
      createdAt: created.toLocal(),
      schemaVersion: sv,
      appVersion: decoded['appVersion'] as String? ?? '?',
      counts: counts,
      fileCount: files.length,
      payload: decoded,
    );
  }

  static bool _safeRelative(String rel) {
    final n = p.normalize(rel);
    return !p.isAbsolute(n) && !n.startsWith('..') && n.startsWith('documents');
  }

  /// Replaces all data with the backup. Call only after the user confirmed.
  /// Returns the path of the safety copy made just before.
  Future<String> restore(BackupPreview preview) async {
    final safety = await _writeSafetyCopy();
    final tables = (preview.payload['tables'] as Map).cast<String, Object?>();
    final files = (preview.payload['files'] as Map? ?? const {}).cast<String, Object?>();
    await db.customStatement('PRAGMA foreign_keys = OFF');
    try {
      await db.transaction(() async {
        for (final t in db.userTables) {
          if (_skipTables.contains(t.actualTableName)) continue;
          await db.delete(t).go();
        }
        for (final e in tables.entries) {
          for (final row in (e.value as List).cast<Map<String, Object?>>()) {
            if (row.isEmpty) continue;
            final cols = row.keys.toList();
            final sql = 'INSERT INTO "${e.key}" (${cols.map((c) => '"$c"').join(', ')}) '
                'VALUES (${List.filled(cols.length, '?').join(', ')})';
            await db.customInsert(sql, variables: [
              for (final c in cols) Variable<Object>(switch (row[c]) { final bool b => b ? 1 : 0, final v => v }),
            ]);
          }
        }
        final problems = await db.customSelect('PRAGMA foreign_key_check').get();
        if (problems.isNotEmpty) throw const BackupException('invalid');
      });
    } finally {
      await db.customStatement('PRAGMA foreign_keys = ON');
    }
    // Write document files, encrypted with this phone's key.
    final dir = await dataDir();
    final key = await loadFileKey();
    for (final e in files.entries) {
      final f = File(p.join(dir.path, p.normalize(e.key)));
      await f.parent.create(recursive: true);
      await f.writeAsBytes(await FileCrypto.encryptWithKey(base64Decode(e.value as String), key), flush: true);
    }
    // Files written above are encrypted. A row whose file is neither in the
    // backup nor on this phone keeps its details but loses the file link.
    final docs = await db.customSelect('SELECT id, file_path FROM documents WHERE file_path IS NOT NULL').get();
    for (final d in docs) {
      final rel = d.data['file_path'] as String;
      final exists = files.containsKey(rel) || (_safeRelative(rel) && await File(p.join(dir.path, p.normalize(rel))).exists());
      if (files.containsKey(rel)) {
        await db.customUpdate('UPDATE documents SET encrypted = 1 WHERE id = ?', variables: [Variable<String>(d.data['id'] as String)]);
      } else if (!exists) {
        await db.customUpdate('UPDATE documents SET file_path = NULL, mime_type = NULL, encrypted = 0 WHERE id = ?',
            variables: [Variable<String>(d.data['id'] as String)]);
      }
    }
    await db.insertAudit('backup_restored', meta: '{"records":${preview.recordCount}}');
    return safety;
  }

  /// Encrypted copy of the current data with the device key, kept in the
  /// app's private folder. Only the three newest are kept.
  Future<String> _writeSafetyCopy() async {
    final snap = await _snapshot(includeFiles: false);
    final bytes = await FileCrypto.encryptWithKey(utf8.encode(jsonEncode(snap)), await loadFileKey());
    final dir = Directory(p.join((await dataDir()).path, 'safety'));
    await dir.create(recursive: true);
    final f = File(p.join(dir.path, 'before-restore-${DateTime.now().millisecondsSinceEpoch}.zlk'));
    await f.writeAsBytes(bytes, flush: true);
    final old = (await dir.list().where((e) => e is File && e.path.endsWith('.zlk')).cast<File>().toList())
      ..sort((a, b) => b.path.compareTo(a.path));
    for (final o in old.skip(3)) {
      try {
        await o.delete();
      } catch (_) {}
    }
    return f.path;
  }
}
