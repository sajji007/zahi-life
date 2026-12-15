import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

/// A language the app can show. [ready] is false while translations are
/// incomplete; such languages are offered only in developer settings.
class AppLanguage {
  const AppLanguage(this.code, this.nativeName, this.englishName, {this.rtl = false, this.ready = false});
  final String code;
  final String nativeName;
  final String englishName;
  final bool rtl;
  final bool ready;
}

const appLanguages = <AppLanguage>[
  AppLanguage('en', 'English', 'English', ready: true),
  AppLanguage('ur', 'اردو', 'Urdu', rtl: true, ready: true),
  AppLanguage('ar', 'العربية', 'Arabic', rtl: true),
  AppLanguage('hi', 'हिन्दी', 'Hindi'),
  AppLanguage('tr', 'Türkçe', 'Turkish'),
  AppLanguage('es', 'Español', 'Spanish'),
  AppLanguage('fr', 'Français', 'French'),
  AppLanguage('bn', 'বাংলা', 'Bengali'),
];

AppLanguage languageFor(String code) =>
    appLanguages.firstWhere((l) => l.code == code, orElse: () => appLanguages.first);

/// Gettext-style translations: the English text is the key. English needs no
/// file; other languages live in assets/l10n/<code>.json. Missing keys fall
/// back to English so a partial translation never shows blank text.
class L10n {
  const L10n(this.language, this._strings);
  final AppLanguage language;
  final Map<String, String> _strings;

  static const english = L10n(AppLanguage('en', 'English', 'English', ready: true), {});

  bool get isRtl => language.rtl;
  Locale get locale => Locale(language.code);

  String tr(String text, [Map<String, Object?> args = const {}]) {
    var out = _strings[text];
    if (out == null || out.isEmpty) out = text;
    if (args.isEmpty) return out;
    args.forEach((k, v) => out = out!.replaceAll('{$k}', '${v ?? ''}'));
    return out!;
  }

  bool has(String text) => _strings.containsKey(text);

  static Map<String, String> parse(String json) {
    final decoded = jsonDecode(json);
    if (decoded is! Map) return const {};
    return {
      for (final e in decoded.entries)
        if (e.key is String && e.value is String && !(e.key as String).startsWith('@')) e.key as String: e.value as String,
    };
  }

  static Future<L10n> load(String code) async {
    final lang = languageFor(code);
    if (lang.code == 'en') return L10n(lang, const {});
    try {
      return L10n(lang, parse(await rootBundle.loadString('assets/l10n/${lang.code}.json')));
    } catch (_) {
      return L10n(lang, const {});
    }
  }
}

class L10nScope extends InheritedWidget {
  const L10nScope({super.key, required this.l10n, required super.child});
  final L10n l10n;

  static L10n of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<L10nScope>()?.l10n ?? L10n.english;

  @override
  bool updateShouldNotify(L10nScope old) => old.l10n != l10n;
}

extension TrContext on BuildContext {
  /// Translate user-visible text. Always pass a literal English string so the
  /// extraction test (test/localization) can find every key.
  String tr(String text, [Map<String, Object?> args = const {}]) => L10nScope.of(this).tr(text, args);
}
