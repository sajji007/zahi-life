import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../app/providers.dart';
import '../remote_config.dart';

/// A tiny client for Supabase's auth (GoTrue) and REST (PostgREST) APIs, so
/// the app needs no extra SDK. It talks only to the backend address set at
/// build time (see RemoteConfigSource) and only over HTTPS. Without that
/// address every call fails with [CloudException] 'not_configured'.
///
/// Sign-in is by a 6-digit code sent to the user's email. The session tokens
/// are kept in the phone's secure storage, never in the database or backups.

class HttpReply {
  const HttpReply(this.status, this.body);
  final int status;
  final String body;
}

typedef HttpCall = Future<HttpReply> Function(String method, Uri uri, Map<String, String> headers, String? body);

Future<HttpReply> _realHttp(String method, Uri uri, Map<String, String> headers, String? body) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.openUrl(method, uri).timeout(const Duration(seconds: 15));
    headers.forEach(req.headers.set);
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(body));
    }
    final res = await req.close().timeout(const Duration(seconds: 60));
    final text = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 60));
    return HttpReply(res.statusCode, text);
  } on Object {
    throw const CloudException('network');
  } finally {
    client.close(force: true);
  }
}

class CloudException implements Exception {
  const CloudException(this.code);

  /// not_configured, network, signed_out, bad_code, rate_limited, server
  final String code;
  @override
  String toString() => 'CloudException($code)';
}

/// Small key-value store for secrets. Secure storage on the phone; a map in tests.
abstract class SecretKv {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureKv implements SecretKv {
  static const _s = FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _s.read(key: key);
  @override
  Future<void> write(String key, String value) => _s.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _s.delete(key: key);
}

class MemoryKv implements SecretKv {
  final map = <String, String>{};
  @override
  Future<String?> read(String key) async => map[key];
  @override
  Future<void> write(String key, String value) async => map[key] = value;
  @override
  Future<void> delete(String key) async => map.remove(key);
}

class CloudSession {
  const CloudSession({required this.accessToken, required this.refreshToken, required this.expiresAt, required this.userId, this.email});
  final String accessToken, refreshToken, userId;
  final DateTime expiresAt;
  final String? email;

  Map<String, Object?> toJson() =>
      {'a': accessToken, 'r': refreshToken, 'e': expiresAt.toIso8601String(), 'u': userId, 'm': email};

  static CloudSession? fromJson(Object? m) {
    if (m is! Map) return null;
    final a = m['a'], r = m['r'], e = m['e'], u = m['u'], mail = m['m'];
    if (a is! String || r is! String || e is! String || u is! String) return null;
    final at = DateTime.tryParse(e);
    if (at == null) return null;
    return CloudSession(accessToken: a, refreshToken: r, expiresAt: at, userId: u, email: mail is String ? mail : null);
  }

  /// Reads GoTrue's session answer.
  static CloudSession? fromAuthReply(String body, DateTime now) {
    Object? m;
    try {
      m = jsonDecode(body);
    } catch (_) {
      return null;
    }
    if (m is! Map) return null;
    final a = m['access_token'], r = m['refresh_token'], exp = m['expires_in'], user = m['user'];
    if (a is! String || r is! String || user is! Map || user['id'] is! String) return null;
    final secs = exp is int ? exp : 3600;
    return CloudSession(
      accessToken: a,
      refreshToken: r,
      expiresAt: now.add(Duration(seconds: secs)),
      userId: user['id'] as String,
      email: user['email'] is String ? user['email'] as String : null,
    );
  }
}

class CloudClient {
  CloudClient({String? baseUrl, String? anonKey, HttpCall? http, SecretKv? secrets, DateTime Function()? clock})
      : _base = _trim(baseUrl ?? RemoteConfigSource.url),
        _anon = anonKey ?? RemoteConfigSource.anonKey,
        _http = http ?? _realHttp,
        _kv = secrets ?? SecureKv(),
        _clock = clock ?? DateTime.now;

  static const sessionKey = 'cloud_session';

  final String _base, _anon;
  final HttpCall _http;
  final SecretKv _kv;
  final DateTime Function() _clock;
  CloudSession? _session;

  static String _trim(String u) => u.endsWith('/') ? u.substring(0, u.length - 1) : u;

  bool get configured => _base.startsWith('https://') && _anon.isNotEmpty;

  Map<String, String> _headers([String? token]) => {'apikey': _anon, 'Authorization': 'Bearer ${token ?? _anon}'};

  void _need() {
    if (!configured) throw const CloudException('not_configured');
  }

  Never _fail(HttpReply r) {
    if (r.status == 401 || r.status == 403) throw const CloudException('signed_out');
    if (r.status == 429) throw const CloudException('rate_limited');
    throw const CloudException('server');
  }

