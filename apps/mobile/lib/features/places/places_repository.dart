import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/ids.dart';
import '../../database/app_database.dart';
import 'geofence_policy.dart';

class PlacesRepository {
  PlacesRepository(this.db);
  final AppDatabase db;

  Future<String> addPlace({required String name, required String kind, required double lat, required double lng, int radius = 200}) async {
    _validate(name, lat, lng, radius);
    final id = newId();
    final now = DateTime.now();
    await db.into(db.savedPlaces).insert(SavedPlacesCompanion.insert(
        id: id, name: name.trim(), kind: Value(kind), latitude: lat, longitude: lng, radiusM: Value(radius),
        createdAt: now, updatedAt: now));
    return id;
  }

  void _validate(String name, double lat, double lng, int radius) {
    if (name.trim().isEmpty) throw ArgumentError('name');
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) throw ArgumentError('coordinates');
    if (!GeofencePolicy.isValidRadius(radius)) throw ArgumentError('radius');
  }

  Future<void> updatePlace(SavedPlaceRow p) async {
    _validate(p.name, p.latitude, p.longitude, p.radiusM);
    await db.update(db.savedPlaces).replace(p.copyWith(updatedAt: DateTime.now()));
  }

  Future<void> deletePlace(String id) => (db.delete(db.savedPlaces)..where((p) => p.id.equals(id))).go();

  Stream<List<SavedPlaceRow>> watchPlaces() =>
      (db.select(db.savedPlaces)..where((p) => p.isArchived.equals(false))..orderBy([(p) => OrderingTerm.asc(p.name)])).watch();

  Future<SavedPlaceRow?> placeByKind(String kind) =>
      (db.select(db.savedPlaces)..where((p) => p.kind.equals(kind) & p.isArchived.equals(false))..limit(1)).getSingleOrNull();

  Future<SavedPlaceRow?> place(String id) => (db.select(db.savedPlaces)..where((p) => p.id.equals(id))).getSingleOrNull();

  Future<String> addGeofence({
    required String placeId,
    required String title,
    String? message,
    String transition = 'enter',
    int dwellMinutes = 5,
    int? windowStartMin,
    int? windowEndMin,
    int daysMask = 127,
    bool oneTime = false,
    int cooldownMinutes = 30,
    String? shoppingListId,
  }) async {
    if (title.trim().isEmpty) throw ArgumentError('title');
    if (!const {'enter', 'exit', 'dwell'}.contains(transition)) throw ArgumentError('transition');
    if (daysMask < 1 || daysMask > 127) throw ArgumentError('days');
    if (await activeCount() >= GeofencePolicy.maxActiveGeofences) {
      throw StateError('Active location reminder limit reached (${GeofencePolicy.maxActiveGeofences})');
    }
    final id = newId();
    final now = DateTime.now();
    await db.into(db.geofences).insert(GeofencesCompanion.insert(
        id: id, placeId: placeId, title: title.trim(), message: Value(message), transition: transition,
        dwellMinutes: Value(dwellMinutes), windowStartMin: Value(windowStartMin), windowEndMin: Value(windowEndMin),
        daysMask: Value(daysMask), oneTime: Value(oneTime), cooldownMinutes: Value(cooldownMinutes),
        shoppingListId: Value(shoppingListId), createdAt: now, updatedAt: now));
    return id;
  }

  Future<int> activeCount() async {
    final r = await db.customSelect('SELECT COUNT(*) AS c FROM geofences WHERE active = 1', readsFrom: {db.geofences}).getSingle();
    return r.read<int>('c');
  }

  Future<void> setGeofenceActive(String id, bool active) => (db.update(db.geofences)..where((g) => g.id.equals(id)))
      .write(GeofencesCompanion(active: Value(active), updatedAt: Value(DateTime.now())));

  Future<void> deleteGeofence(String id) => (db.delete(db.geofences)..where((g) => g.id.equals(id))).go();

  Stream<List<GeofenceRow>> watchGeofences() =>
      (db.select(db.geofences)..orderBy([(g) => OrderingTerm.desc(g.createdAt)])).watch();

  Future<List<(GeofenceRow, SavedPlaceRow)>> activeWithPlaces() async {
    final q = db.select(db.geofences).join([innerJoin(db.savedPlaces, db.savedPlaces.id.equalsExp(db.geofences.placeId))])
      ..where(db.geofences.active.equals(true));
    final rows = await q.get();
    return rows.map((r) => (r.readTable(db.geofences), r.readTable(db.savedPlaces))).toList();
  }

  /// JSON passed to the native layer. Contains only what the receiver needs.
  Future<String> nativePayload() async {
    final list = await activeWithPlaces();
    return jsonEncode([
      for (final (g, p) in list)
        {
          'id': g.id,
          'lat': p.latitude,
          'lng': p.longitude,
          'radius': p.radiusM,
          'transition': g.transition,
          'dwellMs': g.dwellMinutes * 60000,
          'title': g.title,
          'message': g.message ?? p.name,
          'windowStart': g.windowStartMin,
          'windowEnd': g.windowEndMin,
          'daysMask': g.daysMask,
          'oneTime': g.oneTime,
          'cooldownMin': g.cooldownMinutes,
          'lastTriggered': g.lastTriggeredAt?.millisecondsSinceEpoch,
        }
    ]);
  }

  /// Imports events the native receiver queued while the app was closed.
  /// Event ids are unique so importing twice is harmless.
  Future<int> importNativeEvents(List<Map<String, dynamic>> events) async {
    var n = 0;
    await db.transaction(() async {
      for (final e in events) {
        final id = e['id'] as String?;
        final fid = e['geofenceId'] as String?;
        if (id == null || fid == null) continue;
        final exists = await (db.select(db.geofences)..where((g) => g.id.equals(fid))).getSingleOrNull();
        if (exists == null) continue;
        final at = DateTime.fromMillisecondsSinceEpoch((e['at'] as num).toInt());
        final inserted = await db.into(db.geofenceEvents).insert(
            GeofenceEventsCompanion.insert(
                id: id, geofenceId: fid, transition: e['transition'] as String? ?? 'enter', occurredAt: at,
                delivered: Value(e['delivered'] == true), reason: Value(e['reason'] as String?)),
            mode: InsertMode.insertOrIgnore);
        if (inserted > 0) n++;
        if (e['delivered'] == true) {
          await (db.update(db.geofences)..where((g) => g.id.equals(fid))).write(GeofencesCompanion(
              lastTriggeredAt: Value(at), active: exists.oneTime ? const Value(false) : const Value.absent()));
        }
      }
    });
    return n;
  }

  Stream<List<GeofenceEventRow>> watchEvents({int limit = 100}) =>
      (db.select(db.geofenceEvents)..orderBy([(e) => OrderingTerm.desc(e.occurredAt)])..limit(limit)).watch();
}
