import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/backup/backup_screen.dart' show backupServiceProvider;
import 'cloud_client.dart';

/// Cloud copy: the same password-locked backup file, kept in the user's own
/// account on the Zahi Life server so it can be restored on another phone.
/// The server holds only the locked file; without the password nobody,
/// including an admin, can open it. The newest [keep] copies are kept.
class CloudCopyInfo {
  const CloudCopyInfo({required this.id, required this.createdAt, required this.sizeBytes, this.device});
  final String id;
  final DateTime createdAt;
  final int sizeBytes;
  final String? device;
}

class CloudCopyService {
  CloudCopyService(this.client, this.createBackup);
  final CloudClient client;
  final Future<Uint8List> Function(String password) createBackup;

  static const keep = 3;
  static const table = 'sync_snapshots';

  Future<List<CloudCopyInfo>> list() async {
    final rows = await client.select(table, 'select=id,created_at,size_bytes,device_label&order=created_at.desc');
    return [
      for (final r in rows)
        if (r['id'] is String && r['created_at'] is String)
          CloudCopyInfo(
            id: r['id'] as String,
            createdAt: DateTime.parse(r['created_at'] as String),
            sizeBytes: (r['size_bytes'] as num?)?.toInt() ?? 0,
            device: r['device_label'] as String?,
          ),
    ];
  }

  /// Locks a fresh backup with [password] and uploads it.
  Future<int> upload(String password, {String? device}) async {
    final bytes = await createBackup(password);
    if (bytes.length > 20000000) throw const CloudException('too_big');
    await client.insert(table, {'device_label': device, 'size_bytes': bytes.length, 'payload': base64Encode(bytes)});
    final all = await list();
    for (final old in all.skip(keep)) {
      await client.delete(table, 'id=eq.${old.id}');
    }
    return bytes.length;
  }

  /// Downloads a copy; restoring goes through the usual restore preview.
  Future<Uint8List> download(String id) async {
    if (!RegExp(r'^[0-9a-f-]{36}$').hasMatch(id)) throw const CloudException('server');
    final rows = await client.select(table, 'select=payload&id=eq.$id');
    final p = rows.isEmpty ? null : rows.first['payload'];
    if (p is! String) throw const CloudException('server');
    return base64Decode(p);
  }

  Future<void> remove(String id) => client.delete(table, 'id=eq.$id');
}

final cloudCopyServiceProvider = Provider<CloudCopyService>(
    (ref) => CloudCopyService(ref.watch(cloudClientProvider), (pw) => ref.read(backupServiceProvider).create(pw)));