  // ---------- Auth ----------

  /// Sends a sign-in code to [email].
  Future<void> sendCode(String email) async {
    _need();
    final e = email.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) throw const CloudException('bad_email');
    final r = await _http('POST', Uri.parse('$_base/auth/v1/otp'), _headers(), jsonEncode({'email': e, 'create_user': true}));
    if (r.status != 200) _fail(r);
  }

  /// Checks the code from the email and keeps the session.
  Future<CloudSession> verifyCode(String email, String code) async {
    _need();
    final c = code.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^\d{6,10}$').hasMatch(c)) throw const CloudException('bad_code');
    final r = await _http('POST', Uri.parse('$_base/auth/v1/verify'), _headers(),
        jsonEncode({'type': 'email', 'email': email.trim().toLowerCase(), 'token': c}));
    if (r.status == 400 || r.status == 401 || r.status == 403) throw const CloudException('bad_code');
    if (r.status != 200) _fail(r);
    final s = CloudSession.fromAuthReply(r.body, _clock());
    if (s == null) throw const CloudException('server');
    await _save(s);
    return s;
  }

  Future<void> _save(CloudSession s) async {
    _session = s;
    await _kv.write(sessionKey, jsonEncode(s.toJson()));
  }

  /// The saved session, refreshed when it is about to run out. Null when signed out.
  Future<CloudSession?> session() async {
    if (!configured) return null;
    var s = _session;
    if (s == null) {
      final raw = await _kv.read(sessionKey);
      try {
        s = raw == null ? null : CloudSession.fromJson(jsonDecode(raw));
      } catch (_) {
        s = null;
      }
    }
    if (s == null) return null;
    if (_clock().isAfter(s.expiresAt.subtract(const Duration(minutes: 2)))) {
      final r = await _http('POST', Uri.parse('$_base/auth/v1/token?grant_type=refresh_token'), _headers(),
          jsonEncode({'refresh_token': s.refreshToken}));
      if (r.status == 400 || r.status == 401) {
        await signOutLocal();
        return null;
      }
      if (r.status != 200) _fail(r);
      final fresh = CloudSession.fromAuthReply(r.body, _clock());
      if (fresh == null) throw const CloudException('server');
      await _save(fresh);
      return fresh;
    }
    _session = s;
    return s;
  }

  Future<void> signOut() async {
    final s = await session();
    if (s != null) {
      try {
        await _http('POST', Uri.parse('$_base/auth/v1/logout'), _headers(s.accessToken), null);
      } catch (_) {}
    }
    await signOutLocal();
  }

  Future<void> signOutLocal() async {
    _session = null;
    await _kv.delete(sessionKey);
  }

  // ---------- Data ----------

  Future<String> _authed(String method, String path, {String? body, Map<String, String> extra = const {}}) async {
    _need();
    final s = await session();
    if (s == null) throw const CloudException('signed_out');
    final r = await _http(method, Uri.parse('$_base$path'), {..._headers(s.accessToken), ...extra}, body);
    if (r.status < 200 || r.status >= 300) _fail(r);
    return r.body;
  }

  Future<Object?> rpc(String name, Map<String, Object?> args) async {
    final body = await _authed('POST', '/rest/v1/rpc/$name', body: jsonEncode(args));
    return body.isEmpty ? null : jsonDecode(body);
  }

  Future<List<Map<String, Object?>>> select(String table, String query) async {
    final body = await _authed('GET', '/rest/v1/$table?$query');
    final m = jsonDecode(body);
    return m is List ? [for (final x in m) if (x is Map) x.cast<String, Object?>()] : const [];
  }

  Future<void> insert(String table, Map<String, Object?> row, {bool upsert = false}) =>
      _authed('POST', '/rest/v1/$table', body: jsonEncode(row), extra: {
        'Prefer': upsert ? 'return=minimal,resolution=merge-duplicates' : 'return=minimal',
      });

  Future<void> update(String table, String filter, Map<String, Object?> values) =>
      _authed('PATCH', '/rest/v1/$table?$filter', body: jsonEncode(values), extra: {'Prefer': 'return=minimal'});

  Future<void> delete(String table, String filter) => _authed('DELETE', '/rest/v1/$table?$filter');
}

final cloudClientProvider = Provider<CloudClient>((ref) => CloudClient());

/// The signed-in session, or null. Invalidate after sign-in or sign-out.
final cloudSessionProvider = FutureProvider<CloudSession?>((ref) async {
  final flags = await ref.watch(flagsProvider.future);
  if (!flags.accountSignIn) return null;
  try {
    return await ref.watch(cloudClientProvider).session();
  } catch (_) {
    return null;
  }
});
