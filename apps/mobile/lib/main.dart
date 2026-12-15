import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/app_settings.dart';
import 'app/providers.dart';
import 'database/app_database.dart';
import 'database/connection.dart';
import 'features/security/security_service.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('en');
  await initializeDateFormatting('ur');

  AppDatabase db;
  AppSettings settings;
  try {
    final key = await SecurityService().databaseKey();
    db = openAppDatabase(encryptionKey: key);
    settings = await SettingsRepository(db).load();
  } catch (e) {
    runApp(StartupErrorApp(error: e));
    return;
  }

  final notifications = NotificationService();
  await notifications.init();

  runApp(ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      initialSettingsProvider.overrideWithValue(settings),
      notificationServiceProvider.overrideWithValue(notifications),
    ],
    child: const ZahiLifeApp(),
  ));
}

/// Shown only if the encrypted database cannot be opened (for example if the
/// phone lost the secure key). Nothing is deleted automatically.
class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({super.key, required this.error});
  final Object error;
  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.lock_reset, size: 64),
                const SizedBox(height: 16),
                const Text('Zahi Life could not open its secure storage.', textAlign: TextAlign.center, style: TextStyle(fontSize: 18)),
                const SizedBox(height: 8),
                const Text(
                  'Your data has not been deleted. Restart the phone and try again. If this keeps happening, '
                  'restore from a backup file after reinstalling.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Text('$error', style: const TextStyle(fontSize: 11), textAlign: TextAlign.center),
              ]),
            ),
          ),
        ),
      );
}
