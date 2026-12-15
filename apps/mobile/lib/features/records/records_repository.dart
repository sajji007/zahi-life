import 'package:drift/drift.dart';

import '../../core/ids.dart';
import '../../core/recurrence.dart';
import '../../database/app_database.dart';
import '../reminders/reminder_repository.dart';

/// Family members, vehicles, home items and warranties. Plain record keeping:
/// everything stays on the phone.
class RecordsRepository {
  RecordsRepository(this.db, this.reminders);
  final AppDatabase db;
  final ReminderRepository reminders;

  static String? _t(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
  static void _name(String s) {
    if (s.trim().isEmpty) throw ArgumentError('name');
  }

  // Family -------------------------------------------------------------
  Stream<List<FamilyMemberRow>> watchFamily() => (db.select(db.familyMembers)
        ..where((f) => f.isArchived.equals(false))
        ..orderBy([(f) => OrderingTerm.asc(f.name)]))
      .watch();

  Future<String> saveFamilyMember({String? id, required String name, String? relation, DateTime? birthDate, String? note}) async {
    _name(name);
    final now = DateTime.now();
    if (id == null) {
      id = newId();
      await db.into(db.familyMembers).insert(FamilyMembersCompanion.insert(
          id: id,
          name: name.trim(),
          relation: Value(_t(relation)),
          birthDate: Value(birthDate),
          note: Value(_t(note)),
          createdAt: now,
          updatedAt: now));
    } else {
      await (db.update(db.familyMembers)..where((f) => f.id.equals(id!))).write(FamilyMembersCompanion(
          name: Value(name.trim()),
          relation: Value(_t(relation)),
          birthDate: Value(birthDate),
          note: Value(_t(note)),
          updatedAt: Value(now)));
    }
    await syncExpiryReminder(
      linkedEntity: 'family_birthday',
      linkedId: id,
      kind: 'general',
      title: 'Birthday: ${name.trim()}',
      at: birthDate == null ? null : nextBirthday(birthDate, now),
      daysBefore: 0,
      yearly: true,
    );
    return id;
  }

  Future<void> deleteFamilyMember(String id) async {
    await _removeLinked('family_birthday', id);
    await (db.delete(db.familyMembers)..where((f) => f.id.equals(id))).go();
  }

  static DateTime nextBirthday(DateTime birth, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    DateTime on(int y) {
      final last = DateTime(y, birth.month + 1, 0).day;
      return DateTime(y, birth.month, birth.day.clamp(1, last), 9);
    }

    final thisYear = on(now.year);
    return thisYear.isBefore(today) ? on(now.year + 1) : thisYear;
  }

  // Vehicles -----------------------------------------------------------
  Stream<List<VehicleRow>> watchVehicles() => (db.select(db.vehicles)
        ..where((v) => v.isArchived.equals(false))
        ..orderBy([(v) => OrderingTerm.asc(v.name)]))
      .watch();

  Future<String> saveVehicle({
    String? id,
    required String name,
    String? makeModel,
    String? plateNo,
    String? fuelType,
    int? odometerKm,
    DateTime? insuranceExpiry,
    DateTime? registrationExpiry,
    int? oilChangeDueKm,
    DateTime? oilChangeDueAt,
  }) async {
    _name(name);
    if (odometerKm != null && odometerKm < 0) throw ArgumentError.value(odometerKm, 'odometerKm');
    final now = DateTime.now();
    final c = VehiclesCompanion(
      name: Value(name.trim()),
      makeModel: Value(_t(makeModel)),
      plateNo: Value(_t(plateNo)),
      fuelType: Value(_t(fuelType)),
      odometerKm: Value(odometerKm),
      insuranceExpiry: Value(insuranceExpiry),
      registrationExpiry: Value(registrationExpiry),
      oilChangeDueKm: Value(oilChangeDueKm),
      oilChangeDueAt: Value(oilChangeDueAt),
      updatedAt: Value(now),
    );
    if (id == null) {
      id = newId();
      await db.into(db.vehicles).insert(c.copyWith(id: Value(id), createdAt: Value(now)));
    } else {
      await (db.update(db.vehicles)..where((v) => v.id.equals(id!))).write(c);
    }
    final n = name.trim();
    await syncExpiryReminder(linkedEntity: 'vehicle_insurance', linkedId: id, kind: 'vehicle', title: 'Insurance due: $n', at: insuranceExpiry);
    await syncExpiryReminder(
        linkedEntity: 'vehicle_registration', linkedId: id, kind: 'vehicle', title: 'Registration / token due: $n', at: registrationExpiry);
    await syncExpiryReminder(
        linkedEntity: 'vehicle_oil', linkedId: id, kind: 'vehicle', title: 'Oil change due: $n', at: oilChangeDueAt, daysBefore: 0);
    return id;
  }

  Future<void> deleteVehicle(String id) async {
    for (final e in const ['vehicle_insurance', 'vehicle_registration', 'vehicle_oil']) {
      await _removeLinked(e, id);
    }
    await (db.delete(db.vehicles)..where((v) => v.id.equals(id))).go();
  }

  Stream<List<VehicleServiceRow>> watchServices(String vehicleId) => (db.select(db.vehicleServices)
        ..where((s) => s.vehicleId.equals(vehicleId))
        ..orderBy([(s) => OrderingTerm.desc(s.occurredAt)]))
      .watch();

  /// Logs fuel, a service or a repair. Raises the vehicle's odometer if the
  /// new reading is higher. Money is recorded in Finance by the caller when the
  /// user asks for it.
  Future<String> addService({
    required String vehicleId,
    required String kind,
    required DateTime occurredAt,
    int? odometerKm,
    double? liters,
    int? costMinor,
    String? transactionId,
    String? note,
  }) async {
    if (!const {'fuel', 'service', 'oil', 'repair', 'other'}.contains(kind)) throw ArgumentError.value(kind, 'kind');
    if (costMinor != null && costMinor < 0) throw ArgumentError.value(costMinor, 'costMinor');
    if (liters != null && liters < 0) throw ArgumentError.value(liters, 'liters');
    final id = newId();
    await db.transaction(() async {
      await db.into(db.vehicleServices).insert(VehicleServicesCompanion.insert(
            id: id,
            vehicleId: vehicleId,
            kind: kind,
            occurredAt: occurredAt,
            odometerKm: Value(odometerKm),
            liters: Value(liters),
            costMinor: Value(costMinor),
            transactionId: Value(transactionId),
            note: Value(_t(note)),
            createdAt: DateTime.now(),
          ));
      if (odometerKm != null) {
        final v = await (db.select(db.vehicles)..where((x) => x.id.equals(vehicleId))).getSingle();
        if ((v.odometerKm ?? -1) < odometerKm) {
          await (db.update(db.vehicles)..where((x) => x.id.equals(vehicleId)))
              .write(VehiclesCompanion(odometerKm: Value(odometerKm), updatedAt: Value(DateTime.now())));
        }
      }
    });
    return id;
  }

  Future<void> deleteService(String id) => (db.delete(db.vehicleServices)..where((s) => s.id.equals(id))).go();

  /// Fuel economy (km per litre) from consecutive full fuel logs with odometer
  /// readings. Null when there is not enough data.
  static double? kmPerLiter(List<VehicleServiceRow> services) {
    final fuel = services.where((s) => s.kind == 'fuel' && s.odometerKm != null && (s.liters ?? 0) > 0).toList()
      ..sort((a, b) => a.odometerKm!.compareTo(b.odometerKm!));
    if (fuel.length < 2) return null;
    final distance = fuel.last.odometerKm! - fuel.first.odometerKm!;
    final liters = fuel.skip(1).fold<double>(0, (s, f) => s + f.liters!);
    if (distance <= 0 || liters <= 0) return null;
    return distance / liters;
  }

  // Home ----------------------------------------------------------------
  Stream<List<HomeItemRow>> watchHomeItems() => (db.select(db.homeInventory)
        ..where((h) => h.isArchived.equals(false))
        ..orderBy([(h) => OrderingTerm.asc(h.kind), (h) => OrderingTerm.asc(h.name)]))
      .watch();

  Future<String> saveHomeItem({
    String? id,
    required String name,
    String kind = 'item',
    String? location,
    double quantity = 1,
    DateTime? purchaseDate,
    DateTime? expiryDate,
    DateTime? nextMaintenanceAt,
    String? note,
  }) async {
    _name(name);
    if (!const {'appliance', 'item', 'food'}.contains(kind)) throw ArgumentError.value(kind, 'kind');
    if (quantity < 0) throw ArgumentError.value(quantity, 'quantity');
    final now = DateTime.now();
    final c = HomeInventoryCompanion(
      name: Value(name.trim()),
      kind: Value(kind),
      location: Value(_t(location)),
      quantity: Value(quantity),
      purchaseDate: Value(purchaseDate),
      expiryDate: Value(expiryDate),
      nextMaintenanceAt: Value(nextMaintenanceAt),
      note: Value(_t(note)),
      updatedAt: Value(now),
    );
    if (id == null) {
      id = newId();
      await db.into(db.homeInventory).insert(c.copyWith(id: Value(id), createdAt: Value(now)));
    } else {
      await (db.update(db.homeInventory)..where((h) => h.id.equals(id!))).write(c);
    }
    await syncExpiryReminder(
        linkedEntity: 'home_expiry', linkedId: id, kind: 'home', title: 'Expires: ${name.trim()}', at: expiryDate, daysBefore: 2);
    await syncExpiryReminder(
        linkedEntity: 'home_maintenance', linkedId: id, kind: 'home', title: 'Maintenance: ${name.trim()}', at: nextMaintenanceAt, daysBefore: 0);
    return id;
  }

  Future<void> deleteHomeItem(String id) async {
    await _removeLinked('home_expiry', id);
    await _removeLinked('home_maintenance', id);
    await (db.delete(db.homeInventory)..where((h) => h.id.equals(id))).go();
  }

  // Warranties ------------------------------------------------------------
  Stream<List<WarrantyRow>> watchWarranties() =>
      (db.select(db.warranties)..orderBy([(w) => OrderingTerm.asc(w.expiresAt)])).watch();

  Future<String> saveWarranty({
    String? id,
    required String itemName,
    String? vendor,
    DateTime? purchaseDate,
    required DateTime expiresAt,
    String? documentId,
    String? note,
  }) async {
    _name(itemName);
    if (purchaseDate != null && expiresAt.isBefore(purchaseDate)) throw ArgumentError('warranty ends before purchase');
    final now = DateTime.now();
    final c = WarrantiesCompanion(
      itemName: Value(itemName.trim()),
      vendor: Value(_t(vendor)),
      purchaseDate: Value(purchaseDate),
      expiresAt: Value(expiresAt),
      documentId: Value(documentId),
      note: Value(_t(note)),
      updatedAt: Value(now),
    );
    if (id == null) {
      id = newId();
      await db.into(db.warranties).insert(c.copyWith(id: Value(id), createdAt: Value(now)));
    } else {
      await (db.update(db.warranties)..where((w) => w.id.equals(id!))).write(c);
    }
    await syncExpiryReminder(
        linkedEntity: 'warranty', linkedId: id, kind: 'home', title: 'Warranty ends: ${itemName.trim()}', at: expiresAt, daysBefore: 14);
    return id;
  }

  Future<void> deleteWarranty(String id) async {
    await _removeLinked('warranty', id);
    await (db.delete(db.warranties)..where((w) => w.id.equals(id))).go();
  }

  // Reminders ---------------------------------------------------------------
  /// Keeps exactly one reminder for ([linkedEntity], [linkedId]): removed when
  /// [at] is null, otherwise set [daysBefore] days ahead at 9:00. A date in the
  /// past schedules nothing new (the old reminder is still removed).
  Future<void> syncExpiryReminder({
    required String linkedEntity,
    required String linkedId,
    required String kind,
    required String title,
    required DateTime? at,
    int daysBefore = 7,
    bool yearly = false,
    DateTime? now,
  }) async {
    await _removeLinked(linkedEntity, linkedId);
    if (at == null) return;
    final n = now ?? DateTime.now();
    var when = DateTime(at.year, at.month, at.day, 9).subtract(Duration(days: daysBefore));
    if (when.isBefore(n)) {
      if (!DateTime(at.year, at.month, at.day, 9).isAfter(n)) return;
      when = n.add(const Duration(minutes: 5));
    }
    await reminders.create(
      title: title,
      startAt: when,
      kind: kind,
      recurrence: yearly ? RecurrenceRule.yearly : RecurrenceRule.once,
      linkedEntity: linkedEntity,
      linkedId: linkedId,
      now: n,
    );
  }

  Future<void> _removeLinked(String linkedEntity, String linkedId) async {
    final rows = await (db.select(db.reminders)
          ..where((r) => r.linkedEntity.equals(linkedEntity) & r.linkedId.equals(linkedId) & r.deletedAt.isNull()))
        .get();
    for (final r in rows) {
      await reminders.softDelete(r.id);
    }
  }
}
