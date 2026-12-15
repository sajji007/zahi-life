import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/localization/l10n.dart';

/// Every literal passed to tr(...) must have an Urdu translation with the
/// same {placeholders}. Run from apps/mobile (flutter test does this).
void main() {
  const lit = r"'(?:[^'\\\n]|\\.)*'";
  final call = RegExp(r"\btr\(\s*((?:" + lit + r"\s*)+)");
  final litRe = RegExp(lit);
  String unescape(String s) =>
      s.replaceAll(r"\'", "'").replaceAll(r'\n', '\n').replaceAll(r'\$', r'$').replaceAll(r'\\', r'\');

  Set<String> usedStrings() {
    final out = <String>{};
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('.g.dart')) continue;
      for (final m in call.allMatches(f.readAsStringSync())) {
        out.add(unescape(litRe.allMatches(m.group(1)!).map((p) => p.group(0)!.substring(1, p.group(0)!.length - 1)).join()));
      }
    }
    return out;
  }

  final ur = L10n.parse(File('assets/l10n/ur.json').readAsStringSync());
  final ph = RegExp(r'\{\w+\}');
  List<String> holders(String s) => ph.allMatches(s).map((m) => m.group(0)!).toList()..sort();

  test('every translated string is in Urdu and keeps its placeholders', () {
    for (final e in ur.entries) {
      expect(e.value.trim(), isNotEmpty, reason: e.key);
      expect(holders(e.value), holders(e.key), reason: e.key);
    }
  });

  test('every tr() string in the app has an Urdu translation', () {
    final missing = usedStrings().where((s) => !ur.containsKey(s)).toList();
    expect(missing, isEmpty, reason: const JsonEncoder.withIndent(' ').convert(missing));
  });
}
