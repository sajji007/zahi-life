import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/dates.dart';

/// The current time, refreshed every 30 seconds while something is showing it
/// and at once when the app comes back to the front. Screens that stay alive
/// (such as home) watch this so "next prayer" and "today" never go stale.
class ClockNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final timer = Timer.periodic(const Duration(seconds: 30), (_) => _tick());
    final life = AppLifecycleListener(onResume: _tick);
    ref.onDispose(() {
      timer.cancel();
      life.dispose();
    });
    return DateTime.now();
  }

  void _tick() => state = DateTime.now();
}

final clockProvider = NotifierProvider.autoDispose<ClockNotifier, DateTime>(ClockNotifier.new);

/// Midnight at the start of today. Changes only when the day changes.
final todayProvider = Provider.autoDispose<DateTime>((ref) => Dates.startOfDay(ref.watch(clockProvider)));
