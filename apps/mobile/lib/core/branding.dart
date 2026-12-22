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

  // Bright accents used for module tiles and 3D cards.
  static const purple = Color(0xFF7C3AED);
  static const teal = Color(0xFF0D9488);
  static const orange = Color(0xFFF97316);
  static const pink = Color(0xFFDB2777);
  static const amber = Color(0xFFF59E0B);
  static const sky = Color(0xFF0EA5E9);
  static const indigo = Color(0xFF4F46E5);
  static const rose = Color(0xFFE11D48);
  static const emerald = Color(0xFF059669);

  /// Colour for each module, so every part of the app is easy to tell apart.
  static const moduleColors = <String, Color>{
    'finance': emerald,
    'tasks': royalBlue,
    'daily': sky,
    'reminders': orange,
    'shopping': pink,
    'notes': amber,
    'places': teal,
    'wellness': rose,
    'health': rose,
    'habits': purple,
    'records': indigo,
    'documents': sky,
    'tools': teal,
    'reports': indigo,
    'islam': emerald,
    'assistant': royalBlue,
  };

  static Color accentFor(String key) => moduleColors[key] ?? royalBlue;

  /// The main header gradient.
  static const heroGradient = [Color(0xFF1249A8), Color(0xFF4F46E5), Color(0xFF7C3AED)];
}
