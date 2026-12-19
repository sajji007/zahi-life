import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/app/providers.dart';
import 'package:zahi_life/core/feature_flags.dart';
import 'package:zahi_life/services/remote_config.dart';

import '../support/test_db.dart';

final _helperProvider = Provider<Ref>((ref) => ref);

void main() {
  test('app_config answer is validated: booleans and short texts only', () {
    final cfg = parseAppConfig(jsonEncode({
      'flags': {'quran': true, 'ads': 'yes', 'islam': false},
      'announcements': [
        {'id': 'a1', 'title': 'Eid Mubarak', 'body': 'Have a happy Eid.', 'language': 'en'},
        {'id': 'a2', 'title': '', 'body': 'no title', 'language': 'en'},
        {'id': 'a3', 'title': 'x', 'body': 'y' * 1001, 'language': 'en'},
        {'id': 'a4', 'title': 'Hi', 'body': 'Urdu', 'language': 'urdu'},
        'junk',
      ],
    }))!;
    expect(cfg.flags, {'quran': true, 'islam': false});
    expect(cfg.announcements.map((a) => a.id), ['a1']);
    expect(parseAppConfig('not json'), isNull);
    expect(parseAppConfig('[1,2]'), isNull);
  });

  test('the flags document turns known switches only', () {
    final f = FeatureFlags.fromRemote(jsonEncode({'quran': true, 'islam': false, 'passwordVault': true, 'nope': true}));
    expect(f.quran, isTrue);
    expect(f.islam, isFalse);
    expect(f.passwordVault, isFalse);
    expect(FeatureFlags.defaults.quran, isFalse, reason: 'Quran stays off until the admin turns it on');
  });

  test('messages in the user language first, English otherwise, closed ones hidden', () {
    const all = [
      Announcement(id: '1', title: 'a', body: 'b', language: 'en'),
      Announcement(id: '2', title: 'a', body: 'b', language: 'ur'),
      Announcement(id: '3', title: 'a', body: 'b', language: 'ur'),
    ];
    expect(visibleAnnouncements(all, 'ur', {}).map((a) => a.id), ['2', '3']);
    expect(visibleAnnouncements(all, 'ur', {'2'}).map((a) => a.id), ['3']);
    expect(visibleAnnouncements(all, 'ar', {}).map((a) => a.id), ['1']);
    expect(visibleAnnouncements(all, 'ur', {'2', '3'}).map((a) => a.id), ['1']);
  });

  test('rollout share: a feature at 30% reaches installs 0-29 only', () {
    final cfg = parseAppConfig(jsonEncode({
      'flags': {'quran': true, 'islam': true, 'ads': false},
      'rollout': {'quran': 30, 'ads': 50, 'islam': 150, 'bad': 'x'},
    }))!;
    expect(cfg.rollout, {'quran': 30, 'ads': 50});
    expect(cfg.flagsFor(0), {'quran': true, 'islam': true, 'ads': false});
    expect(cfg.flagsFor(29)['quran'], isTrue);
    expect(cfg.flagsFor(30)['quran'], isFalse);
    expect(cfg.flagsFor(99)['islam'], isTrue, reason: 'no rollout means everyone');
    expect(cfg.flagsFor(10)['ads'], isFalse, reason: 'rollout never turns a switched-off feature on');
  });

  group('refresh', () {
    late ProviderContainer c;
    setUp(() {
      final db = openTestDb();
      c = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
      addTearDown(() async {
        c.dispose();
        await db.close();
      });
    });

    test('does nothing when no backend is configured', () async {
      var called = false;
      final ok = await refreshRemoteConfig(c.read(_helperProvider), appVersion: '0.2.0', baseUrl: '', key: '', transport: (_, _, _) async {
        called = true;
        return '{}';
      });
      expect(ok, isFalse);
      expect(called, isFalse);
    });

    test('saves flags and messages, sends only the app version, and waits 30 minutes', () async {
      final ref = c.read(_helperProvider);
      final sent = <String>[];
      Uri? hit;
      Future<String?> t(Uri u, Map<String, String> h, String body) async {
        hit = u;
        sent.add(body);
        expect(h['apikey'], 'public-anon');
        return jsonEncode({
          'flags': {'quran': true},
          'announcements': [
            {'id': 'a1', 'title': 'Hello', 'body': 'New update', 'language': 'en'}
          ],
        });
      }

      final now = DateTime(2026, 12, 15, 10);
      expect(await refreshRemoteConfig(ref, appVersion: '0.2.0', baseUrl: 'https://x.supabase.co/', key: 'public-anon', transport: t, now: now), isTrue);
      expect(hit.toString(), 'https://x.supabase.co/rest/v1/rpc/app_config');
      expect(jsonDecode(sent.single), {'app_version': '0.2.0'});
      expect((await c.read(flagsProvider.future)).quran, isTrue);
      expect((await c.read(announcementsProvider.future)).single.title, 'Hello');

      expect(
          await refreshRemoteConfig(ref,
              appVersion: '0.2.0',
              baseUrl: 'https://x.supabase.co', key: 'public-anon', transport: t, now: now.add(const Duration(minutes: 10))),
          isFalse);
      expect(sent.length, 1);
      expect(
          await refreshRemoteConfig(ref,
              appVersion: '0.2.0',
              baseUrl: 'https://x.supabase.co', key: 'public-anon', transport: t, now: now.add(const Duration(minutes: 31))),
          isTrue);
    });

    test('a failed or broken answer keeps the old settings', () async {
      final ref = c.read(_helperProvider);
      await c.read(settingsRepoProvider).setRaw(RemoteConfigSource.flagsKey, '{"quran":true}');
      expect(await refreshRemoteConfig(ref, appVersion: '0.2.0', baseUrl: 'https://x', key: 'k', transport: (_, _, _) async => null), isFalse);
      expect(await refreshRemoteConfig(ref, appVersion: '0.2.0', baseUrl: 'https://x', key: 'k', transport: (_, _, _) async => '<html>', force: true),
          isFalse);
      expect((await c.read(flagsProvider.future)).quran, isTrue);
    });

    test('the install number is made once and kept', () async {
      final ref = c.read(_helperProvider);
      final a = await installBucket(ref);
      final b = await installBucket(ref);
      expect(a, b);
      expect(a, inInclusiveRange(0, 99));
    });

    test('an http address is never used', () async {
      expect(await refreshRemoteConfig(c.read(_helperProvider), appVersion: '0.2.0', baseUrl: 'http://x', key: 'k', transport: (_, _, _) async => '{}'),
          isFalse);
    });
  });
}
