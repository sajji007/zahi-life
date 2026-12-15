import 'dart:convert';

/// Typed feature flags. Local defaults always exist; a remote config can only
/// toggle known keys and is validated before use. Remote config never carries
/// code. Flags are never used to bypass store review.
class FeatureFlags {
  const FeatureFlags({
    this.finance = true,
    this.tasks = true,
    this.shopping = true,
    this.notes = true,
    this.reminders = true,
    this.geofencing = true,
    this.basicWellness = true,
    this.habits = true,
    this.records = true,
    this.documents = true,
    this.tools = true,
    this.backup = true,
    this.medicalRecords = false,
    this.cloudSync = false,
    this.familySync = false,
    this.externalAI = false,
    this.ads = false,
    this.billing = false,
    this.passwordVault = false,
  });

  final bool finance, tasks, shopping, notes, reminders, geofencing, basicWellness, habits, records, documents, tools, backup;
  final bool medicalRecords, cloudSync, familySync, externalAI, ads, billing;

  /// Locked off until a dedicated security review is completed. Not remotely
  /// switchable.
  final bool passwordVault;

  static const defaults = FeatureFlags();

  Map<String, bool> toMap() => {
        'finance': finance,
        'tasks': tasks,
        'shopping': shopping,
        'notes': notes,
        'reminders': reminders,
        'geofencing': geofencing,
        'basicWellness': basicWellness,
        'habits': habits,
        'records': records,
        'documents': documents,
        'tools': tools,
        'backup': backup,
        'medicalRecords': medicalRecords,
        'cloudSync': cloudSync,
        'familySync': familySync,
        'externalAI': externalAI,
        'ads': ads,
        'billing': billing,
      };

  bool isOn(String key) => toMap()[key] ?? false;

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
    return FeatureFlags(
      finance: m['finance']!,
      tasks: m['tasks']!,
      shopping: m['shopping']!,
      notes: m['notes']!,
      reminders: m['reminders']!,
      geofencing: m['geofencing']!,
      basicWellness: m['basicWellness']!,
      habits: m['habits']!,
      records: m['records']!,
      documents: m['documents']!,
      tools: m['tools']!,
      backup: m['backup']!,
      medicalRecords: m['medicalRecords']!,
      cloudSync: m['cloudSync']!,
      familySync: m['familySync']!,
      externalAI: m['externalAI']!,
      ads: m['ads']!,
      billing: m['billing']!,
    );
  }
}
