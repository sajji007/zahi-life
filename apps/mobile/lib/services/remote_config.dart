import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../features/settings/settings_screens.dart' show appVersion;

/// Reads the admin panel's settings from the backend: which features are on
/// and the messages (announcements) to show. Only a flat list of booleans and
/// short texts comes back; remote config never carries code. The request
/// sends nothing but the app version.
///
/// The backend address and its public (anon) key are set at build time:
///   --dart-define=ZAHI_SUPABASE_URL=https://xyz.supabase.co
///   --dart-define=ZAHI_SUPABASE_ANON_KEY=...
/// The anon key is Supabase's public client key, protected by row level
/// security; no private key is ever placed in the app. Without these values
/// the app keeps its local defaults and never goes online for config.
class RemoteConfigSource {
  static const url = String.fromEnvironment('ZAHI_SUPABASE_URL');
  static const anonKey = String.fromEnvironment('ZAHI_SUPABASE_ANON_KEY');
  static bool get configured => url.startsWith('https://') && anonKey.isNotEmpty;

  static const flagsKey = 'remote_flags';
  static const announcementsKey = 'announcements';
  static const fetchedAtKey = 'remote_config_at';
  static const dismissedKey = 'announcements_dismissed';
  static const minGap = Duration(minutes: 30);
  static const bucketKey = 'install_bucket';
}

class Announcement {
  const Announcement({required this.id, required this.title, required this.body, required this.language});
  final String id, title, body, language;

  Map<String, Object?> toJson() => {'id': id, 'title': title, 'body': body, 'language': language};

  static Announcement? fromJson(Object? m) {
    if (m is! Map) return null;
    final id = m['id'], title = m['title'], body = m['body'], lang = m['language'];
    if (id is! String || title is! String || body is! String || lang is! String) return null;
    if (id.isEmpty || id.length > 64 || title.trim().isEmpty || title.length > 120 || body.trim().isEmpty || body.length > 1000) {
      return null;
    }
    if (!RegExp(r'^[a-z]{2}$').hasMatch(lang)) return null;
    return Announcement(id: id, title: title.trim(), body: body.trim(), language: lang);
  }
}

/// The validated parts of the backend's app_config answer.
class AppConfig {
  const AppConfig({required this.flags, required this.announcements, this.rollout = const {}});
  final Map<String, bool> flags;
  final List<Announcement> announcements;

  /// Share of installs (0-100) that get a switched-on feature. Missing = 100.
  final Map<String, int> rollout;

  /// The switches for this install: a feature at 30% reaches the installs
  /// whose fixed random number (0-99) is below 30.
  Map<String, bool> flagsFor(int bucket) => {
        for (final e in flags.entries) e.key: e.value && bucket < (rollout[e.key] ?? 100),
      };
}

/// Parses and validates the app_config JSON. Returns null when the answer is
/// not what we expect, so a broken backend never changes the app.
AppConfig? parseAppConfig(String body) {
  if (body.length > 100000) return null;
  Object? m;
  try {
    m = jsonDecode(body);
  } catch (_) {
    return null;
  }
  if (m is! Map) return null;
  final flags = <String, bool>{};
  final f = m['flags'];
  if (f is Map) {
    for (final e in f.entries) {
      if (e.key is String && e.value is bool) flags[e.key as String] = e.value as bool;
    }
  }
  final list = <Announcement>[];
  final a = m['announcements'];
  if (a is List) {
    for (final x in a.take(20)) {
      final ann = Announcement.fromJson(x);
      if (ann != null) list.add(ann);
    }
  }
  final rollout = <String, int>{};
  final r = m['rollout'];
  if (r is Map) {
    for (final e in r.entries) {
      final v = e.value;
      if (e.key is String && v is int && v >= 0 && v <= 100) rollout[e.key as String] = v;
    }
  }
  return AppConfig(flags: flags, announcements: list, rollout: rollout);
}

/// Picks the messages to show: those in the user's language, or English when
/// there are none in it, minus the ones the user closed.
List<Announcement> visibleAnnouncements(List<Announcement> all, String language, Set<String> dismissed) {
  final open = all.where((a) => !dismissed.contains(a.id)).toList();
  final mine = open.where((a) => a.language == language).toList();
  return mine.isNotEmpty ? mine : open.where((a) => a.language == 'en').toList();
}

typedef ConfigTransport = Future<String?> Function(Uri uri, Map<String, String> headers, String body);

