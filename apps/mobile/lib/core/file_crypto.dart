import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// AES-256-GCM (from the audited `cryptography` package) with a small header.
///
/// Key file format:      "ZLK1" | nonce(12) | ciphertext | mac(16)
/// Password file format: "ZLP1" | iterations(4, big endian) | salt(16) | nonce(12) | ciphertext | mac(16)
///
/// GCM authenticates the data, so a wrong key/password or a changed file
/// fails with [FileCryptoException] instead of returning garbage.
class FileCrypto {
  const FileCrypto._();

  static final _aes = AesGcm.with256bits();
  static const _keyMagic = [0x5A, 0x4C, 0x4B, 0x31]; // ZLK1
  static const _pwMagic = [0x5A, 0x4C, 0x50, 0x31]; // ZLP1
  static const defaultIterations = 210000;

  static List<int> _random(int n) {
    final r = Random.secure();
    return List<int>.generate(n, (_) => r.nextInt(256));
  }

  static Future<Uint8List> encryptWithKey(List<int> data, List<int> key) async {
    if (key.length != 32) throw ArgumentError('key must be 32 bytes');
    final box = await _aes.encrypt(data, secretKey: SecretKey(key), nonce: _random(12));
    return Uint8List.fromList([..._keyMagic, ...box.nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  static Future<Uint8List> decryptWithKey(List<int> file, List<int> key) async {
    if (file.length < 4 + 12 + 16 || !_starts(file, _keyMagic)) throw const FileCryptoException('not an encrypted file');
    return _open(file.sublist(4), SecretKey(key));
  }

  static Future<Uint8List> encryptWithPassword(List<int> data, String password, {int iterations = defaultIterations}) async {
    final salt = _random(16);
    final key = await _derive(password, salt, iterations);
    final box = await _aes.encrypt(data, secretKey: key, nonce: _random(12));
    final it = ByteData(4)..setUint32(0, iterations);
    return Uint8List.fromList(
        [..._pwMagic, ...it.buffer.asUint8List(), ...salt, ...box.nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  static Future<Uint8List> decryptWithPassword(List<int> file, String password) async {
    if (file.length < 4 + 4 + 16 + 12 + 16 || !_starts(file, _pwMagic)) {
      throw const FileCryptoException('not a Zahi Life backup');
    }
    final iterations = ByteData.sublistView(Uint8List.fromList(file.sublist(4, 8))).getUint32(0);
    if (iterations < 10000 || iterations > 5000000) throw const FileCryptoException('bad header');
    final salt = file.sublist(8, 24);
    return _open(file.sublist(24), await _derive(password, salt, iterations));
  }

  static bool isPasswordFile(List<int> file) => file.length > 4 && _starts(file, _pwMagic);

  static Future<Uint8List> _open(List<int> rest, SecretKey key) async {
    final nonce = rest.sublist(0, 12);
    final mac = rest.sublist(rest.length - 16);
    final ct = rest.sublist(12, rest.length - 16);
    try {
      final out = await _aes.decrypt(SecretBox(ct, nonce: nonce, mac: Mac(mac)), secretKey: key);
      return Uint8List.fromList(out);
    } on SecretBoxAuthenticationError {
      throw const FileCryptoException('wrong password or damaged file');
    }
  }

  static Future<SecretKey> _derive(String password, List<int> salt, int iterations) =>
      Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256)
          .deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

  static bool _starts(List<int> data, List<int> magic) {
    for (var i = 0; i < magic.length; i++) {
      if (data[i] != magic[i]) return false;
    }
    return true;
  }
}

class FileCryptoException implements Exception {
  const FileCryptoException(this.message);
  final String message;
  @override
  String toString() => 'FileCryptoException: $message';
}
