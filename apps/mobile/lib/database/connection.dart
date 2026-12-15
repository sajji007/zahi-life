import 'package:drift_flutter/drift_flutter.dart';

import 'app_database.dart';

/// Opens the on-device database. When [encryptionKey] is given the database is
/// encrypted with SQLite3MultipleCiphers (enabled through pubspec hooks).
AppDatabase openAppDatabase({String? encryptionKey}) {
  return AppDatabase(driftDatabase(
    name: 'zahi_life',
    native: DriftNativeOptions(
      setup: (db) {
        if (encryptionKey != null) {
          final escaped = encryptionKey.replaceAll("'", "''");
          db.execute("PRAGMA key = '$escaped'");
        }
      },
    ),
  ));
}

