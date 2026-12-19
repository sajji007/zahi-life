import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/family/family_share.dart';
import 'package:zahi_life/services/cloud/cloud_client.dart';
import 'package:zahi_life/services/cloud/cloud_copy.dart';

import 'fake_supabase.dart';

void main() {
  late FakeSupabase server;
  late DateTime now;
  CloudClient client(MemoryKv kv) =>
      CloudClient(baseUrl: 'https://x.supabase.co', anonKey: 'anon', http: server.call, secrets: kv, clock: () => now);

  setUp(() {
    server = FakeSupabase();
    now = DateTime(2026, 12, 19, 10);
  });

  group('sign-in', () {
    test('nothing happens without a backend address', () async {
      final c = CloudClient(baseUrl: '', anonKey: '', http: server.call, secrets: MemoryKv());
      expect(c.configured, isFalse);
      await expectLater(c.sendCode('a@b.com'), throwsA(isA<CloudException>()));
      expect(await c.session(), isNull);
      expect(server.calls, isEmpty);
    });

    test('email code signs in; wrong code is refused; tokens kept in secure storage', () async {
      final kv = MemoryKv();
      final c = client(kv);
      await expectLater(c.sendCode('not an email'), throwsA(isA<CloudException>()));
      await c.sendCode(' Sajjad@Example.com ');
      await expectLater(c.verifyCode('sajjad@example.com', '000000'), throwsA(predicate((e) => e is CloudException && e.code == 'bad_code')));
      final s = await c.verifyCode('sajjad@example.com', '123 456');
      expect(s.userId, 'u1');
      expect(kv.map[CloudClient.sessionKey], contains('rt-u1'));
      // A new client (app restart) finds the session.
      expect((await client(kv).session())?.userId, 'u1');
    });

    test('an old session is refreshed; sign-out forgets it', () async {
      final kv = MemoryKv();
      final c = client(kv);
      await c.verifyCode('a@b.com', '123456');
      now = now.add(const Duration(hours: 2));
      final s = await c.session();
      expect(s, isNotNull);
      expect(server.calls, contains('POST /auth/v1/token'));
      await c.signOut();
      expect(kv.map, isEmpty);
      expect(await c.session(), isNull);
    });
  });

  group('cloud copy', () {
    test('uploads a locked copy, keeps the newest 3, downloads it back', () async {
      final kv = MemoryKv();
      final c = client(kv);
      await c.verifyCode('a@b.com', '123456');
      var n = 0;
      final svc = CloudCopyService(c, (pw) async {
        expect(pw, 'long-password');
        return Uint8List.fromList([n++, 9, 9]);
      });
      for (var i = 0; i < 5; i++) {
        await svc.upload('long-password', device: 'Phone');
      }
      final list = await svc.list();
      expect(list.length, 3);
      expect(await svc.download(list.first.id), [4, 9, 9]);
      expect(server.tables['sync_snapshots']!.every((r) => r['payload'] is String), isTrue);
    });

    test('signed out: upload is refused before anything is sent', () async {
      final svc = CloudCopyService(client(MemoryKv()), (_) async => Uint8List(3));
      await expectLater(svc.upload('long-password'), throwsA(predicate((e) => e is CloudException && e.code == 'signed_out')));
      expect(server.tables['sync_snapshots'], isEmpty);
    });
  });

  group('family sharing', () {
    test('invite codes round-trip and reject junk', () {
      final id = FamilyInvite.newFamilyId(Random(1));
      final secret = List<int>.generate(32, (i) => i);
      final code = FamilyInvite.encode(id, secret);
      expect(code, startsWith('ZLF1-'));
      final (back, key) = FamilyInvite.decode(' $code ');
      expect(back, id);
      expect(key, secret);
      expect(() => FamilyInvite.decode('ZLF1-abc'), throwsA(isA<FamilyException>()));
      expect(() => FamilyInvite.decode('hello'), throwsA(isA<FamilyException>()));
    });

    test('two phones share a locked list; the server never sees the words', () async {
      final kvA = MemoryKv(), kvB = MemoryKv();
      final a = client(kvA);
      await a.verifyCode('a@b.com', '123456');
      final famA = FamilyService(a, kvA, random: Random(2));
      final m = await famA.create('Sajjad');
      await famA.addShopping('Doodh', qty: '2 kg');
      await famA.addExpense(125000, note: 'Sabzi');

      server.user = 'u2';
      final b = client(kvB);
      await b.verifyCode('wife@b.com', '123456');
      final famB = FamilyService(b, kvB, random: Random(3));
      await expectLater(famB.join('ZLF1-${'A' * 64}', 'Amna'), throwsA(isA<FamilyException>()));
      await famB.join(m.inviteCode, 'Amna');
      var data = await famB.pull();
      expect(data.shopping.single.name, 'Doodh');
      expect(data.shopping.single.by, 'Sajjad');
      expect(data.expenses.single.amountMinor, 125000);
      expect(data.spentIn(2026, 12), 125000);

      await famB.setDone(data.shopping.single, true);
      await famB.addShopping('Anday');
      server.user = 'u1';
      data = await famA.pull();
      expect(data.shopping.map((s) => (s.name, s.done)), [('Doodh', true), ('Anday', false)]);
      await famA.remove(data.shopping.last.id);
      expect((await famA.pull()).shopping.length, 1);

      final stored = jsonEncode(server.tables['family_items']);
      expect(stored.contains('Doodh'), isFalse);
      expect(stored.contains('Sabzi'), isFalse);
      expect(jsonEncode(server.families).contains(base64Encode(m.secret)), isFalse);
    });

    test('a second family needs leaving the first', () async {
      final kv = MemoryKv();
      final c = client(kv);
      await c.verifyCode('a@b.com', '123456');
      final f = FamilyService(c, kv, random: Random(4));
      await f.create('A');
      await expectLater(f.create('A'), throwsA(isA<FamilyException>()));
      await f.leave();
      expect(await f.membership(), isNull);
    });
  });
}
