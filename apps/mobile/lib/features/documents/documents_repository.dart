import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../core/file_crypto.dart';
import '../../core/ids.dart';
import '../../database/app_database.dart';
import '../records/records_repository.dart';

const documentCategories = <String, String>{
  'identity': 'Identity',
  'education': 'Education',
  'medical': 'Medical',
  'property': 'Property',
  'vehicle': 'Vehicle',
  'finance': 'Finance & tax',
  'warranty': 'Warranty & receipts',
  'travel': 'Travel',
  'other': 'Other',
};

/// Document locker. Files are encrypted with AES-256-GCM using a random key
/// kept in platform secure storage, and stored in the app's private folder.
/// Nothing is uploaded. Contents are never logged.
class DocumentsRepository {
  DocumentsRepository(this.db, this.records, {required this.baseDir, required this.loadKey});
  final AppDatabase db;
  final RecordsRepository records;
  final Future<Directory> Function() baseDir;
  final Future<List<int>> Function() loadKey;

  static const maxBytes = 25 * 1024 * 1024;

  Future<File> _file(String relative) async {
    final base = await baseDir();
    final normalized = p.normalize(relative);
    if (p.isAbsolute(normalized) || normalized.startsWith('..')) throw ArgumentError('bad path');
    return File(p.join(base.path, normalized));
  }

  Stream<List<DocumentRow>> watch({String? category, bool trash = false}) {
    final q = db.select(db.documents)
      ..where((d) => trash ? d.deletedAt.isNotNull() : d.deletedAt.isNull())
      ..orderBy([(d) => OrderingTerm.desc(d.updatedAt)]);
    if (category != null) q.where((d) => d.category.equals(category));
    return q.watch();
  }

  Future<DocumentRow?> byId(String id) => (db.select(db.documents)..where((d) => d.id.equals(id))).getSingleOrNull();

  Future<String> add({
    required String title,
    String category = 'other',
    Uint8List? bytes,
    String? mimeType,
    String? extension,
    DateTime? issuedAt,
    DateTime? expiresAt,
    String? familyMemberId,
    String? note,
  }) async {
    if (title.trim().isEmpty) throw ArgumentError('title');
    if (!documentCategories.containsKey(category)) throw ArgumentError.value(category, 'category');
    if (bytes != null && bytes.length > maxBytes) throw const DocumentTooLarge();
    final id = newId();
    String? rel;
    if (bytes != null) {
      rel = await _writeEncrypted(id, bytes, extension);
    }
    final now = DateTime.now();
    try {
      await db.into(db.documents).insert(DocumentsCompanion.insert(
            id: id,
            title: title.trim(),
            category: Value(category),
            filePath: Value(rel),
            mimeType: Value(mimeType),
            encrypted: Value(bytes != null),
            issuedAt: Value(issuedAt),
            expiresAt: Value(expiresAt),
            familyMemberId: Value(familyMemberId),
            note: Value(_t(note)),
            createdAt: now,
            updatedAt: now,
          ));
    } catch (_) {
      if (rel != null) await _deleteFile(rel);
      rethrow;
    }
    await _syncReminder(id, title, expiresAt);
    return id;
  }

  Future<void> update(String id,
      {required String title,
      required String category,
      DateTime? issuedAt,
      DateTime? expiresAt,
      String? familyMemberId,
      String? note,
      Uint8List? newBytes,
      String? newMimeType,
      String? newExtension}) async {
    if (title.trim().isEmpty) throw ArgumentError('title');
    if (!documentCategories.containsKey(category)) throw ArgumentError.value(category, 'category');
    final old = await byId(id);
    if (old == null) throw StateError('document not found');
    var c = DocumentsCompanion(
      title: Value(title.trim()),
      category: Value(category),
      issuedAt: Value(issuedAt),
      expiresAt: Value(expiresAt),
      familyMemberId: Value(familyMemberId),
      note: Value(_t(note)),
      updatedAt: Value(DateTime.now()),
    );
    if (newBytes != null) {
      if (newBytes.length > maxBytes) throw const DocumentTooLarge();
      final rel = await _writeEncrypted('${id}_${DateTime.now().millisecondsSinceEpoch}', newBytes, newExtension);
      c = c.copyWith(filePath: Value(rel), mimeType: Value(newMimeType), encrypted: const Value(true));
      await (db.update(db.documents)..where((d) => d.id.equals(id))).write(c);
      if (old.filePath != null) await _deleteFile(old.filePath!);
    } else {
      await (db.update(db.documents)..where((d) => d.id.equals(id))).write(c);
    }
    await _syncReminder(id, title, expiresAt);
  }

  /// Decrypted file contents, or null when the document has no file.
  Future<Uint8List?> readBytes(DocumentRow d) async {
    if (d.filePath == null) return null;
    final f = await _file(d.filePath!);
    if (!await f.exists()) throw const FileCryptoException('file missing');
    final raw = await f.readAsBytes();
    return d.encrypted ? FileCrypto.decryptWithKey(raw, await loadKey()) : raw;
  }

  Future<void> moveToTrash(String id) async {
    await (db.update(db.documents)..where((d) => d.id.equals(id)))
        .write(DocumentsCompanion(deletedAt: Value(DateTime.now()), updatedAt: Value(DateTime.now())));
    await records.syncExpiryReminder(linkedEntity: 'document', linkedId: id, kind: 'document', title: '', at: null);
  }

  Future<void> restore(String id) async {
    await (db.update(db.documents)..where((d) => d.id.equals(id)))
        .write(DocumentsCompanion(deletedAt: const Value(null), updatedAt: Value(DateTime.now())));
    final d = await byId(id);
    if (d != null) await _syncReminder(id, d.title, d.expiresAt);
  }

  Future<void> deleteForever(String id) async {
    final d = await byId(id);
    if (d == null) return;
    await (db.delete(db.documents)..where((x) => x.id.equals(id))).go();
    if (d.filePath != null) await _deleteFile(d.filePath!);
  }

  /// Documents whose expiry date falls within [days] days (or has passed).
  Future<List<DocumentRow>> expiringWithin(int days, {DateTime? now}) {
    final until = (now ?? DateTime.now()).add(Duration(days: days));
    return (db.select(db.documents)
          ..where((d) => d.deletedAt.isNull() & d.expiresAt.isNotNull() & d.expiresAt.isSmallerOrEqualValue(until))
          ..orderBy([(d) => OrderingTerm.asc(d.expiresAt)]))
        .get();
  }

  Future<String> _writeEncrypted(String name, Uint8List bytes, String? extension) async {
    final ext = (extension ?? '').replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    final rel = p.join('documents', ext.isEmpty ? '$name.zle' : '$name.$ext.zle');
    final f = await _file(rel);
    await f.parent.create(recursive: true);
    await f.writeAsBytes(await FileCrypto.encryptWithKey(bytes, await loadKey()), flush: true);
    return rel;
  }

  Future<void> _deleteFile(String rel) async {
    try {
      final f = await _file(rel);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  Future<void> _syncReminder(String id, String title, DateTime? expiresAt) => records.syncExpiryReminder(
      linkedEntity: 'document', linkedId: id, kind: 'document', title: 'Document expires: ${title.trim()}', at: expiresAt, daysBefore: 30);

  static String? _t(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
}

class DocumentTooLarge implements Exception {
  const DocumentTooLarge();
}
