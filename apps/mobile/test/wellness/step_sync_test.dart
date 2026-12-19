import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/features/wellness/step_sync.dart';

void main() {
  test('only recent, valid days are copied from the phone counter', () {
    final now = DateTime(2026, 12, 19, 21);
    final days = stepDaysToSave({
      '2026-12-19': 6400,
      '2026-12-18': 9100,
      '2026-12-10': 5000, // too old
      '2026-12-20': 300, // future
      '2026-02-30': 10, // not a date
      'junk': 5,
      '2026-12-17': -4, // impossible
    }, now);
    expect(days, {DateTime(2026, 12, 19): 6400, DateTime(2026, 12, 18): 9100});
  });
}
