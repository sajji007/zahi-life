import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/assistant/ai/ai_provider.dart';
import 'package:zahi_life/features/assistant/engine/intent.dart';

import '../support/test_db.dart';

class _FakeRemote implements AiProvider {
  int calls = 0;
  @override
  String get id => 'proxy';
  @override
  Future<ParsedCommand?> interpret(String text, {required String language}) async {
    calls++;
    return commandFromJson({'intent': 'addTask', 'description': text}, original: text);
  }
}

void main() {
  test('local rules answer first and the remote is not called', () async {
    final remote = _FakeRemote();
    final r = AiRouter(local: LocalRuleProvider(defaultCurrency: 'PKR'), remote: remote);
    final p = await r.interpret('Aaj 500 rupay petrol', language: 'ur');
    expect(p!.intent, Intent.addExpense);
    expect(remote.calls, 0);
  });

  test('without a remote provider, unknown text gives nothing', () async {
    final r = AiRouter(local: LocalRuleProvider(defaultCurrency: 'PKR'));
    expect(await r.interpret('qwerty zxcv', language: 'en'), isNull);
  });

  test('remote use is counted and stops at the daily limit', () async {
    final db = openTestDb();
    addTearDown(db.close);
    final remote = _FakeRemote();
    final quota = AiQuota(db, dailyLimits: const {'free': 2});
    final r = AiRouter(local: LocalRuleProvider(defaultCurrency: 'PKR'), remote: remote, quota: quota);
    for (var i = 0; i < 3; i++) {
      await r.interpret('qwerty ${'abc'[i]}', language: 'en');
    }
    expect(remote.calls, 2);
    expect(await quota.usedToday('proxy'), 2);
  });

  test('remote JSON is validated and always needs confirmation', () {
    expect(commandFromJson({'intent': 'deleteEverything'}, original: 'x'), isNull);
    expect(commandFromJson({'intent': 'unknown'}, original: 'x'), isNull);
    final p = commandFromJson({
      'intent': 'addExpense',
      'amount': -5,
      'currency': 'pkr',
      'date': '2026-02-30',
      'time': 5000,
      'recurrence': 'hourly',
      'items': ['a', 3, ' '],
    }, original: 'x')!;
    expect(p.amount, isNull);
    expect(p.currency, 'PKR');
    expect(p.date, isNull);
    expect(p.time, isNull);
    expect(p.recurrence, isNull);
    expect(p.items, ['a']);
    expect(p.needsConfirmation, isTrue);
  });

  test('the proxy refuses plain http and missing sign-in', () async {
    final http = ProxyAiProvider(endpoint: Uri.parse('http://example.com/ai'), authToken: () async => 't');
    expect(await http.interpret('hello', language: 'en'), isNull);
    final noToken = ProxyAiProvider(endpoint: Uri.parse('https://example.invalid/ai'), authToken: () async => null);
    expect(await noToken.interpret('hello', language: 'en'), isNull);
  });
}
