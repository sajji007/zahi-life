import 'dart:async';

import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// Emits [load] once, then again whenever any of [tables] changes.
Stream<T> liveQuery<T>(AppDatabase db, Set<ResultSetImplementation> tables, Future<T> Function() load) async* {
  yield await load();
  await for (final _ in db.tableUpdates(TableUpdateQuery.onAllTables(tables))) {
    yield await load();
  }
}
