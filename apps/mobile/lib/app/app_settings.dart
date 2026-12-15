import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:material_ui/material_ui.dart';

import '../database/app_database.dart';
import 'modules.dart';

/// Dashboard cards that can be hidden or reordered.
const dashboardCards = <String>[
  'tasks', 'reminders', 'money', 'bills', 'shopping', 'wellness', 'habits', 'quick_actions',
];

@immutable
class AppSettings {
  const AppSettings({
    this.onboarded = false,
    this.language = 'en',
    this.country = 'PK',
    this.currency = 'PKR',
    this.mode = 'personal',
    this.displayName,
    this.themeMode = ThemeMode.system,
    this.textScale = 1.0,
    this.largeIcons = false,
    this.seniorMode = false,
    this.highContrast = false,
    this.compactDashboard = false,
    this.hiddenCards = const [],
    this.cardOrder = dashboardCards,
    this.appLock = false,
    this.biometricUnlock = false,
    this.backgroundLocationDisclosureAccepted = false,
    this.waterGoalMl = 2000,
    this.stepGoal = 6000,
    this.adsConsent,
    this.cloudAiConsent = false,
  });

  final bool onboarded;
  final String language;
  final String country;
  final String currency;
  final String mode;
  final String? displayName;
  final ThemeMode themeMode;
  final double textScale;
  final bool largeIcons;
  final bool seniorMode;
  final bool highContrast;
  final bool compactDashboard;
  final List<String> hiddenCards;
  final List<String> cardOrder;
  final bool appLock;
  final bool biometricUnlock;
  final bool backgroundLocationDisclosureAccepted;
  final int waterGoalMl;
  final int stepGoal;

  /// null = not asked yet; ads stay off until the user answers.
  final bool? adsConsent;

  /// The person agreed that unrecognised commands may be sent to the
  /// Zahi Tech AI proxy. Off by default; nothing is sent without it.
  final bool cloudAiConsent;

  double get effectiveTextScale => seniorMode ? (textScale < 1.3 ? 1.3 : textScale) : textScale;
  bool get effectiveLargeIcons => largeIcons || seniorMode;

  List<String> get visibleCards {
    final order = [...cardOrder.where(dashboardCards.contains), ...dashboardCards.where((c) => !cardOrder.contains(c))];
    return order.where((c) => !hiddenCards.contains(c)).toList();
  }

  AppSettings copyWith({
    bool? onboarded,
    String? language,
    String? country,
    String? currency,
    String? mode,
    Object? displayName = _keep,
    ThemeMode? themeMode,
    double? textScale,
    bool? largeIcons,
    bool? seniorMode,
    bool? highContrast,
    bool? compactDashboard,
    List<String>? hiddenCards,
    List<String>? cardOrder,
    bool? appLock,
    bool? biometricUnlock,
    bool? backgroundLocationDisclosureAccepted,
    int? waterGoalMl,
    int? stepGoal,
    Object? adsConsent = _keep,
    bool? cloudAiConsent,
  }) =>
      AppSettings(
        onboarded: onboarded ?? this.onboarded,
        language: language ?? this.language,
        country: country ?? this.country,
        currency: currency ?? this.currency,
        mode: mode ?? this.mode,
        displayName: identical(displayName, _keep) ? this.displayName : displayName as String?,
        themeMode: themeMode ?? this.themeMode,
        textScale: textScale ?? this.textScale,
        largeIcons: largeIcons ?? this.largeIcons,
        seniorMode: seniorMode ?? this.seniorMode,
        highContrast: highContrast ?? this.highContrast,
        compactDashboard: compactDashboard ?? this.compactDashboard,
        hiddenCards: hiddenCards ?? this.hiddenCards,
        cardOrder: cardOrder ?? this.cardOrder,
        appLock: appLock ?? this.appLock,
        biometricUnlock: biometricUnlock ?? this.biometricUnlock,
        backgroundLocationDisclosureAccepted: backgroundLocationDisclosureAccepted ?? this.backgroundLocationDisclosureAccepted,
        waterGoalMl: waterGoalMl ?? this.waterGoalMl,
        stepGoal: stepGoal ?? this.stepGoal,
        adsConsent: identical(adsConsent, _keep) ? this.adsConsent : adsConsent as bool?,
        cloudAiConsent: cloudAiConsent ?? this.cloudAiConsent,
      );

  static const _keep = Object();

  Map<String, Object?> toJson() => {
        'onboarded': onboarded,
        'language': language,
        'country': country,
        'currency': currency,
        'mode': mode,
        'displayName': displayName,
        'themeMode': themeMode.name,
        'textScale': textScale,
        'largeIcons': largeIcons,
        'seniorMode': seniorMode,
        'highContrast': highContrast,
        'compactDashboard': compactDashboard,
        'hiddenCards': hiddenCards,
        'cardOrder': cardOrder,
        'appLock': appLock,
        'biometricUnlock': biometricUnlock,
        'bgLocationDisclosure': backgroundLocationDisclosureAccepted,
        'waterGoalMl': waterGoalMl,
        'stepGoal': stepGoal,
        'adsConsent': adsConsent,
        'cloudAiConsent': cloudAiConsent,
      };

