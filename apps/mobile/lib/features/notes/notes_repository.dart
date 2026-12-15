import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/ids.dart';
import '../../database/app_database.dart';

enum NoteView { all, pinned, favorites, archived, trash }

class ChecklistItem {
  ChecklistItem(this.text, this.done);
  final String text;
  final bool done;
  Map<String, Object> toJson() => {'t': text, 'd': done};
  static List<ChecklistItem> decode(String body) {
    try {
      return (jsonDecode(body) as List).map((e) => ChecklistItem(e['t'] as String, e['d'] as bool)).toList();
    } catch (_) {
      return body.split('\n').where((l) => l.trim().isNotEmpty).map((l) => ChecklistItem(l.trim(), false)).toList();
    }
  }

  static String encode(List<ChecklistItem> items) => jsonEncode(items.map((e) => e.toJson()).toList());
}

/// Private notes stay on the device; nothing here is synced or logged.
class NotesRepository {
  NotesRepository(this.db);
  final AppDatabase db;

  Future<String> save({
    String? id,
    required String title,
    required String body,
    String kind = 'text',
    String? folder,
    List<String> tags = const [],
    bool pinned = false,
    bool favorite = false,
    bool locked = false,
    List<String> attachments = const [],
  }) async {
    if (title.trim().isEmpty && body.trim().isEmpty) throw ArgumentError('empty note');
    final now = DateTime.now();
    final companion = NotesCompanion(
      title: Value(title.trim()),
      body: Value(body),
      kind: Value(kind),
      folder: Value(folder?.trim().isEmpty ?? true ? null : folder!.trim()),
      tags: Value(tags.map((t) => t.trim().toLowerCase()).where((t) => t.isNotEmpty).toSet().join(',')),
      pinned: Value(pinned),
      favorite: Value(favorite),
      locked: Value(locked),
      attachments: Value(jsonEncode(attachments)),
      updatedAt: Value(now),
    );
    if (id == null) {
      final nid = newId();
      await db.into(db.notes).insert(companion.copyWith(id: Value(nid), createdAt: Value(now)));
      return nid;
    }
    await (db.update(db.notes)..where((n) => n.id.equals(id))).write(companion);
    return id;
  }

  Stream<List<NoteRow>> watch({NoteView view = NoteView.all, String? query, String? folder, String? tag}) {
    final q = db.select(db.notes);
    switch (view) {
      case NoteView.trash:
        q.where((n) => n.deletedAt.isNotNull());
      case NoteView.archived:
        q.where((n) => n.deletedAt.isNull() & n.isArchived.equals(true));
      case NoteView.pinned:
        q.where((n) => n.deletedAt.isNull() & n.isArchived.equals(false) & n.pinned.equals(true));
      case NoteView.favorites:
        q.where((n) => n.deletedAt.isNull() & n.isArchived.equals(false) & n.favorite.equals(true));
      case NoteView.all:
        q.where((n) => n.deletedAt.isNull() & n.isArchived.equals(false));
    }
    if (folder != null) q.where((n) => n.folder.equals(folder));
    if (tag != null) q.where((n) => (n.tags.equals(tag) | n.tags.like('$tag,%') | n.tags.like('%,$tag') | n.tags.like('%,$tag,%')));
    if (query != null && query.trim().isNotEmpty) {
      final like = '%${query.trim()}%';
      // Locked note bodies are not searched so their content never shows in results.
      q.where((n) => n.title.like(like) | (n.locked.equals(false) & n.body.like(like)) | n.tags.like(like));
    }
    q.orderBy([(n) => OrderingTerm.desc(n.pinned), (n) => OrderingTerm.desc(n.updatedAt)]);
    return q.watch();
  }

  Future<List<String>> folders() async {
    final rows = await db.customSelect(
        'SELECT DISTINCT folder FROM notes WHERE folder IS NOT NULL AND deleted_at IS NULL ORDER BY folder',
        readsFrom: {db.notes}).get();
    return rows.map((r) => r.read<String>('folder')).toList();
  }

  Future<void> setFlags(String id, {bool? pinned, bool? favorite, bool? archived, bool? locked}) =>
      (db.update(db.notes)..where((n) => n.id.equals(id))).write(NotesCompanion(
        pinned: pinned == null ? const Value.absent() : Value(pinned),
        favorite: favorite == null ? const Value.absent() : Value(favorite),
        isArchived: archived == null ? const Value.absent() : Value(archived),
        locked: locked == null ? const Value.absent() : Value(locked),
        updatedAt: Value(DateTime.now()),
      ));

  Future<void> moveToTrash(String id) =>
      (db.update(db.notes)..where((n) => n.id.equals(id))).write(NotesCompanion(deletedAt: Value(DateTime.now())));
  Future<void> restoreFromTrash(String id) =>
      (db.update(db.notes)..where((n) => n.id.equals(id))).write(const NotesCompanion(deletedAt: Value(null)));
  Future<void> deleteForever(String id) => (db.delete(db.notes)..where((n) => n.id.equals(id))).go();

  /// Permanently removes notes that have been in the trash for [days] days.
  Future<int> purgeTrash({int days = 30, DateTime? now}) {
    final cutoff = (now ?? DateTime.now()).subtract(Duration(days: days));
    return (db.delete(db.notes)..where((n) => n.deletedAt.isSmallerThanValue(cutoff))).go();
  }

  // ---- diary --------------------------------------------------------------
  Future<String> saveDiary({String? id, required DateTime date, String? title, required String body, String? mood}) async {
    if (body.trim().isEmpty) throw ArgumentError('body');
    final now = DateTime.now();
    if (id == null) {
      final nid = newId();
      await db.into(db.diaryEntries).insert(DiaryEntriesCompanion.insert(
          id: nid, entryDate: date, title: Value(title), body: body, mood: Value(mood), createdAt: now, updatedAt: now));
      return nid;
    }
    await (db.update(db.diaryEntries)..where((d) => d.id.equals(id))).write(DiaryEntriesCompanion(
        entryDate: Value(date), title: Value(title), body: Value(body), mood: Value(mood), updatedAt: Value(now)));
    return id;
  }

  Stream<List<DiaryEntryRow>> watchDiary() => (db.select(db.diaryEntries)
        ..where((d) => d.deletedAt.isNull())
        ..orderBy([(d) => OrderingTerm.desc(d.entryDate)]))
      .watch();

  Future<void> deleteDiary(String id) =>
      (db.update(db.diaryEntries)..where((d) => d.id.equals(id))).write(DiaryEntriesCompanion(deletedAt: Value(DateTime.now())));
}
