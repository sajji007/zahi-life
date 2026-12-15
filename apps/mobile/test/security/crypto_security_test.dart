import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/core/file_crypto.dart';
import 'package:zahi_life/features/security/security_service.dart';

void main() {
  test('password encryption round-trips and rejects a wrong password or tampering', () async {
    final data = utf8.encode('{"hello":"world"}');
    final file = await FileCrypto.encryptWithPassword(data, 'correct horse', iterations: 20000);
    expect(FileCrypto.isPasswordFile(file), isTrue);
    expect(await FileCrypto.decryptWithPassword(file, 'correct horse'), data);
    expect(() => FileCrypto.decryptWithPassword(file, 'wrong'), throwsA(isA<FileCryptoException>()));
    final tampered = [...file]..[file.length - 20] ^= 1;
    expect(() => FileCrypto.decryptWithPassword(tampered, 'correct horse'), throwsA(isA<FileCryptoException>()));
    expect(() => FileCrypto.decryptWithPassword(utf8.encode('not a backup at all, really'), 'x'), throwsA(isA<FileCryptoException>()));
  });

  test('two encryptions of the same data differ (random salt and nonce)', () async {
    final key = List<int>.filled(32, 1);
    final a = await FileCrypto.encryptWithKey([1, 2, 3], key);
    final b = await FileCrypto.encryptWithKey([1, 2, 3], key);
    expect(a, isNot(b));
    expect(await FileCrypto.decryptWithKey(a, key), [1, 2, 3]);
  });

  group('PIN', () {
    late MemorySecretStore store;
    late SecurityService sec;
    setUp(() {
      store = MemorySecretStore();
      sec = SecurityService(store: store, iterations: 1000);
    });

    test('valid PIN format', () {
      expect(SecurityService.isValidPin('1234'), isTrue);
      expect(SecurityService.isValidPin('12345678'), isTrue);
      expect(SecurityService.isValidPin('123'), isFalse);
      expect(SecurityService.isValidPin('12a4'), isFalse);
    });

    test('PIN is stored only as a salted hash and verifies', () async {
      expect(await sec.hasPin(), isFalse);
      await sec.setPin('4821');
      expect(await sec.hasPin(), isTrue);
      final stored = await store.read('zl_pin_v1');
      expect(stored, isNot(contains('4821')));
      expect(await sec.verifyPin('4821'), isTrue);
      expect(await sec.verifyPin('0000'), isFalse);
      await sec.removePin();
      expect(await sec.hasPin(), isFalse);
    });

    test('locks out after repeated wrong PINs', () async {
      await sec.setPin('4821');
      for (var i = 0; i < SecurityService.maxAttempts; i++) {
        await sec.verifyPin('1111');
      }
      expect(await sec.lockedFor(), isNotNull);
      expect(await sec.verifyPin('4821'), isFalse, reason: 'even the right PIN waits during lockout');
    });

    test('database and file keys are created once and reused', () async {
      final k1 = await sec.databaseKey();
      expect(await sec.databaseKey(), k1);
      final f1 = await sec.fileKey();
      expect(f1, hasLength(32));
      expect(await sec.fileKey(), f1);
    });
  });
}