  /// Tolerant decoder: unknown or malformed values fall back to defaults.
  factory AppSettings.fromJson(Map<String, Object?> j) {
    const d = AppSettings();
    T pick<T>(String k, T fallback) => j[k] is T ? j[k] as T : fallback;
    List<String> strings(String k, List<String> fallback) =>
        j[k] is List ? [for (final e in j[k] as List) if (e is String) e] : fallback;
    final scale = (j['textScale'] is num) ? (j['textScale'] as num).toDouble().clamp(0.8, 2.0) : d.textScale;
    return AppSettings(
      onboarded: pick('onboarded', d.onboarded),
      language: pick('language', d.language),
      country: pick('country', d.country),
      currency: pick('currency', d.currency),
      mode: pick('mode', d.mode),
      displayName: j['displayName'] is String ? j['displayName'] as String : null,
      themeMode: ThemeMode.values.firstWhere((m) => m.name == j['themeMode'], orElse: () => d.themeMode),
      textScale: scale,
      largeIcons: pick('largeIcons', d.largeIcons),
      seniorMode: pick('seniorMode', d.seniorMode),
      highContrast: pick('highContrast', d.highContrast),
      compactDashboard: pick('compactDashboard', d.compactDashboard),
      hiddenCards: strings('hiddenCards', d.hiddenCards),
      cardOrder: strings('cardOrder', d.cardOrder),
      appLock: pick('appLock', d.appLock),
      biometricUnlock: pick('biometricUnlock', d.biometricUnlock),
      backgroundLocationDisclosureAccepted: pick('bgLocationDisclosure', d.backgroundLocationDisclosureAccepted),
      waterGoalMl: (j['waterGoalMl'] is int) ? (j['waterGoalMl'] as int).clamp(250, 6000) : d.waterGoalMl,
      stepGoal: (j['stepGoal'] is int) ? (j['stepGoal'] as int).clamp(500, 50000) : d.stepGoal,
      adsConsent: j['adsConsent'] is bool ? j['adsConsent'] as bool : null,
      cloudAiConsent: j['cloudAiConsent'] == true,
    );
  }
}

class ModuleState {
  const ModuleState(this.key, this.enabled, this.position, this.onDashboard);
  final String key;
  final bool enabled;
  final int position;
  final bool onDashboard;
}

/// Reads and writes app settings and module choices in the local database.
class SettingsRepository {
  SettingsRepository(this.db);
  final AppDatabase db;
  static const _key = 'app_settings';

  Future<AppSettings> load() async {
    final row = await (db.select(db.settings)..where((s) => s.key.equals(_key))).getSingleOrNull();
    if (row == null) return const AppSettings();
    try {
      final m = jsonDecode(row.value);
      return m is Map<String, Object?> ? AppSettings.fromJson(m) : const AppSettings();
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> save(AppSettings s) => db.into(db.settings).insertOnConflictUpdate(
        SettingsCompanion.insert(key: _key, value: jsonEncode(s.toJson()), updatedAt: DateTime.now()));

  Future<String?> getRaw(String key) async =>
      (await (db.select(db.settings)..where((s) => s.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setRaw(String key, String value) =>
      db.into(db.settings).insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value, updatedAt: DateTime.now()));

  Future<List<ModuleState>> modules() async {
    final rows = await db.select(db.modulePreferences).get();
    final byKey = {for (final r in rows) r.moduleKey: r};
    final out = <ModuleState>[];
    var i = 0;
    for (final k in Modules.keys) {
      final r = byKey[k];
      out.add(ModuleState(k, r?.enabled ?? (rows.isNotEmpty && Modules.addedLater.contains(k)), r?.position ?? (100 + i), r?.dashboardVisible ?? true));
      i++;
    }
    out.sort((a, b) => a.position.compareTo(b.position));
    return out;
  }

  Stream<List<ModuleState>> watchModules() => db.select(db.modulePreferences).watch().asyncMap((_) => modules());

  /// Applies a mode: enables its modules in its order, disables the rest.
  Future<void> applyMode(AppMode mode) => setEnabledModules(mode.modules);

  Future<void> setEnabledModules(List<String> enabledInOrder) async {
    final now = DateTime.now();
    await db.transaction(() async {
      var pos = 0;
      for (final k in enabledInOrder) {
        await db.into(db.modulePreferences).insertOnConflictUpdate(ModulePreferencesCompanion.insert(
            moduleKey: k, enabled: const Value(true), position: Value(pos++), updatedAt: now));
      }
      for (final k in Modules.keys.where((k) => !enabledInOrder.contains(k))) {
        await db.into(db.modulePreferences).insertOnConflictUpdate(ModulePreferencesCompanion.insert(
            moduleKey: k, enabled: const Value(false), position: Value(pos++), updatedAt: now));
      }
    });
  }

  Future<void> setModuleEnabled(String key, bool enabled) async {
    final current = await modules();
    final order = [for (final m in current) if (m.enabled && m.key != key) m.key];
    if (enabled) order.add(key);
    await setEnabledModules(order);
  }

  Future<void> moveModule(String key, int delta) async {
    final current = [for (final m in await modules()) if (m.enabled) m.key];
    final i = current.indexOf(key);
    final j = i + delta;
    if (i < 0 || j < 0 || j >= current.length) return;
    current.removeAt(i);
    current.insert(j, key);
    await setEnabledModules(current);
  }
}
