import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/dates.dart';
import '../../core/ids.dart';
import '../../database/app_database.dart';

/// Non-diagnostic wellness tracking. Values are what the user typed or what the
/// phone's step sensor reported (marked 'device'). Nothing here interprets
/// readings medically, and none of it is ever used for ads.
class WellnessRepository {
  WellnessRepository(this.db);
  final AppDatabase db;

  // Water ---------------------------------------------------------------
  Future<String> addWater(int ml, {DateTime? at}) async {
    if (ml <= 0 || ml > 5000) throw ArgumentError.value(ml, 'ml');
    final id = newId();
    final now = DateTime.now();
    await db.into(db.waterLogs).insert(WaterLogsCompanion.insert(id: id, amountMl: ml, loggedAt: at ?? now, createdAt: now));
    return id;
  }

  Future<void> deleteWater(String id) => (db.delete(db.waterLogs)..where((w) => w.id.equals(id))).go();

  Stream<int> watchWaterToday([DateTime? now]) {
    final s = Dates.startOfDay(now ?? DateTime.now());
    final e = s.add(const Duration(days: 1));
    final sum = db.waterLogs.amountMl.sum();
    final q = db.selectOnly(db.waterLogs)
      ..addColumns([sum])
      ..where(db.waterLogs.loggedAt.isBiggerOrEqualValue(s) & db.waterLogs.loggedAt.isSmallerThanValue(e));
    return q.watchSingle().map((r) => r.read(sum) ?? 0);
  }

  Future<List<int>> waterSeries(int days, [DateTime? now]) async {
    final end = Dates.startOfDay(now ?? DateTime.now()).add(const Duration(days: 1));
    final start = end.subtract(Duration(days: days));
    final rows = await (db.select(db.waterLogs)
          ..where((w) => w.loggedAt.isBiggerOrEqualValue(start) & w.loggedAt.isSmallerThanValue(end)))
        .get();
    final out = List<int>.filled(days, 0);
    for (final r in rows) {
      final i = Dates.startOfDay(r.loggedAt).difference(start).inDays;
      if (i >= 0 && i < days) out[i] += r.amountMl;
    }
    return out;
  }

  // Weight --------------------------------------------------------------
  Future<String> addWeight(double kg, {DateTime? at, String? note}) async {
    if (kg <= 0 || kg >= 700) throw ArgumentError.value(kg, 'kg');
    final id = newId();
    final now = DateTime.now();
    await db.into(db.weightLogs).insert(
        WeightLogsCompanion.insert(id: id, weightKg: kg, loggedAt: at ?? now, note: Value(note), createdAt: now));
    return id;
  }

  Future<void> deleteWeight(String id) => (db.delete(db.weightLogs)..where((w) => w.id.equals(id))).go();

  Stream<List<WeightLogRow>> watchWeights({int limit = 60}) => (db.select(db.weightLogs)
        ..orderBy([(w) => OrderingTerm.desc(w.loggedAt)])
        ..limit(limit))
      .watch();

  // Steps ---------------------------------------------------------------
  /// Manual entries replace the day's value; device readings never overwrite
  /// a manual entry for the same day.
  Future<void> setSteps(DateTime day, int steps, {String source = 'manual'}) async {
    if (steps < 0) throw ArgumentError.value(steps, 'steps');
    final key = Dates.ymd(day);
    final now = DateTime.now();
    final existing = await (db.select(db.stepLogs)..where((s) => s.logDate.equals(key))).getSingleOrNull();
    if (existing == null) {
      await db.into(db.stepLogs).insert(StepLogsCompanion.insert(
          id: newId(), logDate: key, steps: steps, source: Value(source), createdAt: now, updatedAt: now));
    } else if (!(existing.source == 'manual' && source == 'device')) {
      await (db.update(db.stepLogs)..where((s) => s.id.equals(existing.id)))
          .write(StepLogsCompanion(steps: Value(steps), source: Value(source), updatedAt: Value(now)));
    }
  }

  Stream<StepLogRow?> watchStepsFor(DateTime day) =>
      (db.select(db.stepLogs)..where((s) => s.logDate.equals(Dates.ymd(day)))).watchSingleOrNull();

