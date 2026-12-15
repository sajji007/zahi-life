import 'package:material_ui/material_ui.dart';

import 'branding.dart';

/// Builds light and dark Material 3 themes from [Brand]. Accessibility options
/// (font scale, senior mode) are applied through MediaQuery in the app root.
class AppTheme {
  const AppTheme._();

  static ThemeData light({bool largeIcons = false, bool highContrast = false}) => _build(Brightness.light, largeIcons, highContrast);
  static ThemeData dark({bool largeIcons = false, bool highContrast = false}) => _build(Brightness.dark, largeIcons, highContrast);

  static ThemeData _build(Brightness b, bool largeIcons, bool highContrast) {
    final isLight = b == Brightness.light;
    final scheme = ColorScheme.fromSeed(
      seedColor: Brand.royalBlue,
      brightness: b,
      primary: isLight ? Brand.deepBlue : const Color(0xFF9DB8FF),
      secondary: Brand.green,
      surface: isLight ? Brand.white : const Color(0xFF111827),
      onSurface: isLight ? (highContrast ? const Color(0xFF000000) : Brand.darkText) : (highContrast ? const Color(0xFFFFFFFF) : const Color(0xFFE5E7EB)),
      outline: highContrast ? (isLight ? const Color(0xFF000000) : const Color(0xFFFFFFFF)) : null,
      error: Brand.danger,
    );
    final radius = BorderRadius.circular(16);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: isLight ? Brand.lightBackground : const Color(0xFF0B1220),
      iconTheme: IconThemeData(size: largeIcons ? 32 : 24),
      appBarTheme: AppBarTheme(
        backgroundColor: isLight ? Brand.lightBackground : const Color(0xFF0B1220),
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        elevation: 3,
        shadowColor: Brand.indigo.withValues(alpha: 0.18),
        surfaceTintColor: Colors.transparent,
        color: scheme.surface,
        shape: RoundedRectangleBorder(borderRadius: radius),
        margin: const EdgeInsets.symmetric(vertical: 6),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isLight ? Brand.white : const Color(0xFF1F2937),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          elevation: 3,
          shadowColor: Brand.indigo.withValues(alpha: 0.4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        indicatorColor: isLight ? const Color(0xFFE0E7FF) : const Color(0xFF312E81),
        backgroundColor: isLight ? Brand.white : const Color(0xFF111827),
        elevation: 8,
        shadowColor: Brand.indigo.withValues(alpha: 0.25),
        surfaceTintColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((st) => IconThemeData(
              size: largeIcons ? 30 : 24,
              color: st.contains(WidgetState.selected) ? Brand.indigo : (isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((st) => TextStyle(
              fontWeight: st.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
              color: st.contains(WidgetState.selected) ? Brand.indigo : null,
            )),
      ),
      chipTheme: ChipThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
      listTileTheme: ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: Brand.green,
        foregroundColor: Brand.white,
        iconSize: largeIcons ? 32 : 24,
      ),
    );
  }
}
