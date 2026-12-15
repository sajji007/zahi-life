import 'package:material_ui/material_ui.dart';

/// Single source of truth for brand values. Screens must read from here (or
/// from the theme) and never hardcode brand colors or names.
class Brand {
  const Brand._();
  static const productName = 'Zahi Life';
  static const company = 'Zahi Tech';
  static const tagline = 'One App. Every Day. Everyone.';
  static const shortMark = 'ZL';

  static const deepBlue = Color(0xFF1249A8);
  static const royalBlue = Color(0xFF2563EB);
  static const green = Color(0xFF16A34A);
  static const white = Color(0xFFFFFFFF);
  static const lightBackground = Color(0xFFF4F7FC);
  static const darkText = Color(0xFF14213D);
  static const danger = Color(0xFFDC2626);
  static const warning = Color(0xFFD97706);
}
