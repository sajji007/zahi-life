import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';

/// Whether the user turned on automatic step counting.
const autoStepsKey = 'auto_steps';

final autoStepsProvider = FutureProvider<bool>((ref) async => await ref.watch(settingsRepoProvider).getRaw(autoStepsKey) == '1');

/// The days to write from the phone's background counts: only valid dates in
/// the last [days] days, today included, with sane totals.
Map<DateTime, int> stepDaysToSave(Map<String, int> history, DateTime now, {int days = 7}) {
  final out = <DateTime, int>{};
  final today = DateTime(now.year, now.month, now.day);
  for (final e in history.entries) {
    final d = DateTime.tryParse(e.key);
    if (d == null || Dates.ymd(d) != e.key) continue;
    final age = today.difference(DateTime(d.year, d.month, d.day)).inDays;
    if (age < 0 || age >= days) continue;
    if (e.value < 0 || e.value > 200000) continue;
    out[DateTime(d.year, d.month, d.day)] = e.value;
  }
  return out;
}

/// Copies the phone's step counts into the wellness log. Entries the user
/// typed themselves are never replaced (see WellnessRepository.setSteps).
Future<int> syncDeviceSteps(Ref ref, {DateTime? now}) async {
  try {
    final flags = await ref.read(flagsProvider.future);
    if (!flags.stepCounter || !flags.basicWellness) return 0;
    if (await ref.read(settingsRepoProvider).getRaw(autoStepsKey) != '1') return 0;
    if (!await Permission.activityRecognition.isGranted) return 0;
    final sys = ref.read(systemServiceProvider);
    await sys.todaySteps(); // fresh reading for today
    final days = stepDaysToSave(await sys.stepHistory(), now ?? DateTime.now());
    final repo = ref.read(wellnessRepoProvider);
    for (final e in days.entries) {
      await repo.setSteps(e.key, e.value, source: 'device');
    }
    return days.length;
  } catch (_) {
    return 0;
  }
}

/// Turns automatic counting on (asks for the activity permission) or off.
Future<bool> setAutoSteps(WidgetRef ref, bool on) async {
  final sys = ref.read(systemServiceProvider);
  if (on) {
    if (!await sys.hasStepSensor()) return false;
    if (!await Permission.activityRecognition.request().isGranted) return false;
    await sys.startStepTracking();
  } else {
    await sys.stopStepTracking();
  }
  await ref.read(settingsRepoProvider).setRaw(autoStepsKey, on ? '1' : '0');
  ref.invalidate(autoStepsProvider);
  return true;
}

final stepSyncProvider = Provider<Future<int> Function()>((ref) => () => syncDeviceSteps(ref));
