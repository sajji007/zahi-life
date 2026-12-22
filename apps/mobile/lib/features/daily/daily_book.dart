import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../core/ids.dart';
import 'dishes.dart';

/// The household's daily records: things that come every day (milk, bread,
/// water), people who work at home, meter readings and what is cooked.
/// Stored on the phone and included in backups.

final _dayRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _monthRe = RegExp(r'^\d{4}-\d{2}$');

String? _str(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
double? _num(Object? v) => v is num && v.isFinite && v >= 0 ? v.toDouble() : null;
int? _int(Object? v) => v is int && v >= 0 ? v : null;
int daysInMonth(DateTime m) => DateTime(m.year, m.month + 1, 0).day;

/// Money paid for a month. [txnId] is the matching expense in Money.
class DailyPayment {
  const DailyPayment({required this.id, required this.month, required this.amountMinor, required this.paidOn, this.txnId});
  final String id;
  final String month; // yyyy-mm
  final int amountMinor;
  final String paidOn; // yyyy-mm-dd
  final String? txnId;

  Map<String, Object?> toJson() => {'id': id, 'm': month, 'a': amountMinor, 'd': paidOn, 't': txnId};
  static DailyPayment? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = _str(j['id']), m = _str(j['m']), a = _int(j['a']), d = _str(j['d']);
    if (id == null || m == null || a == null || d == null || !_monthRe.hasMatch(m) || !_dayRe.hasMatch(d)) return null;
    return DailyPayment(id: id, month: m, amountMinor: a, paidOn: d, txnId: _str(j['t']));
  }

  static List<DailyPayment> list(Object? j) => [if (j is List) for (final p in j) ?DailyPayment.fromJson(p)];
}

int _paid(List<DailyPayment> l, [String? month]) =>
    l.where((p) => month == null || p.month == month).fold(0, (a, p) => a + p.amountMinor);

/// Something delivered daily: milk, bread, water bottles, newspaper.
class Supply {
  const Supply({
    required this.id,
    required this.name,
    required this.unit,
    required this.qty,
    required this.rateMinor,
    this.phone,
    this.days = const {},
    this.payments = const [],
  });
  final String id, name, unit;

  /// The usual amount and today's price for one unit.
  final double qty;
  final int rateMinor;
  final String? phone;

  /// yyyy-mm-dd to (amount that came, price for one unit on that day). Zero
  /// means it did not come. A later price change leaves old days alone.
  final Map<String, (double, int)> days;
  final List<DailyPayment> payments;

  double? on(DateTime d) => days[Dates.ymd(d)]?.$1;

  double monthQty(String month) => days.entries.where((e) => e.key.startsWith(month)).fold(0, (a, e) => a + e.value.$1);
  int monthMinor(String month) =>
      days.entries.where((e) => e.key.startsWith(month)).fold(0, (a, e) => a + (e.value.$1 * e.value.$2).round());
  int daysCame(String month) => days.entries.where((e) => e.key.startsWith(month) && e.value.$1 > 0).length;
  int daysOff(String month) => days.entries.where((e) => e.key.startsWith(month) && e.value.$1 == 0).length;
  int paidFor(String month) => _paid(payments, month);
  int dueFor(String month) => monthMinor(month) - paidFor(month);

  /// Everything taken so far minus everything paid.
  int get totalDue => days.values.fold(0, (a, v) => a + (v.$1 * v.$2).round()) - _paid(payments);

  Supply mark(DateTime d, double? q) {
    final next = Map.of(days);
    final k = Dates.ymd(d);
    if (q == null) {
      next.remove(k);
    } else {
      // Correcting an old day keeps the price of that day.
      next[k] = (q, days[k]?.$2 ?? rateMinor);
    }
    return copy(days: next);
  }

  Supply copy({String? name, String? unit, double? qty, int? rateMinor, String? phone, Map<String, (double, int)>? days, List<DailyPayment>? payments}) =>
      Supply(
        id: id,
        name: name ?? this.name,
        unit: unit ?? this.unit,
        qty: qty ?? this.qty,
        rateMinor: rateMinor ?? this.rateMinor,
        phone: phone ?? this.phone,
        days: days ?? this.days,
        payments: payments ?? this.payments,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'unit': unit,
        'qty': qty,
        'rate': rateMinor,
        'phone': phone,
        'days': {for (final e in days.entries) e.key: [e.value.$1, e.value.$2]},
        'pay': [for (final p in payments) p.toJson()],
      };

