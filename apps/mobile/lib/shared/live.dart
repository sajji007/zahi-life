import 'dart:async';

import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// Emits [load] once, then again whenever any of [tables] changes. It listens
/// before the first load, so a change made while loading is not missed, and
/// several changes during one load cause a single reload.
Stream<T> liveQuery<T>(AppDatabase db, Set<ResultSetImplementation> tables, Future<T> Function() load) {
  late final StreamController<T> out;
  StreamSubscription<void>? sub;
  var busy = false, again = false;

  Future<void> run() async {
    if (busy) {
      again = true;
      return;
    }
    busy = true;
    try {
      do {
        again = false;
        try {
          final v = await load();
          if (!out.isClosed) out.add(v);
        } catch (e, s) {
          if (!out.isClosed) out.addError(e, s);
        }
      } while (again && !out.isClosed);
    } finally {
      busy = false;
    }
  }

  out = StreamController<T>(
    onListen: () {
      sub = db.tableUpdates(TableUpdateQuery.onAllTables(tables)).listen((_) => run());
      run();
    },
    onCancel: () async {
      final s = sub;
      sub = null;
      unawaited(out.close());
      await s?.cancel();
    },
  );
  return out.stream;
}
