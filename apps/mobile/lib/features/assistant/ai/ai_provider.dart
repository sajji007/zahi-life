import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';

import '../../../core/ids.dart';
import '../../../database/app_database.dart';
import '../engine/intent.dart';
import '../engine/intent_engine.dart';

/// A way to turn what the person said into a structured command.
///
/// The app never holds an AI vendor's API key. The only non-local provider
/// talks to the Zahi Tech backend proxy, which holds the keys server-side and
/// enforces its own quotas. Every result from any provider still goes through
/// the editable confirmation preview before anything is saved.
abstract class AiProvider {
  String get id;
  Future<ParsedCommand?> interpret(String text, {required String language});
}

/// Offline, free, default. Wraps the rule engine.
class LocalRuleProvider implements AiProvider {
  LocalRuleProvider({required this.defaultCurrency, this.now});
  final String defaultCurrency;
  final DateTime Function()? now;
  @override
  String get id => 'local';
  @override
  Future<ParsedCommand?> interpret(String text, {required String language}) async {
    final p = IntentEngine(defaultCurrency: defaultCurrency, clock: now).parse(text);
    return p.intent == Intent.unknown ? null : p;
  }
}

/// Sends one command's text to the Zahi Tech AI proxy, only when the
/// externalAI flag is on, a proxy URL was built into the app, the person is
/// signed in and they agreed in settings. Disabled in this build by default.
class ProxyAiProvider implements AiProvider {
  ProxyAiProvider({required this.endpoint, required this.authToken, this.timeout = const Duration(seconds: 12), HttpClient? client})
      : _client = client ?? HttpClient();
  final Uri endpoint;
  final Future<String?> Function() authToken;
  final Duration timeout;
  final HttpClient _client;

  /// Set at build time with --dart-define=ZL_AI_PROXY_URL=https://...
  static const configuredUrl = String.fromEnvironment('ZL_AI_PROXY_URL');

  @override
  String get id => 'proxy';

  @override
  Future<ParsedCommand?> interpret(String text, {required String language}) async {
    if (endpoint.scheme != 'https') return null;
    final token = await authToken();
    if (token == null) return null;
    try {
      final req = await _client.postUrl(endpoint).timeout(timeout);
      req.headers.contentType = ContentType.json;
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.write(jsonEncode({'text': text, 'language': language}));
      final res = await req.close().timeout(timeout);
      if (res.statusCode != 200) return null;
      final body = await res.transform(utf8.decoder).join().timeout(timeout);
      if (body.length > 20000) return null;
      final m = jsonDecode(body);
      return m is Map<String, Object?> ? commandFromJson(m, original: text) : null;
    } on Object {
      return null;
    }
  }
}

/// Validates a provider's JSON. Anything unknown or out of range is dropped;
/// results are always marked low-confidence so the preview is shown.
ParsedCommand? commandFromJson(Map<String, Object?> m, {required String original}) {
  final name = m['intent'];
  final intent = Intent.values.where((i) => i.name == name && i != Intent.unknown).firstOrNull;
  if (intent == null) return null;
  String? str(String k, [int max = 200]) {
    final v = m[k];
    if (v is! String) return null;
    final t = v.trim();
    return t.isEmpty ? null : (t.length > max ? t.substring(0, max) : t);
  }

  double? amount;
  final a = m['amount'];
  if (a is num && a.isFinite && a > 0 && a < 1e12) amount = a.toDouble();
  DateTime? date;
  final d = m['date'];
  final dm = d is String ? RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(d) : null;
  if (dm != null) {
    final y = int.parse(dm.group(1)!), mo = int.parse(dm.group(2)!), da = int.parse(dm.group(3)!);
    final c = DateTime(y, mo, da);
    if (c.year == y && c.month == mo && c.day == da) date = c;
  }
  int? time;
  final t = m['time'];
  if (t is int && t >= 0 && t < 1440) time = t;
  final rec = str('recurrence', 20);
  final cur = str('currency', 3)?.toUpperCase();
  final items = m['items'] is List
      ? [for (final e in (m['items'] as List).take(30)) if (e is String && e.trim().isNotEmpty) e.trim()]
      : <String>[];
  return ParsedCommand(
    intent: intent,
    original: original,
    normalized: original.toLowerCase(),
    confidence: 0.5,
    amount: amount,
    currency: cur != null && RegExp(r'^[A-Z]{3}$').hasMatch(cur) ? cur : null,
    category: str('category', 40),
    person: str('person', 80),
    date: date,
    time: time,
    recurrence: rec != null && RegExp(r'^(daily|weekly|monthly|yearly|weekday:[1-7])$').hasMatch(rec) ? rec : null,
    items: items,
    description: str('description'),
    assumptions: ['Understood with online help. Please check the details.'],
  );
}

/// Daily per-provider request limits, stored in ai_usage.
class AiQuota {
  AiQuota(this.db, {this.dailyLimits = const {'free': 10, 'premium': 100, 'family': 100, 'lifetime': 100}});
  final AppDatabase db;
  final Map<String, int> dailyLimits;

  static String dayKey(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  Future<int> usedToday(String provider, {DateTime? now}) async {
    final row = await (db.select(db.aiUsage)
          ..where((u) => u.provider.equals(provider) & u.day.equals(dayKey(now ?? DateTime.now()))))
        .getSingleOrNull();
    return row?.requestCount ?? 0;
  }

  Future<bool> allowed(String provider, String plan, {DateTime? now}) async =>
      await usedToday(provider, now: now) < (dailyLimits[plan] ?? 0);

  Future<void> record(String provider, {DateTime? now}) async {
    final day = dayKey(now ?? DateTime.now());
    await db.transaction(() async {
      final row = await (db.select(db.aiUsage)..where((u) => u.provider.equals(provider) & u.day.equals(day)))
          .getSingleOrNull();
      if (row == null) {
        await db.into(db.aiUsage).insert(AiUsageCompanion.insert(id: newId(), provider: provider, day: day, requestCount: const Value(1)));
      } else {
        await (db.update(db.aiUsage)..where((u) => u.id.equals(row.id)))
            .write(AiUsageCompanion(requestCount: Value(row.requestCount + 1)));
      }
    });
  }
}

/// Local first; the proxy only for commands the rule engine could not read,
/// and only within quota.
class AiRouter {
  AiRouter({required this.local, this.remote, this.quota, this.plan = 'free'});
  final AiProvider local;
  final AiProvider? remote;
  final AiQuota? quota;
  final String plan;

  Future<ParsedCommand?> interpret(String text, {required String language}) async {
    final l = await local.interpret(text, language: language);
    if (l != null || remote == null) return l;
    final q = quota;
    if (q != null && !await q.allowed(remote!.id, plan)) return null;
    await q?.record(remote!.id);
    return remote!.interpret(text, language: language);
  }
}
