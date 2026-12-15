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

  /// Steps counted by the phone's step sensor since the app first read it
  /// today. Null when the device has no sensor or permission is missing.
  Future<int?> todaySteps() => _call<int>('todaySteps');
}
