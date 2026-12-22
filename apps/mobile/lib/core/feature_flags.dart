import 'dart:convert';

/// Typed feature flags. Local defaults always exist; a remote config can only
/// toggle known keys and is validated before use. Remote config never carries
/// code. Flags are never used to bypass store review.
///
/// The keys and defaults must match packages/shared_contracts/feature_flags.json
/// (checked by test/core/contracts_test.dart).
class FeatureFlags {
  const FeatureFlags._(this._m);

  /// Every remotely switchable flag with its local default.
  static const Map<String, bool> defaultValues = {
    'finance': true,
    'tasks': true,
    'shopping': true,
    'notes': true,
    'reminders': true,
    'geofencing': true,
    'basicWellness': true,
    'habits': true,
    'records': true,
    'documents': true,
    'tools': true,
    'backup': true,
    'islam': true,
    'quran': false,
    'health': true,
    'bankSms': true,
    'homeWidget': true,
    'driveBackup': true,
    'announcements': true,
    'stepCounter': true,
    'dataImport': true,
    'accountSignIn': false,
    'medicalRecords': true,
    'prayerLog': true,
    'duas': true,
    'shopLinks': true,
    'weekReview': true,
    'daily': true,
    'cloudSync': false,
    'familySync': false,
    'externalAI': false,
    'ads': false,
    'billing': false,
  };

  final Map<String, bool> _m;

  static const defaults = FeatureFlags._(defaultValues);

  /// Builds flags from defaults with some keys changed (tests and previews).
  factory FeatureFlags.withValues(Map<String, bool> changes) {
    final m = Map<String, bool>.of(defaultValues);
    for (final e in changes.entries) {
      if (m.containsKey(e.key)) m[e.key] = e.value;
    }
    return FeatureFlags._(Map.unmodifiable(m));
  }

  bool get finance => _m['finance']!;
  bool get tasks => _m['tasks']!;
  bool get shopping => _m['shopping']!;
  bool get notes => _m['notes']!;
  bool get reminders => _m['reminders']!;
  bool get geofencing => _m['geofencing']!;
  bool get basicWellness => _m['basicWellness']!;
  bool get habits => _m['habits']!;
  bool get records => _m['records']!;
  bool get documents => _m['documents']!;
  bool get tools => _m['tools']!;
  bool get backup => _m['backup']!;
  bool get islam => _m['islam']!;
  bool get quran => _m['quran']!;
  bool get health => _m['health']!;
  bool get bankSms => _m['bankSms']!;
  bool get homeWidget => _m['homeWidget']!;
  bool get driveBackup => _m['driveBackup']!;
  bool get announcements => _m['announcements']!;
  bool get stepCounter => _m['stepCounter']!;
  bool get dataImport => _m['dataImport']!;
  bool get accountSignIn => _m['accountSignIn']!;
  bool get medicalRecords => _m['medicalRecords']!;
  bool get prayerLog => _m['prayerLog']!;
  bool get duas => _m['duas']!;
  bool get shopLinks => _m['shopLinks']!;
  bool get daily => _m['daily']!;
  bool get weekReview => _m['weekReview']!;
  bool get cloudSync => _m['cloudSync']!;
  bool get familySync => _m['familySync']!;
  bool get externalAI => _m['externalAI']!;
  bool get ads => _m['ads']!;
  bool get billing => _m['billing']!;

  /// Locked off until a dedicated security review is completed. Not remotely
  /// switchable.
  bool get passwordVault => false;

  Map<String, bool> toMap() => Map.of(_m);

  bool isOn(String key) => _m[key] ?? false;

  /// Applies a remote JSON document on top of [base]. Unknown keys and
  /// non-boolean values are ignored; malformed JSON returns [base] unchanged.
  static FeatureFlags fromRemote(String? json, {FeatureFlags base = defaults}) {
    if (json == null || json.trim().isEmpty) return base;
    Object? decoded;
    try {
      decoded = jsonDecode(json);
    } catch (_) {
      return base;
    }
    if (decoded is! Map) return base;
    final m = base.toMap();
    for (final e in decoded.entries) {
      if (e.key is String && m.containsKey(e.key) && e.value is bool) {
        m[e.key as String] = e.value as bool;
      }
    }
    return FeatureFlags._(Map.unmodifiable(m));
  }
}
