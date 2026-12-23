import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zahi_life/app/app.dart';
import 'package:zahi_life/app/app_settings.dart';
import 'package:zahi_life/app/modules.dart';
import 'package:zahi_life/app/providers.dart';
import 'package:zahi_life/app/router.dart';
import 'package:zahi_life/database/app_database.dart';
import 'package:zahi_life/features/daily/daily_book.dart';

/// Uses the app the way a person does: opens each form, presses Save with
/// nothing written (a message must be visible), fills it, saves, and looks
/// for the new entry on the screen.
typedef Form = ({String name, String route, Finder open, String? error, Map<String, String> fill, String button, String shows});

Finder get _add => find.byWidgetPredicate((w) => w is FloatingActionButton && w.heroTag != 'voice');

final _forms = <Form>[
  (name: 'expense', route: '/more/finance/transactions', open: _add, error: 'Enter an amount greater than zero.', fill: {'Amount': '۱۲۰', 'Note (optional)': 'Tea'}, button: 'Save', shows: 'Tea'),
  (name: 'budget', route: '/more/finance/budgets', open: _add, error: 'Enter an amount greater than zero.', fill: {'Monthly limit': '5000'}, button: 'Save', shows: '5,000'),
  (name: 'debt', route: '/more/finance/debts', open: _add, error: 'Enter a name and an amount.', fill: {'Person': 'Waqas', 'Amount': '900'}, button: 'Save', shows: 'Waqas'),
  (name: 'goal', route: '/more/finance/goals', open: _add, error: null, fill: {'#0': 'Bike', '#1': '9000'}, button: 'Save', shows: 'Bike'),
  (name: 'bill', route: '/more/finance/bills', open: _add, error: 'Enter a name and an amount.', fill: {'Bill name (e.g. Electricity)': 'Bijli', 'Amount': '4000'}, button: 'Save', shows: 'Bijli'),
  (name: 'subscription', route: '/more/finance/subscriptions', open: _add, error: null, fill: {'#0': 'Net', '#1': '2000'}, button: 'Save', shows: 'Net'),
  (name: 'account', route: '/more/finance/accounts', open: _add, error: null, fill: {'#0': 'Easypaisa'}, button: 'Save', shows: 'Easypaisa'),
  (name: 'task', route: '/planner', open: _add, error: 'Please write what needs to be done.', fill: {'Task': 'Send fee'}, button: 'Save', shows: 'Send fee'),
  (name: 'reminder', route: '/more/reminders', open: _add, error: 'Please write what to remind you about.', fill: {'#0': 'Doctor'}, button: 'Save', shows: 'Doctor'),
  (name: 'medicine', route: '/more/wellness', open: _add, error: 'Write the medicine name.', fill: {'Medicine name': 'Panadol'}, button: 'Save', shows: 'Panadol'),
  (name: 'shopping list', route: '/more/shopping', open: _add, error: null, fill: {'#0': 'Shaadi'}, button: 'Create', shows: 'Shaadi'),
  (name: 'habit', route: '/more/habits', open: _add, error: 'Please enter a name.', fill: {'Habit': 'Walk'}, button: 'Save', shows: 'Walk'),
  (name: 'medical', route: '/more/health/records', open: _add, error: 'Write a title.', fill: {'Title (for example: blood test, polio drops)': 'CBC'}, button: 'Save', shows: 'CBC'),
  (name: 'document', route: '/more/documents', open: _add, error: 'Please enter a title.', fill: {'Title (e.g. CNIC, passport)': 'Licence'}, button: 'Save', shows: 'Licence'),
  (name: 'family', route: '/more/records', open: _add, error: null, fill: {'#0': 'Ammi'}, button: 'Save', shows: 'Ammi'),
  (name: 'place', route: '/more/places', open: _add, error: 'Name and location are needed.', fill: {'Name': 'Dukan', 'Latitude': '29.5', 'Longitude': '72.2'}, button: 'Save', shows: 'Dukan'),
  (name: 'milk', route: '/more/daily', open: find.text('Milk'), error: 'Write the name, the daily amount and the price.', fill: {'Price of one litre': '200'}, button: 'Save', shows: 'Came: 1 litre'),
];

