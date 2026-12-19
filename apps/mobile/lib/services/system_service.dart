import 'package:flutter/services.dart';

/// Android capability checks implemented in Kotlin (SystemChannel.kt).
/// Every call degrades safely when the platform side is missing.
class SystemService {
  SystemService({MethodChannel? channel}) : _ch = channel ?? const MethodChannel('pk.zahi.life/system');
  final MethodChannel _ch;

  Future<T?> _call<T>(String m) async {
    try {
      return await _ch.invokeMethod<T>(m);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<bool?> canScheduleExactAlarms() => _call<bool>('canScheduleExactAlarms');
  Future<bool?> isIgnoringBatteryOptimizations() => _call<bool>('isIgnoringBatteryOptimizations');
  Future<void> openBatterySettings() => _call<void>('openBatterySettings');
  Future<void> openExactAlarmSettings() => _call<void>('openExactAlarmSettings');
  Future<void> openAppSettings() => _call<void>('openAppSettings');
  Future<bool> hasStepSensor() async => await _call<bool>('hasStepSensor') ?? false;

  /// Today's steps from the phone's step counter (read now). Null when the
  /// device has no sensor, permission is missing or no reading came.
  Future<int?> todaySteps() => _call<int>('todaySteps');

  /// Daily totals the phone counted in the background, "yyyy-MM-dd" to steps.
  Future<Map<String, int>> stepHistory() async {
    try {
      final m = await _ch.invokeMapMethod<String, int>('stepHistory');
      return m ?? const {};
    } catch (_) {
      return const {};
    }
  }

  /// Starts or stops the light background reading (about every 30 minutes).
  Future<void> startStepTracking() => _call<void>('startStepTracking');
  Future<void> stopStepTracking() => _call<void>('stopStepTracking');
}
