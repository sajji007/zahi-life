import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/core/feature_flags.dart';
import 'package:zahi_life/features/monetization/plans.dart';

void main() {
  final contract = jsonDecode(File('../../packages/shared_contracts/feature_flags.json').readAsStringSync()) as Map;
  final flags = (contract['flags'] as List).cast<Map>();

  test('app flags match the shared contract keys and defaults', () {
    final app = FeatureFlags.defaults.toMap();
    expect(app.keys.toSet(), {for (final f in flags) f['key']});
    for (final f in flags) {
      expect(app[f['key']], f['default'], reason: '${f['key']}');
    }
  });

  test('the newest database migration allows exactly the contract flag keys', () {
    final dir = Directory('../../backend/supabase/migrations');
    final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.sql')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    final withCheck = files.lastWhere((f) => f.readAsStringSync().contains("'finance','tasks'"));
    final sql = withCheck.readAsStringSync();
    final start = sql.lastIndexOf("'finance','tasks'");
    final list = sql.substring(start, sql.indexOf(')', start));
    final keys = RegExp(r"'([A-Za-z]+)'").allMatches(list).map((m) => m.group(1)).toSet();
    expect(keys, {for (final f in flags) f['key']});
  });

  test('password vault stays off and cannot be switched remotely', () {
    final f = FeatureFlags.fromRemote('{"passwordVault": true, "ads": "yes", "billing": true, "evil": true}');
    expect(f.passwordVault, isFalse);
    expect(f.ads, isFalse);
    expect(f.billing, isTrue);
    expect(FeatureFlags.fromRemote('not json'), isA<FeatureFlags>());
  });

  test('plan product ids match the shared contract', () {
    final plans = (jsonDecode(File('../../packages/shared_contracts/plans.json').readAsStringSync())['plans'] as List).cast<Map>();
    for (final p in plans.where((p) => p['productId'] != null)) {
      expect(Plans.all.any((d) => d.productId == p['productId'] && d.key == p['id'] && d.defaultPricePkr * 100 == p['priceMinor']), isTrue, reason: '${p['id']}');
    }
  });
}
