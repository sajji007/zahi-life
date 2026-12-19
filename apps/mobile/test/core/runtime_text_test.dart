import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/core/recurrence.dart';
import 'package:zahi_life/core/runtime_text.dart';

void main() {
  final ur = (jsonDecode(File('assets/l10n/ur.json').readAsStringSync()) as Map).cast<String, String>();
  String trUr(String t, [Map<String, Object?> a = const {}]) {
    var s = ur[t] ?? t;
    a.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    return s;
  }

  String trEn(String t, [Map<String, Object?> a = const {}]) {
    var s = t;
    a.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    return s;
  }

  test('app-made reminder titles follow the app language', () {
    expect(localizeTitle('Insurance due: Corolla', trUr), 'انشورنس کی تاریخ: Corolla');
    expect(localizeTitle('Warranty ends: Fridge', trEn), 'Warranty ends: Fridge');
    expect(localizeTitle('Dawai lena', trUr), 'Dawai lena', reason: 'user titles stay as typed');
    expect(localizeTitle('Expires: ', trUr), 'Expires: ');
  });

  test('repeat descriptions in Urdu', () {
    expect(describeRecurrence(const RecurrenceRule(freq: RecurrenceFreq.everyNDays, interval: 3), trUr), 'ہر 3 دن');
    expect(describeRecurrence(const RecurrenceRule(freq: RecurrenceFreq.weekly, interval: 1), trUr), 'ہفتہ وار');
    expect(describeRecurrence(const RecurrenceRule(freq: RecurrenceFreq.monthly, interval: 2), trEn), 'Every 2 months');
  });
}