  static Supply? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = _str(j['id']), name = _str(j['name']);
    if (id == null || name == null) return null;
    return Supply(
      id: id,
      name: name,
      unit: _str(j['unit']) ?? 'pcs',
      qty: _num(j['qty']) ?? 1,
      rateMinor: _int(j['rate']) ?? 0,
      phone: _str(j['phone']),
      days: {
        if (j['days'] is Map)
          for (final e in (j['days'] as Map).entries)
            if (e.key is String && _dayRe.hasMatch(e.key as String))
              if (e.value case [final num q, final int r] when q.isFinite && q >= 0 && r >= 0) e.key as String: (q.toDouble(), r),
      },
      payments: DailyPayment.list(j['pay']),
    );
  }
}

/// Someone who works at home for a monthly salary. Only days off are marked;
/// every other day counts as present.
class Worker {
  const Worker({
    required this.id,
    required this.name,
    this.role,
    required this.salaryMinor,
    required this.joined,
    this.phone,
    this.cutLeaves = false,
    this.freeLeaves = 0,
    this.leaves = const {},
    this.payments = const [],
  });
  final String id, name;
  final String? role;
  final int salaryMinor;
  final String joined; // yyyy-mm-dd
  final String? phone;

  /// Take salary off for days off beyond [freeLeaves] in a month.
  final bool cutLeaves;
  final int freeLeaves;
  final Map<String, double> leaves; // 1 = full day, 0.5 = half day
  final List<DailyPayment> payments;

  double leaveOn(DateTime d) => leaves[Dates.ymd(d)] ?? 0;
  double leavesIn(String month) => leaves.entries.where((e) => e.key.startsWith(month)).fold(0, (a, e) => a + e.value);

  /// Salary for [month]: the full amount, less the days before the person
  /// joined and, if chosen, less extra days off.
  int salaryFor(DateTime month) {
    final m = Dates.ym(month), n = daysInMonth(month);
    if (joined.substring(0, 7).compareTo(m) > 0) return 0;
    final worked = joined.startsWith(m) ? n - int.parse(joined.substring(8)) + 1 : n;
    final off = cutLeaves ? math.max(0.0, leavesIn(m) - freeLeaves) : 0.0;
    return math.max(0, (salaryMinor * (worked - off) / n).round());
  }

  int paidFor(String month) => _paid(payments, month);
  int dueFor(DateTime month) => salaryFor(month) - paidFor(Dates.ym(month));

  Worker mark(DateTime d, double off) {
    final next = Map.of(leaves);
    off <= 0 ? next.remove(Dates.ymd(d)) : next[Dates.ymd(d)] = off;
    return copy(leaves: next);
  }

  Worker copy({Map<String, double>? leaves, List<DailyPayment>? payments}) => Worker(
        id: id,
        name: name,
        role: role,
        salaryMinor: salaryMinor,
        joined: joined,
        phone: phone,
        cutLeaves: cutLeaves,
        freeLeaves: freeLeaves,
        leaves: leaves ?? this.leaves,
        payments: payments ?? this.payments,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'role': role,
        'salary': salaryMinor,
        'joined': joined,
        'phone': phone,
        'cut': cutLeaves,
        'free': freeLeaves,
        'off': leaves,
        'pay': [for (final p in payments) p.toJson()],
      };

  static Worker? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = _str(j['id']), name = _str(j['name']), joined = _str(j['joined']);
    if (id == null || name == null || joined == null || !_dayRe.hasMatch(joined)) return null;
    return Worker(
      id: id,
      name: name,
      role: _str(j['role']),
      salaryMinor: _int(j['salary']) ?? 0,
      joined: joined,
      phone: _str(j['phone']),
      cutLeaves: j['cut'] == true,
      freeLeaves: _int(j['free']) ?? 0,
      leaves: {
        if (j['off'] is Map)
          for (final e in (j['off'] as Map).entries)
            if (e.key is String && _dayRe.hasMatch(e.key as String))
              if (_num(e.value) case final v? when v > 0 && v <= 1) e.key as String: v,
      },
      payments: DailyPayment.list(j['pay']),
    );
  }
}

class MeterReading {
  const MeterReading(this.day, this.value, {this.bill = false});
  final String day; // yyyy-mm-dd
  final double value;

  /// This is the reading printed on a bill; units are counted from it.
  final bool bill;
}

/// An electricity, gas or water meter.
class Meter {
  const Meter({required this.id, required this.name, required this.kind, this.limit, this.readings = const []});
  final String id, name;
  final String kind; // electricity, gas, water

  /// Units the family wants to stay under until the next bill.
  final int? limit;

  /// Oldest first, never going down.
  final List<MeterReading> readings;

  MeterReading? get last => readings.isEmpty ? null : readings.last;

  /// Units are counted from the last bill reading, or the first reading.
  MeterReading? get start {
    if (readings.isEmpty) return null;
    for (final r in readings.reversed) {
      if (r.bill) return r;
    }
    return readings.first;
  }

  double get used => readings.isEmpty ? 0 : last!.value - start!.value;
  int get days => readings.isEmpty ? 0 : _gap(start!.day, last!.day);
  double? get perDay => days == 0 ? null : used / days;

