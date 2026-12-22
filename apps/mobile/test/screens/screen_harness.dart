import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zahi_life/app/app.dart';
import 'package:zahi_life/app/app_settings.dart';
import 'package:zahi_life/app/modules.dart';
import 'package:zahi_life/app/providers.dart';
import 'package:zahi_life/app/router.dart';
import 'package:zahi_life/core/dates.dart';
import 'package:zahi_life/database/app_database.dart';
import 'package:zahi_life/features/daily/daily_book.dart';
import 'package:zahi_life/features/habits/habits_repository.dart';
import 'package:zahi_life/features/health/health_book.dart';
import 'package:zahi_life/features/health/medical_records.dart';
import 'package:zahi_life/features/islam/islam_settings.dart';
import 'package:zahi_life/features/islam/prayer_log.dart';
import 'package:zahi_life/features/islam/prayer_times.dart';

/// Opens every screen of the real app with data in it. A screen that throws
/// or draws outside its box fails the test. With ZL_SHOTS set to a folder,
/// each screen is also saved there as a picture to look at.
final _shots = Platform.environment['ZL_SHOTS'];

const routes = <String>[
  '/home', '/planner', '/assistant', '/reports', '/reports/week', '/more', //
  '/more/finance', '/more/finance/transactions', '/more/finance/budgets', '/more/finance/debts', '/more/finance/goals',
  '/more/finance/bills', '/more/finance/subscriptions', '/more/finance/accounts', '/more/finance/sms', '/more/finance/import',
  '/more/daily', '/more/reminders', '/more/shopping', '/more/notes', '/more/places', '/more/wellness', '/more/health', '/more/health/records',
  '/more/islam', '/more/islam/log', '/more/islam/duas', '/more/islam/tasbeeh', '/more/habits', '/more/tools', '/more/records',
  '/more/documents', '/more/settings', '/more/settings/appearance', '/more/settings/modules', '/more/settings/backup', '/more/settings/about',
];

Future<void> loadFonts({required bool urdu}) async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  Future<ByteData> read(String path) async => ByteData.sublistView(await File(path).readAsBytes());
  final fonts = '$root/bin/cache/artifacts/material_fonts';
  final icons = File('$fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(read(icons.path))).load();
  final text = FontLoader('Roboto');
  var any = false;
  if (urdu) {
    for (final f in Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf'))) {
      text.addFont(read(f.path));
      any = true;
    }
  } else {
    for (final w in ['Regular', 'Medium', 'Bold', 'Black']) {
      final f = File('$fonts/Roboto-$w.ttf');
      if (f.existsSync()) {
        text.addFont(read(f.path));
        any = true;
      }
    }
  }
  if (any) await text.load();
}

Future<void> _seed(ProviderContainer c, AppDatabase db) async {
  final now = DateTime.now();
  DateTime ago(int days) => DateTime(now.year, now.month, now.day - days, 11);
  final money = c.read(financeRepoProvider);
  for (var i = 0; i < 9; i++) {
    await money.addTransaction(
        kind: 'expense', amountMinor: 35000 + i * 17500, currency: 'PKR', categoryId: i.isEven ? 'cat_groceries' : 'cat_bills', occurredAt: ago(i), note: 'Sabzi mandi');
  }
  await money.addTransaction(kind: 'income', amountMinor: 8500000, currency: 'PKR', occurredAt: ago(1), note: 'Salary');
  await money.addDebt(person: 'Muhammad Shahzad', direction: 'receivable', amountMinor: 1250000, currency: 'PKR');
  await money.addDebt(person: 'Ali', direction: 'payable', amountMinor: 300000, currency: 'PKR');
  await money.addSavingsGoal('Motorcycle', 18000000);
  await money.addBill(name: 'Bijli ka bill', amountMinor: 640000, currency: 'PKR', dueAt: now.add(const Duration(days: 3)));
  await money.addSubscription('Internet package', 250000, 'PKR', 'monthly', null);
  final tasks = c.read(taskRepoProvider);
  await tasks.add(title: 'Send the school fee', dueAt: now.add(const Duration(minutes: 5)));
  await tasks.complete(await tasks.add(title: 'Call the plumber', dueAt: now));
  await c.read(reminderRepoProvider).create(title: 'Doctor', startAt: now.add(const Duration(days: 1)));
  final wellness = c.read(wellnessRepoProvider);
  await wellness.addWater(750);
  await wellness.setSteps(now, 4200);
  await wellness.addSleep(DateTime(now.year, now.month, now.day - 1, 23), DateTime(now.year, now.month, now.day, 6));
  final habits = HabitsRepository(db);
  await habits.increment(await habits.addHabit(name: 'Morning walk'));
  await habits.addHabit(name: 'Read two pages');
  final shopping = c.read(shoppingRepoProvider);
  final list = await shopping.defaultListId();
  await shopping.addItem(list, 'cheeni', quantity: 2, unit: 'kg', estimatedMinor: 32000);
  await shopping.addItem(list, 'doodh', quantity: 1, unit: 'L');
  await c.read(notesRepoProvider).save(title: 'Ghar ka kaam', body: 'Paint and curtains');

  final daily = c.read(dailyBookProvider.notifier);
  await daily.saveSupply(const Supply(id: 's1', name: 'Doodh', unit: 'L', qty: 2, rateMinor: 22000));
  await daily.saveSupply(const Supply(id: 's2', name: 'Pani', unit: 'bottle', qty: 1, rateMinor: 8000));
  for (var i = 1; i < 12; i++) {
    await daily.markSupply('s1', ago(i), i == 4 ? 0 : 2);
  }
  await daily.markSupply('s2', now, 1);
  await daily.saveWorker(const Worker(id: 'w1', name: 'Rani', role: 'Safai', salaryMinor: 1500000, joined: '2026-01-01', cutLeaves: true, freeLeaves: 2));
  await daily.markLeave('w1', ago(3), 1);
  await daily.saveMeter(const Meter(id: 'm1', name: 'Bijli', kind: 'electricity', limit: 200)
      .add(MeterReading(Dates.ymd(ago(12)), 4100, bill: true))!
      .add(MeterReading(Dates.ymd(ago(1)), 4205))!);
  await daily.setMeal(now, 'Aloo gosht');

  await c.read(healthBookProvider.notifier).saveDoctor(const Doctor(id: 'd1', name: 'Dr Amna Khan', specialty: 'Heart', clinic: 'City Hospital', phone: '0300 0000000'));
  final med = c.read(medicalBookProvider.notifier);
  await med.savePerson(const HealthPerson(
      id: HealthPerson.meId, name: 'Sajjad', blood: 'B+', allergies: 'Penicillin', conditions: 'Sugar', medicines: 'Metformin', contactName: 'Waqas', contactPhone: '0300 0000000'));
  await med.savePerson(const HealthPerson(id: 'p2', name: 'Ammi'));
  await med.saveRecord(MedicalRecord(id: 'r1', type: 'report', title: 'Blood test (CBC)', date: ago(4), doctorId: 'd1', place: 'Chughtai Lab', nextDue: now.add(const Duration(days: 90))),
      reminderTitle: 'Medical: Blood test');
  await med.saveRecord(MedicalRecord(id: 'r2', type: 'vaccine', title: 'Flu vaccine', date: ago(40)), reminderTitle: 'x');

  await c.read(islamSettingsProvider.notifier).change((s) => s.copyWith(place: 'Bahawalpur', lat: 29.3956, lng: 71.6836), resyncAlerts: false);
  await c.read(prayerLogProvider.notifier).change((l) {
    var x = l;
    for (var d = 1; d < 5; d++) {
      for (final p in fivePrayers) {
        x = x.withMark(ago(d), p, d == 4 && p == Prayer.fajr ? PrayerMark.missed : (p == Prayer.isha ? PrayerMark.jamaat : PrayerMark.onTime));
      }
    }
    return x.withMark(now, Prayer.fajr, PrayerMark.onTime).withQaza(Prayer.asr, 12).withFast(ago(1), true);
  });
}