Future<String?> _httpTransport(Uri uri, Map<String, String> headers, String body) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.postUrl(uri).timeout(const Duration(seconds: 10));
    headers.forEach(req.headers.set);
    req.headers.contentType = ContentType.json;
    req.write(body);
    final res = await req.close().timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    return await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 10));
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// Fetches the admin settings when the backend is configured, at most every
/// 30 minutes unless [force]. Returns true when new settings were saved.
Future<bool> refreshRemoteConfig(
  Ref ref, {
  bool force = false,
  DateTime? now,
  ConfigTransport? transport,
  String? baseUrl,
  String? key,
  required String appVersion,
}) async {
  final url = baseUrl ?? RemoteConfigSource.url;
  final anon = key ?? RemoteConfigSource.anonKey;
  if (!url.startsWith('https://') || anon.isEmpty) return false;
  final repo = ref.read(settingsRepoProvider);
  final at = now ?? DateTime.now();
  if (!force) {
    final last = DateTime.tryParse(await repo.getRaw(RemoteConfigSource.fetchedAtKey) ?? '');
    if (last != null && at.difference(last) < RemoteConfigSource.minGap && !at.isBefore(last)) return false;
  }
  final base = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  final body = await (transport ?? _httpTransport)(
    Uri.parse('$base/rest/v1/rpc/app_config'),
    {'apikey': anon, 'Authorization': 'Bearer $anon'},
    jsonEncode({'app_version': appVersion}),
  );
  if (body == null) return false;
  final cfg = parseAppConfig(body);
  if (cfg == null) return false;
  await repo.setRaw(RemoteConfigSource.flagsKey, jsonEncode(cfg.flagsFor(await installBucket(ref))));
  await repo.setRaw(RemoteConfigSource.announcementsKey, jsonEncode([for (final a in cfg.announcements) a.toJson()]));
  await repo.setRaw(RemoteConfigSource.fetchedAtKey, at.toIso8601String());
  ref.invalidate(flagsProvider);
  ref.invalidate(announcementsProvider);
  return true;
}

/// A random number 0-99 made once per install, used for gradual roll-outs.
/// It identifies nothing and never leaves the phone.
Future<int> installBucket(Ref ref, {Random? random}) async {
  final repo = ref.read(settingsRepoProvider);
  final v = int.tryParse(await repo.getRaw(RemoteConfigSource.bucketKey) ?? '');
  if (v != null && v >= 0 && v < 100) return v;
  final b = (random ?? Random.secure()).nextInt(100);
  await repo.setRaw(RemoteConfigSource.bucketKey, '$b');
  return b;
}

final remoteConfigRefreshProvider = Provider<Future<bool> Function()>((ref) => () => refreshRemoteConfig(ref, appVersion: appVersion));

/// Admin messages to show on the home screen.
final announcementsProvider = FutureProvider<List<Announcement>>((ref) async {
  final flags = await ref.watch(flagsProvider.future);
  if (!flags.announcements) return const [];
  final repo = ref.watch(settingsRepoProvider);
  final lang = ref.watch(settingsProvider.select((s) => s.language));
  final all = <Announcement>[];
  try {
    final raw = jsonDecode(await repo.getRaw(RemoteConfigSource.announcementsKey) ?? '[]');
    if (raw is List) all.addAll(raw.map(Announcement.fromJson).whereType<Announcement>());
  } catch (_) {}
  Set<String> dismissed = {};
  try {
    final raw = jsonDecode(await repo.getRaw(RemoteConfigSource.dismissedKey) ?? '[]');
    if (raw is List) dismissed = raw.whereType<String>().toSet();
  } catch (_) {}
  return visibleAnnouncements(all, lang, dismissed);
});

Future<void> dismissAnnouncement(WidgetRef ref, String id) async {
  final repo = ref.read(settingsRepoProvider);
  var list = <String>[];
  try {
    final raw = jsonDecode(await repo.getRaw(RemoteConfigSource.dismissedKey) ?? '[]');
    if (raw is List) list = raw.whereType<String>().toList();
  } catch (_) {}
  if (!list.contains(id)) list.add(id);
  if (list.length > 200) list = list.sublist(list.length - 200);
  await repo.setRaw(RemoteConfigSource.dismissedKey, jsonEncode(list));
  ref.invalidate(announcementsProvider);
}