  /// Units in 30 days at the present speed.
  int? get month => perDay == null ? null : (perDay! * 30).round();

  /// The day the limit will be crossed at the present speed, if it falls
  /// within 30 days of the start.
  DateTime? get limitDay {
    final l = limit, p = perDay;
    if (l == null || p == null || p <= 0 || used >= l) return null;
    final n = (l / p).floor();
    if (n >= 30) return null;
    final s = DateTime.parse(start!.day);
    return DateTime(s.year, s.month, s.day + n);
  }

  bool get overLimit => limit != null && used >= limit!;

  static int _gap(String a, String b) {
    final x = DateTime.parse(a), y = DateTime.parse(b);
    return DateTime.utc(y.year, y.month, y.day).difference(DateTime.utc(x.year, x.month, x.day)).inDays;
  }

  /// Adds a reading, replacing one of the same day. Returns null when it does
  /// not fit: lower than an earlier day or higher than a later one.
  Meter? add(MeterReading r) {
    final next = [for (final x in readings) if (x.day != r.day) x, r]..sort((a, b) => a.day.compareTo(b.day));
    for (var i = 1; i < next.length; i++) {
      if (next[i].value < next[i - 1].value) return null;
    }
    return copy(readings: next);
  }

  Meter copy({String? name, List<MeterReading>? readings}) =>
      Meter(id: id, name: name ?? this.name, kind: kind, limit: limit, readings: readings ?? this.readings);

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'kind': kind,
        'limit': limit,
        'r': [for (final r in readings) [r.day, r.value, r.bill]],
      };

  static Meter? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = _str(j['id']), name = _str(j['name']);
    if (id == null || name == null) return null;
    return Meter(
      id: id,
      name: name,
      kind: const {'electricity', 'gas', 'water'}.contains(j['kind']) ? j['kind'] as String : 'electricity',
      limit: _int(j['limit']),
      readings: [
        if (j['r'] is List)
          for (final r in j['r'] as List)
            if (r case [final String d, final num v, final bool b] when _dayRe.hasMatch(d) && v.isFinite) MeterReading(d, v.toDouble(), bill: b),
      ]..sort((a, b) => a.day.compareTo(b.day)),
    );
  }
}

class DailyBook {
  const DailyBook({this.supplies = const [], this.workers = const [], this.meters = const [], this.meals = const {}, this.dishes = const []});
  final List<Supply> supplies;
  final List<Worker> workers;
  final List<Meter> meters;

  /// yyyy-mm-dd to what is cooked that day.
  final Map<String, String> meals;

  /// The family's own dishes, besides the built-in ones.
  final List<Dish> dishes;

  bool get isEmpty => supplies.isEmpty && workers.isEmpty && meters.isEmpty && meals.isEmpty;

  /// A dish not cooked or planned within a week of [day].
  Dish? suggest(DateTime day, {math.Random? random, String? not}) {
    final near = {for (var i = -7; i <= 7; i++) if (i != 0) meals[Dates.ymd(DateTime(day.year, day.month, day.day + i))]};
    bool used(Dish d) => near.contains(d.name) || near.contains(d.ur) || d.name == not || d.ur == not;
    final all = [...dishes, ...builtInDishes];
    final free = [for (final d in all) if (!used(d)) d];
    final pick = free.isEmpty ? all : free;
    return pick.isEmpty ? null : pick[(random ?? math.Random()).nextInt(pick.length)];
  }

  Dish? dishNamed(String? name) {
    if (name == null) return null;
    for (final d in [...dishes, ...builtInDishes]) {
      if (d.name == name || d.ur == name) return d;
    }
    return null;
  }

  DailyBook copy({List<Supply>? supplies, List<Worker>? workers, List<Meter>? meters, Map<String, String>? meals, List<Dish>? dishes}) => DailyBook(
        supplies: supplies ?? this.supplies,
        workers: workers ?? this.workers,
        meters: meters ?? this.meters,
        meals: meals ?? this.meals,
        dishes: dishes ?? this.dishes,
      );

  Map<String, Object?> toJson() => {
        'supplies': [for (final s in supplies) s.toJson()],
        'workers': [for (final w in workers) w.toJson()],
        'meters': [for (final m in meters) m.toJson()],
        'meals': meals,
        'dishes': [for (final d in dishes) d.toJson()],
      };

  factory DailyBook.fromJson(Object? j) {
    if (j is! Map) return const DailyBook();
    List<T> l<T extends Object>(String k, T? Function(Object?) f) => [if (j[k] is List) for (final x in j[k] as List) ?f(x)];
    return DailyBook(
      supplies: l('supplies', Supply.fromJson),
      workers: l('workers', Worker.fromJson),
      meters: l('meters', Meter.fromJson),
      meals: {
        if (j['meals'] is Map)
          for (final e in (j['meals'] as Map).entries)
            if (e.key is String && _dayRe.hasMatch(e.key as String))
              if (_str(e.value) case final v?) e.key as String: v,
      },
      dishes: l('dishes', Dish.fromJson),
    );
  }
}

