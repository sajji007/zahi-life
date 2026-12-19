import 'recurrence.dart';

typedef TrFn = String Function(String text, [Map<String, Object?> args]);

/// Reminder titles that the app writes itself (from vehicles, home items,
/// documents and birthdays) are stored in English with the item's name. They
/// are translated when shown or notified, so they follow the app language.
/// Each pattern sits in a tr() call so the Urdu coverage test sees it.
List<(String, String Function(TrFn, String))> _patterns() => [
      ('Birthday: ', (tr, n) => tr('Birthday: {name}', {'name': n})),
      ('Insurance due: ', (tr, n) => tr('Insurance due: {name}', {'name': n})),
      ('Registration / token due: ', (tr, n) => tr('Registration / token due: {name}', {'name': n})),
      ('Oil change due: ', (tr, n) => tr('Oil change due: {name}', {'name': n})),
      ('Expires: ', (tr, n) => tr('Expires: {name}', {'name': n})),
      ('Maintenance: ', (tr, n) => tr('Maintenance: {name}', {'name': n})),
      ('Warranty ends: ', (tr, n) => tr('Warranty ends: {name}', {'name': n})),
      ('Document expires: ', (tr, n) => tr('Document expires: {name}', {'name': n})),
    ];

String localizeTitle(String title, TrFn tr) {
  for (final (prefix, build) in _patterns()) {
    if (title.startsWith(prefix) && title.length > prefix.length) return build(tr, title.substring(prefix.length));
  }
  return title;
}

/// "Every 3 days" and friends, in the app language.
String describeRecurrence(RecurrenceRule r, TrFn tr) => switch (r.freq) {
      RecurrenceFreq.none => tr('Once'),
      RecurrenceFreq.daily => r.interval == 1 ? tr('Daily') : tr('Every {n} days', {'n': r.interval}),
      RecurrenceFreq.everyNDays => tr('Every {n} days', {'n': r.interval}),
      RecurrenceFreq.weekly => r.interval == 1 ? tr('Weekly') : tr('Every {n} weeks', {'n': r.interval}),
      RecurrenceFreq.monthly => r.interval == 1 ? tr('Monthly') : tr('Every {n} months', {'n': r.interval}),
      RecurrenceFreq.yearly => tr('Yearly'),
    };