  // Sleep ---------------------------------------------------------------
  Future<String> addSleep(DateTime start, DateTime end, {int? quality, String? note}) async {
    if (!end.isAfter(start)) throw ArgumentError('end must be after start');
    if (end.difference(start) > const Duration(hours: 24)) throw ArgumentError('too long');
    final id = newId();
    await db.into(db.sleepLogs).insert(SleepLogsCompanion.insert(
        id: id, startAt: start, endAt: end, quality: Value(quality), note: Value(note), createdAt: DateTime.now()));
    return id;
  }

  Future<void> deleteSleep(String id) => (db.delete(db.sleepLogs)..where((s) => s.id.equals(id))).go();

  Stream<List<SleepLogRow>> watchSleep({int limit = 30}) => (db.select(db.sleepLogs)
        ..orderBy([(s) => OrderingTerm.desc(s.startAt)])
        ..limit(limit))
      .watch();

  // Readings (manual) ----------------------------------------------------
  Future<String> addBloodPressure(int systolic, int diastolic, {int? pulse, DateTime? at, String? note}) async {
    if (systolic < 40 || systolic > 300 || diastolic < 20 || diastolic > 200) throw ArgumentError('out of range');
    final id = newId();
    final now = DateTime.now();
    await db.into(db.wellnessRecords).insert(WellnessRecordsCompanion.insert(
        id: id, kind: 'blood_pressure', systolic: Value(systolic), diastolic: Value(diastolic), pulse: Value(pulse),
        note: Value(note), recordedAt: at ?? now, createdAt: now));
    return id;
  }

  Future<String> addGlucose(double mgdl, {String? context, DateTime? at, String? note}) async {
    if (mgdl < 10 || mgdl > 1000) throw ArgumentError('out of range');
    final id = newId();
    final now = DateTime.now();
    await db.into(db.wellnessRecords).insert(WellnessRecordsCompanion.insert(
        id: id, kind: 'blood_glucose', glucoseMgdl: Value(mgdl), context: Value(context), note: Value(note),
        recordedAt: at ?? now, createdAt: now));
    return id;
  }

  Future<void> deleteRecord(String id) => (db.delete(db.wellnessRecords)..where((r) => r.id.equals(id))).go();

  Stream<List<WellnessRecordRow>> watchRecords({int limit = 100}) => (db.select(db.wellnessRecords)
        ..orderBy([(r) => OrderingTerm.desc(r.recordedAt)])
        ..limit(limit))
      .watch();

  // Medication schedules -------------------------------------------------
  Future<String> addMedication({
    required String name,
    String? dosage,
    String? instructions,
    required List<int> timesMin,
    DateTime? start,
    DateTime? end,
    String? reminderId,
  }) async {
    if (name.trim().isEmpty) throw ArgumentError('name');
    if (timesMin.isEmpty || timesMin.any((t) => t < 0 || t > 1439)) throw ArgumentError('times');
    final id = newId();
    final now = DateTime.now();
    await db.into(db.medicationSchedules).insert(MedicationSchedulesCompanion.insert(
        id: id, name: name.trim(), dosageText: Value(dosage), instructions: Value(instructions),
        times: Value(jsonEncode((timesMin.toSet().toList()..sort()))), startDate: start ?? now, endDate: Value(end),
        reminderId: Value(reminderId), createdAt: now, updatedAt: now));
    return id;
  }

  Stream<List<MedicationScheduleRow>> watchMedications() =>
      (db.select(db.medicationSchedules)..orderBy([(m) => OrderingTerm.asc(m.name)])).watch();

  Future<void> setMedicationActive(String id, bool active) => (db.update(db.medicationSchedules)..where((m) => m.id.equals(id)))
      .write(MedicationSchedulesCompanion(active: Value(active), updatedAt: Value(DateTime.now())));

  Future<void> deleteMedication(String id) => (db.delete(db.medicationSchedules)..where((m) => m.id.equals(id))).go();

  Future<void> logMedication(String scheduleId, DateTime scheduledAt, String status) =>
      db.into(db.medicationLogs).insertOnConflictUpdate(MedicationLogsCompanion.insert(
          id: newId(), scheduleId: scheduleId, scheduledAt: scheduledAt, status: status, actedAt: DateTime.now()));
}