void main() {
  setUp(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);

  testWidgets('every form says what is missing, then saves', (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(800, 1800);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());

    Future<void> settle([int n = 6]) async {
      for (var i = 0; i < n; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    Future<void> press(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(f);
      await settle();
    }

    try {
      await SettingsRepository(db).setEnabledModules([...Modules.keys]);
      await tester.pumpWidget(ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db), initialSettingsProvider.overrideWithValue(const AppSettings(onboarded: true, displayName: 'Sajjad'))],
        child: const ZahiLifeApp(),
      ));
      await settle();
      final c = ProviderScope.containerOf(tester.element(find.byType(ZahiLifeApp)));
      final router = c.read(routerProvider);
      final bad = <String>[];

      for (final f in _forms) {
        try {
          router.go(f.route);
          await settle();
          if (f.name == 'medicine') await press(find.text('Medicines'));
          await press(f.open.last);
          final save = find.widgetWithText(FilledButton, f.button).last;
          if (f.error case final e?) {
            await press(save);
            expect(find.text(e), findsOneWidget, reason: 'message for the empty form');
          }
          for (final MapEntry(key: label, value: text) in f.fill.entries) {
            final field = label.startsWith('#') ? find.byType(TextField).at(int.parse(label.substring(1))) : find.widgetWithText(TextField, label);
            await tester.ensureVisible(field.last);
            await tester.enterText(field.last, text);
            await tester.pump(const Duration(milliseconds: 50));
          }
          // Let the message at the top go away before pressing again.
          await settle();
          await tester.pump(const Duration(seconds: 4));
          // With the keyboard open, Save must still be the thing that is pressed.
          tester.view.viewInsets = const FakeViewPadding(bottom: 600);
          await settle(3);
          await press(save);
          tester.view.resetViewInsets();
          await settle();
          expect(find.textContaining(f.shows), findsWidgets, reason: 'new entry on the screen');
          expect(find.byType(BottomSheet), findsNothing, reason: 'form closed');
          final e = tester.takeException();
          if (e != null) throw e;
        } catch (e) {
          bad.add('${f.name}: ${'$e'.split('\n').take(6).join(' ')}');
          tester.takeException();
          while (router.canPop()) {
            router.pop();
            await settle(3);
          }
        }
      }
      expect(bad, isEmpty, reason: bad.join('\n'));
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 8));
      await db.close();
    }
  }, timeout: const Timeout(Duration(minutes: 6)));

  testWidgets('home: mic every time, back button, one-tap day', (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(800, 1800);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    Future<void> settle([int n = 8]) async {
      for (var i = 0; i < n; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    try {
      await SettingsRepository(db).setEnabledModules([...Modules.keys]);
      await tester.pumpWidget(ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db), initialSettingsProvider.overrideWithValue(const AppSettings(onboarded: true, displayName: 'Sajjad'))],
        child: const ZahiLifeApp(),
      ));
      await settle();
      final c = ProviderScope.containerOf(tester.element(find.byType(ZahiLifeApp)));
      final router = c.read(routerProvider);
      String at() => router.state.uri.path;

      // There is no recogniser in a test, so each press must say so.
      const sorry = 'Voice input is not available here. You can type the command instead.';
      for (var i = 0; i < 2; i++) {
        router.go('/home');
        await settle();
        await tester.tap(find.byWidgetPredicate((w) => w is FloatingActionButton && w.heroTag == 'voice'));
        await settle();
        expect(at(), '/assistant');
        expect(find.text(sorry), findsOneWidget, reason: 'press ${i + 1}');
        await tester.pump(const Duration(seconds: 5));
        await settle();
      }

      router.go('/home');
      await settle();
      await tester.tap(find.text('Daily household').first);
      await settle();
      expect(find.text('House staff'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle();
      expect(at(), '/home');

      await c.read(dailyBookProvider.notifier).saveSupply(const Supply(id: 's', name: 'Doodh', unit: 'L', qty: 2, rateMinor: 20000));
      final task = await c.read(taskRepoProvider).add(title: 'Pay the plumber', dueAt: DateTime.now());
      await settle();
      expect(find.text('0 of 2 done'), findsOneWidget);
      await tester.ensureVisible(find.text('Doodh'));
      await settle(2);
      await tester.tap(find.text('Doodh'));
      await settle();
      expect(c.read(dailyBookProvider).requireValue.supplies.single.on(DateTime.now()), 2);
      await tester.ensureVisible(find.text('Pay the plumber'));
      await settle(2);
      await tester.tap(find.text('Pay the plumber'));
      await settle();
      expect((await tester.runAsync(() => (db.select(db.tasks)..where((t) => t.id.equals(task))).getSingle()))!.status, 'done');
      expect(find.text('All done!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 8));
      await db.close();
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
}
