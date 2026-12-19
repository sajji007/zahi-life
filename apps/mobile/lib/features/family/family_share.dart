import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/file_crypto.dart';
import '../../services/cloud/cloud_client.dart';

/// Family sharing: one shopping list and one expense list that everyone in
/// the family sees on their own phone.
///
/// Every item is locked (AES-256-GCM) with a family key that only family
/// phones hold. The key travels inside the invite code, which the user shares
/// themselves (WhatsApp, QR). The server gets the family id, a one-way hash
/// that proves a phone holds the code, and locked items, so nobody at the
/// server can read the family's list or spending.

class FamilyException implements Exception {
  const FamilyException(this.code);

  /// bad_invite, no_family, already_in_family
  final String code;
  @override
  String toString() => 'FamilyException($code)';
}

class FamilyMembership {
  const FamilyMembership({required this.familyId, required this.secret, required this.myName});
  final String familyId;
  final Uint8List secret; // 32 bytes, the family key
  final String myName;

  Map<String, Object?> toJson() => {'id': familyId, 'k': base64Encode(secret), 'n': myName};

  static FamilyMembership? fromJson(Object? m) {
    if (m is! Map || m['id'] is! String || m['k'] is! String) return null;
    try {
      final k = base64Decode(m['k'] as String);
      if (k.length != 32) return null;
      return FamilyMembership(familyId: m['id'] as String, secret: k, myName: m['n'] is String ? m['n'] as String : '');
    } catch (_) {
      return null;
    }
  }

  String get inviteCode => FamilyInvite.encode(familyId, secret);
  String get inviteHash => FamilyInvite.hashFor(secret);
}

class FamilyInvite {
  static const prefix = 'ZLF1-';

  static String _uuidFromBytes(List<int> b) {
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  static List<int> _bytesFromUuid(String id) {
    final h = id.replaceAll('-', '');
    return [for (var i = 0; i < 32; i += 2) int.parse(h.substring(i, i + 2), radix: 16)];
  }

  static String newFamilyId(Random r) {
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40; // UUID version 4
    b[8] = (b[8] & 0x3f) | 0x80;
    return _uuidFromBytes(b);
  }

  static String encode(String familyId, List<int> secret) =>
      prefix + base64Url.encode([..._bytesFromUuid(familyId), ...secret]).replaceAll('=', '');

  /// Returns (familyId, secret) or throws [FamilyException] 'bad_invite'.
  static (String, Uint8List) decode(String code) {
    var c = code.trim().replaceAll(RegExp(r'\s'), '');
    if (!c.startsWith(prefix)) throw const FamilyException('bad_invite');
    c = c.substring(prefix.length);
    try {
      final bytes = base64Url.decode(base64Url.normalize(c));
      if (bytes.length != 48) throw const FamilyException('bad_invite');
      return (_uuidFromBytes(bytes.sublist(0, 16)), Uint8List.fromList(bytes.sublist(16)));
    } on FamilyException {
      rethrow;
    } catch (_) {
      throw const FamilyException('bad_invite');
    }
  }

  static String hashFor(List<int> secret) => sha256.convert([...utf8.encode('zahi-life-family-invite:'), ...secret]).toString();
}

class FamilyShopItem {
  const FamilyShopItem({required this.id, required this.name, this.qty = '', this.done = false, this.by = ''});
  final String id, name, qty, by;
  final bool done;
  Map<String, Object?> toJson() => {'t': 'shop', 'name': name, 'qty': qty, 'done': done, 'by': by};
  FamilyShopItem copyWith({bool? done}) => FamilyShopItem(id: id, name: name, qty: qty, done: done ?? this.done, by: by);
}

class FamilyExpense {
  const FamilyExpense({required this.id, required this.amountMinor, required this.at, this.note = '', this.by = ''});
  final String id, note, by;
  final int amountMinor;
  final DateTime at;
  Map<String, Object?> toJson() => {'t': 'exp', 'amount': amountMinor, 'at': at.toIso8601String(), 'note': note, 'by': by};
}

class FamilyData {
  const FamilyData({this.shopping = const [], this.expenses = const []});
  final List<FamilyShopItem> shopping;
  final List<FamilyExpense> expenses;

  int spentIn(int year, int month) =>
      expenses.where((e) => e.at.year == year && e.at.month == month).fold(0, (a, e) => a + e.amountMinor);
}

String _clean(Object? v, int max) => v is String ? (v.length > max ? v.substring(0, max) : v) : '';

class FamilyService {
  FamilyService(this.client, this.kv, {Random? random}) : _random = random ?? Random.secure();
  final CloudClient client;
  final SecretKv kv;
  final Random _random;

  static const key = 'family_membership';
  static const table = 'family_items';

