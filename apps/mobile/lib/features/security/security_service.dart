import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Abstraction so tests can use memory storage.
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class DeviceSecretStore implements SecretStore {
  const DeviceSecretStore();
  static const _s = FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _s.read(key: key);
  @override
  Future<void> write(String key, String value) => _s.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _s.delete(key: key);
}

class MemorySecretStore implements SecretStore {
  final _m = <String, String>{};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
  @override
  Future<void> delete(String key) async => _m.remove(key);
}

/// App PIN (PBKDF2-HMAC-SHA256 hash with random salt, kept in platform secure
/// storage) plus optional biometric unlock through the OS. The PIN itself is
/// never stored or logged. Includes a simple lockout after repeated failures.
class SecurityService {
  SecurityService({SecretStore? store, LocalAuthentication? auth, this.iterations = 120000})
      : _store = store ?? const DeviceSecretStore(),
        _auth = auth; // ignore: prefer_initializing_formals
  final SecretStore _store;
  final LocalAuthentication? _auth;
  final int iterations;

  static const _pinKey = 'zl_pin_v1';
  static const _failKey = 'zl_pin_fail';
  static const maxAttempts = 5;
  static const lockout = Duration(minutes: 1);

  Future<bool> hasPin() async => (await _store.read(_pinKey)) != null;

  static bool isValidPin(String pin) => RegExp(r'^\d{4,8}$').hasMatch(pin);

  Future<List<int>> _derive(String pin, List<int> salt, int iters) async {
    final algo = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iters, bits: 256);
    final key = await algo.deriveKeyFromPassword(password: pin, nonce: salt);
    return key.extractBytes();
  }

  Future<void> setPin(String pin) async {
    if (!isValidPin(pin)) throw ArgumentError('PIN must be 4 to 8 digits');
    final rnd = Random.secure();
    final salt = List<int>.generate(16, (_) => rnd.nextInt(256));
    final hash = await _derive(pin, salt, iterations);
    await _store.write(_pinKey, jsonEncode({'s': base64Encode(salt), 'h': base64Encode(hash), 'i': iterations}));
    await _store.delete(_failKey);
  }

  Future<void> removePin() async {
    await _store.delete(_pinKey);
    await _store.delete(_failKey);
  }

  /// Time left before another attempt is allowed, or null.
  Future<Duration?> lockedFor([DateTime? now]) async {
    final raw = await _store.read(_failKey);
    if (raw == null) return null;
    final m = jsonDecode(raw) as Map<String, dynamic>;
    final until = m['until'] as int?;
    if (until == null) return null;
    final left = DateTime.fromMillisecondsSinceEpoch(until).difference(now ?? DateTime.now());
    return left.isNegative ? null : left;
  }

  Future<bool> verifyPin(String pin, {DateTime? now}) async {
    if (await lockedFor(now) != null) return false;
    final raw = await _store.read(_pinKey);
    if (raw == null) return false;
    final m = jsonDecode(raw) as Map<String, dynamic>;
    final salt = base64Decode(m['s'] as String);
    final expected = base64Decode(m['h'] as String);
    final actual = await _derive(pin, salt, (m['i'] as num?)?.toInt() ?? iterations);
    var diff = expected.length ^ actual.length;
    for (var i = 0; i < expected.length && i < actual.length; i++) {
      diff |= expected[i] ^ actual[i];
    }
    if (diff == 0) {
      await _store.delete(_failKey);
      return true;
    }
    final failRaw = await _store.read(_failKey);
    var count = failRaw == null ? 0 : ((jsonDecode(failRaw) as Map)['n'] as int? ?? 0);
    count++;
    final n = now ?? DateTime.now();
    await _store.write(_failKey, jsonEncode({
      'n': count >= maxAttempts ? 0 : count,
      if (count >= maxAttempts) 'until': n.add(lockout).millisecondsSinceEpoch,
    }));
    return false;
  }

  Future<bool> biometricAvailable() async {
    final a = _auth ?? LocalAuthentication();
    try {
      return await a.isDeviceSupported() && (await a.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateBiometric(String reason) async {
    final a = _auth ?? LocalAuthentication();
    try {
      return await a.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
    } catch (_) {
      return false;
    }
  }

  /// Random 32-byte key for database/backup encryption, created once and kept
  /// in platform secure storage.
  Future<String> databaseKey() async {
    const k = 'zl_db_key_v1';
    final existing = await _store.read(k);
    if (existing != null) return existing;
    final rnd = Random.secure();
    final key = base64Encode(List<int>.generate(32, (_) => rnd.nextInt(256)));
    await _store.write(k, key);
    return key;
  }

  /// Random 256-bit key for files kept by the app (documents, safety
  /// snapshots). Created once and kept in platform secure storage.
  Future<List<int>> fileKey() async {
    const k = 'zl_file_key_v1';
    final existing = await _store.read(k);
    if (existing != null) return base64Decode(existing);
    final rnd = Random.secure();
    final key = List<int>.generate(32, (_) => rnd.nextInt(256));
    await _store.write(k, base64Encode(key));
    return key;
  }
}