void screenTests(String name, AppSettings settings, {Size size = const Size(360, 780)}) {
  testWidgets('every screen opens: $name', (tester) async {
    await tester.runAsync(() => loadFonts(urdu: settings.language == 'ur'));
    rootBundle.clear(); // a load begun in an earlier test never ends in this one
    debugDisableShadows = false;
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size * 2;
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    final boundary = GlobalKey();
    final bad = <String>[];

    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    try {
      await SettingsRepository(db).setEnabledModules([...Modules.keys]);
      await tester.pumpWidget(RepaintBoundary(
        key: boundary,
        child: ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db), initialSettingsProvider.overrideWithValue(settings)],
          child: const ZahiLifeApp(),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      final c = ProviderScope.containerOf(tester.element(find.byType(ZahiLifeApp)));
      await _seed(c, db);
      await settle();
      final listId = await c.read(shoppingRepoProvider).defaultListId();
      for (final r in [...routes, '/more/shopping/$listId']) {
        c.read(routerProvider).go(r);
        await settle();
        final e = tester.takeException();
        if (e != null) bad.add('$r: ${'$e'.split('\n').take(3).join(' ')}');
        final out = _shots;
        if (out != null) {
          final file = '$name${r.replaceAll(listId, 'list').replaceAll('/', '_')}.png';
          await tester.runAsync(() async {
            final img = await (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
            final png = await img.toByteData(format: ui.ImageByteFormat.png);
            await File('$out/$file').create(recursive: true).then((f) => f.writeAsBytes(png!.buffer.asUint8List()));
          });
        }
      }
      for (final (tab, open) in [(0, 'Doodh'), (1, null), (2, 'Rani · Safai'), (3, null)]) {
        c.read(routerProvider).go('/more/daily');
        await settle();
        DefaultTabController.of(tester.element(find.byType(TabBarView).last)).animateTo(tab);
        await settle();
        Future<void> look(String n) async {
          final e = tester.takeException();
          if (e != null) bad.add('daily $n: ${'$e'.split('\n').take(3).join(' ')}');
          final out = _shots;
          if (out == null) return;
          await tester.runAsync(() async {
            final img = await (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
            final png = await img.toByteData(format: ui.ImageByteFormat.png);
            await File('$out/${name}_daily_$n.png').create(recursive: true).then((f) => f.writeAsBytes(png!.buffer.asUint8List()));
          });
        }

        await look('$tab');
        if (open != null) {
          await tester.tap(find.text(open).last);
          await settle();
          await look('${tab}_open');
          Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
          await settle();
        }
      }
      expect(bad, isEmpty, reason: bad.join('\n'));
    } finally {
      debugDisableShadows = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      await db.close();
    }
  }, timeout: const Timeout(Duration(minutes: 8)));
}
