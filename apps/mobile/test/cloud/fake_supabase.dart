import 'dart:convert';

import 'package:zahi_life/services/cloud/cloud_client.dart';

/// A small stand-in for the Supabase server, enough for the app's calls.
class FakeSupabase {
  final calls = <String>[];
  final tables = <String, List<Map<String, Object?>>>{'sync_snapshots': [], 'family_items': [], 'family_members': []};
  final families = <String, String>{}; // id -> invite hash
  String user = 'u1';
  int expiresIn = 3600;
  bool down = false;
  int _n = 0;

  Map<String, Object?> _session() => {
        'access_token': 'at-$user-${_n++}',
        'refresh_token': 'rt-$user',
        'expires_in': expiresIn,
        'user': {'id': user, 'email': '$user@example.com'},
      };

  Map<String, String> _filters(Uri u) => {
        for (final e in u.queryParameters.entries)
          if (e.value.startsWith('eq.')) e.key: e.value.substring(3),
      };

  Future<HttpReply> call(String method, Uri uri, Map<String, String> headers, String? body) async {
    calls.add('$method ${uri.path}');
    if (down) throw const CloudException('network');
    final p = uri.path;
    final b = body == null || body.isEmpty ? null : jsonDecode(body);
    if (p == '/auth/v1/otp') return const HttpReply(200, '{}');
    if (p == '/auth/v1/verify') {
      return (b as Map)['token'] == '123456' ? HttpReply(200, jsonEncode(_session())) : const HttpReply(403, '{}');
    }
    if (p == '/auth/v1/token') return HttpReply(200, jsonEncode(_session()));
    if (p == '/auth/v1/logout') return const HttpReply(204, '');
    if (!(headers['Authorization'] ?? '').startsWith('Bearer at-')) return const HttpReply(401, '{}');
    if (p == '/rest/v1/rpc/create_family') {
      final m = b as Map;
      families[m['family_id'] as String] = m['invite_hash'] as String;
      tables['family_members']!.add({'family_id': m['family_id'], 'user_id': user});
      return const HttpReply(204, '');
    }
    if (p == '/rest/v1/rpc/join_family') {
      final m = b as Map;
      final ok = families[m['family_id']] == m['invite_hash'];
      if (ok) tables['family_members']!.add({'family_id': m['family_id'], 'user_id': user});
      return HttpReply(200, jsonEncode(ok));
    }
    final table = p.replaceFirst('/rest/v1/', '');
    final rows = tables[table]!;
    final f = _filters(uri);
    bool match(Map<String, Object?> r) => f.entries.every((e) => '${r[e.key]}' == e.value);
    switch (method) {
      case 'GET':
        var out = rows.where(match).toList();
        if (table == 'sync_snapshots') out = out.where((r) => r['user_id'] == user).toList().reversed.toList();
        return HttpReply(200, jsonEncode(out));
      case 'POST':
        final row = Map<String, Object?>.from(b as Map);
        if (table == 'sync_snapshots') {
          row['id'] = '00000000-0000-4000-8000-${(_n++).toString().padLeft(12, '0')}';
          row['user_id'] = user;
          row['created_at'] = DateTime(2026, 12, 19, 10, _n).toIso8601String();
        }
        rows.removeWhere((r) => r['id'] == row['id']);
        rows.add(row);
        return const HttpReply(201, '');
      case 'PATCH':
        for (final r in rows.where(match)) {
          r.addAll((b as Map).cast<String, Object?>());
        }
        return const HttpReply(204, '');
      case 'DELETE':
        rows.removeWhere(match);
        return const HttpReply(204, '');
    }
    return const HttpReply(404, '');
  }
}
