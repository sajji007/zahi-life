import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:zahi_life/database/app_database.dart';

AppDatabase openTestDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}