  Future<FamilyMembership?> membership() async {
    final raw = await kv.read(key);
    try {
      return raw == null ? null : FamilyMembership.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<FamilyMembership> _need() async {
    final m = await membership();
    if (m == null) throw const FamilyException('no_family');
    return m;
  }

  Future<FamilyMembership> create(String myName) async {
    if (await membership() != null) throw const FamilyException('already_in_family');
    final id = FamilyInvite.newFamilyId(_random);
    final secret = Uint8List.fromList(List<int>.generate(32, (_) => _random.nextInt(256)));
    final m = FamilyMembership(familyId: id, secret: secret, myName: myName.trim());
    await client.rpc('create_family', {'family_id': id, 'invite_hash': m.inviteHash});
    await kv.write(key, jsonEncode(m.toJson()));
    return m;
  }

  Future<FamilyMembership> join(String code, String myName) async {
    if (await membership() != null) throw const FamilyException('already_in_family');
    final (id, secret) = FamilyInvite.decode(code);
    final m = FamilyMembership(familyId: id, secret: secret, myName: myName.trim());
    final ok = await client.rpc('join_family', {'family_id': id, 'invite_hash': m.inviteHash});
    if (ok != true) throw const FamilyException('bad_invite');
    await kv.write(key, jsonEncode(m.toJson()));
    return m;
  }

  Future<void> leave() async {
    final m = await _need();
    final s = await client.session();
    if (s != null) {
      try {
        await client.delete('family_members', 'family_id=eq.${m.familyId}&user_id=eq.${s.userId}');
      } catch (_) {}
    }
    await kv.delete(key);
  }

  Future<String> _lock(FamilyMembership m, Map<String, Object?> json) async =>
      base64Encode(await FileCrypto.encryptWithKey(utf8.encode(jsonEncode(json)), m.secret));

  Future<Map<String, Object?>?> _unlock(FamilyMembership m, String payload) async {
    try {
      final j = jsonDecode(utf8.decode(await FileCrypto.decryptWithKey(base64Decode(payload), m.secret)));
      return j is Map<String, Object?> ? j : null;
    } catch (_) {
      return null; // not ours or damaged: skip it
    }
  }

  String _newId() => FamilyInvite.newFamilyId(_random);

  Future<FamilyData> pull() async {
    final m = await _need();
    final rows = await client.select(table, 'select=id,kind,payload,deleted,updated_at&family_id=eq.${m.familyId}&order=updated_at.asc');
    final shop = <FamilyShopItem>[];
    final exp = <FamilyExpense>[];
    for (final r in rows) {
      if (r['deleted'] == true || r['id'] is! String || r['payload'] is! String) continue;
      final j = await _unlock(m, r['payload'] as String);
      if (j == null) continue;
      final id = r['id'] as String;
      if (r['kind'] == 'shopping' && j['t'] == 'shop' && _clean(j['name'], 200).trim().isNotEmpty) {
        shop.add(FamilyShopItem(id: id, name: _clean(j['name'], 200), qty: _clean(j['qty'], 40), done: j['done'] == true, by: _clean(j['by'], 60)));
      } else if (r['kind'] == 'expense' && j['t'] == 'exp' && j['amount'] is int && (j['amount'] as int) > 0) {
        final at = DateTime.tryParse(_clean(j['at'], 40));
        if (at == null) continue;
        exp.add(FamilyExpense(id: id, amountMinor: j['amount'] as int, at: at, note: _clean(j['note'], 200), by: _clean(j['by'], 60)));
      }
    }
    exp.sort((a, b) => b.at.compareTo(a.at));
    return FamilyData(shopping: shop, expenses: exp);
  }

  Future<void> _put(FamilyMembership m, String id, String kind, Map<String, Object?> json) async {
    final s = await client.session();
    if (s == null) throw const CloudException('signed_out');
    await client.insert(
      table,
      {'id': id, 'family_id': m.familyId, 'kind': kind, 'payload': await _lock(m, json), 'updated_by': s.userId, 'deleted': false,
        'updated_at': DateTime.now().toUtc().toIso8601String()},
      upsert: true,
    );
  }

  Future<void> addShopping(String name, {String qty = ''}) async {
    final n = name.trim();
    if (n.isEmpty) return;
    final m = await _need();
    await _put(m, _newId(), 'shopping', FamilyShopItem(id: '', name: n, qty: qty.trim(), by: m.myName).toJson());
  }

  Future<void> setDone(FamilyShopItem item, bool done) async {
    final m = await _need();
    await _put(m, item.id, 'shopping', item.copyWith(done: done).toJson());
  }

  Future<void> addExpense(int amountMinor, {String note = '', DateTime? at}) async {
    if (amountMinor <= 0) return;
    final m = await _need();
    await _put(m, _newId(), 'expense',
        FamilyExpense(id: '', amountMinor: amountMinor, at: at ?? DateTime.now(), note: note.trim(), by: m.myName).toJson());
  }

  /// Removes an item for everyone (kept as a removed row so phones agree).
  Future<void> remove(String id) async {
    await _need();
    final s = await client.session();
    if (s == null) throw const CloudException('signed_out');
    await client.update(table, 'id=eq.$id', {'deleted': true, 'updated_by': s.userId, 'updated_at': DateTime.now().toUtc().toIso8601String()});
  }
}

final familyServiceProvider = Provider<FamilyService>((ref) => FamilyService(ref.watch(cloudClientProvider), SecureKv()));
final familyMembershipProvider = FutureProvider<FamilyMembership?>((ref) => ref.watch(familyServiceProvider).membership());
