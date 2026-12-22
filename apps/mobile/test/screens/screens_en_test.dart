import 'package:zahi_life/app/app_settings.dart';

import 'screen_harness.dart';

void main() {
  screenTests('en', const AppSettings(onboarded: true, displayName: 'Sajjad'));
  screenTests('en_senior', const AppSettings(onboarded: true, displayName: 'Sajjad', seniorMode: true));
}
