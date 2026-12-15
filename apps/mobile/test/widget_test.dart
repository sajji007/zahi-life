import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zahi_life/app/app.dart';
import 'package:zahi_life/app/app_settings.dart';
import 'package:zahi_life/app/providers.dart';
import 'package:zahi_life/database/app_database.dart';

Widget _app(AppDatabase db, AppSettings s) => ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(s),
      ],
      child: const ZahiLifeApp(),
    );

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  testWidgets('first start shows onboarding welcome', (tester) async {
    await tester.pumpWidget(_app(db, const AppSettings()));
    await tester.pumpAndSettle();
    expect(find.textContaining('Zahi Life'), findsWidgets);
  });

  testWidgets('onboarded user lands on home with bottom navigation', (tester) async {
    await SettingsRepository(db).setEnabledModules(['finance', 'tasks', 'reminders', 'shopping', 'notes']);
    await tester.pumpWidget(_app(db, const AppSettings(onboarded: true, displayName: 'Sajjad')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Planner'), findsOneWidget);
    expect(find.text('Assistant'), findsOneWidget);
    expect(find.textContaining('Sajjad'), findsOneWidget);
    expect(find.text("Today's tasks"), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
