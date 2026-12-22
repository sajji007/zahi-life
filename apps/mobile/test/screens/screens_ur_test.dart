import 'dart:ui' show Size;

import 'package:zahi_life/app/app_settings.dart';

import 'screen_harness.dart';

void main() {
  // Tall page, so the pictures show most of each screen.
  screenTests('ur', const AppSettings(onboarded: true, displayName: 'سجاد', language: 'ur'), size: const Size(360, 1300));
}