class DailyBookNotifier extends AsyncNotifier<DailyBook> {
  static const key = 'daily_book';

  @override
  Future<DailyBook> build() async {
    final raw = await ref.read(settingsRepoProvider).getRaw(key);
    if (raw == null) return const DailyBook();
    try {
      return DailyBook.fromJson(jsonDecode(raw));
    } catch (_) {
      return const DailyBook();
    }
  }

  Future<void> change(DailyBook Function(DailyBook b) f) async {
    await future; // never save over data that has not been read yet
    final next = f(state.requireValue);
    state = AsyncData(next);
    await ref.read(settingsRepoProvider).setRaw(key, jsonEncode(next.toJson()));
  }

  static List<T> _put<T>(List<T> l, T x, bool Function(T) same) => l.any(same) ? [for (final e in l) same(e) ? x : e] : [...l, x];

  Future<void> saveSupply(Supply s) => change((b) => b.copy(supplies: _put(b.supplies, s, (x) => x.id == s.id)));
  Future<void> deleteSupply(String id) => change((b) => b.copy(supplies: [for (final s in b.supplies) if (s.id != id) s]));

  /// [q] null clears the day, zero means it did not come.
  Future<void> markSupply(String id, DateTime day, double? q) =>
      change((b) => b.copy(supplies: [for (final s in b.supplies) s.id == id ? s.mark(day, q) : s]));

  Future<void> saveWorker(Worker w) => change((b) => b.copy(workers: _put(b.workers, w, (x) => x.id == w.id)));
  Future<void> deleteWorker(String id) => change((b) => b.copy(workers: [for (final w in b.workers) if (w.id != id) w]));
  Future<void> markLeave(String id, DateTime day, double off) =>
      change((b) => b.copy(workers: [for (final w in b.workers) w.id == id ? w.mark(day, off) : w]));

  Future<void> saveMeter(Meter m) => change((b) => b.copy(meters: _put(b.meters, m, (x) => x.id == m.id)));
  Future<void> deleteMeter(String id) => change((b) => b.copy(meters: [for (final m in b.meters) if (m.id != id) m]));

  Future<void> setMeal(DateTime day, String? dish) => change((b) {
        final m = Map.of(b.meals);
        dish == null || dish.trim().isEmpty ? m.remove(Dates.ymd(day)) : m[Dates.ymd(day)] = dish.trim();
        return b.copy(meals: m);
      });
  Future<void> saveDish(Dish d) => change((b) => b.copy(dishes: _put(b.dishes, d, (x) => x.name == d.name)));

  /// Pays a supplier or worker for [month] and writes the same amount as an
  /// expense in Money, so it is typed once.
  Future<void> pay({String? supplyId, String? workerId, required String month, required int amountMinor, required String note}) async {
    if (amountMinor <= 0) throw ArgumentError('amount');
    final now = DateTime.now();
    final txn = await ref.read(financeRepoProvider).addTransaction(
          kind: 'expense',
          amountMinor: amountMinor,
          currency: ref.read(settingsProvider).currency,
          categoryId: supplyId != null ? 'cat_groceries' : 'cat_bills',
          occurredAt: now,
          note: note,
        );
    final p = DailyPayment(id: newId(), month: month, amountMinor: amountMinor, paidOn: Dates.ymd(now), txnId: txn);
    await change((b) => b.copy(
          supplies: [for (final s in b.supplies) s.id == supplyId ? s.copy(payments: [...s.payments, p]) : s],
          workers: [for (final w in b.workers) w.id == workerId ? w.copy(payments: [...w.payments, p]) : w],
        ));
  }

  /// Takes a payment back, together with its expense.
  Future<void> undoPayment(String paymentId) async {
    final b = await future;
    final p = [for (final s in b.supplies) ...s.payments, for (final w in b.workers) ...w.payments].where((p) => p.id == paymentId).firstOrNull;
    if (p == null) return;
    if (p.txnId case final t?) await ref.read(financeRepoProvider).deleteTransaction(t);
    List<DailyPayment> cut(List<DailyPayment> l) => [for (final x in l) if (x.id != paymentId) x];
    await change((b) => b.copy(
          supplies: [for (final s in b.supplies) s.copy(payments: cut(s.payments))],
          workers: [for (final w in b.workers) w.copy(payments: cut(w.payments))],
        ));
  }
}

final dailyBookProvider = AsyncNotifierProvider<DailyBookNotifier, DailyBook>(DailyBookNotifier.new);
