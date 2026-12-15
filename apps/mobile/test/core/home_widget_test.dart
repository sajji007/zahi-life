import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:zahi_life/features/islam/prayer_times.dart';
import 'package:zahi_life/localization/l10n.dart';
import 'package:zahi_life/services/home_widget_service.dart';
import 'package:zahi_life/shared/format.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en'));
  test('widget taps go to the right screen', () {
    expect(routeForWidgetUri(Uri.parse('zahilife://assistant?listen=1')), '/assistant?listen=1');
    expect(routeForWidgetUri(Uri.parse('zahilife://expense')), '/more/finance?add=expense');
    expect(routeForWidgetUri(Uri.parse('zahilife://islam')), '/more/islam');
    expect(routeForWidgetUri(Uri.parse('zahilife://home')), '/home');
    expect(routeForWidgetUri(Uri.parse('https://example.com/assistant')), isNull);
    expect(routeForWidgetUri(null), isNull);
  });

  test('widget lines', () {
    final l = buildWidgetLines(
      l10n: L10n.english,
      fmt: Fmt('en', 'PKR'),
      spentTodayMinor: 125000,
      openTasks: 3,
      nextPrayer: (Prayer.asr, DateTime(2026, 12, 15, 16, 9)),
    );
    expect(l.spent, contains('1,250'));
    expect(l.tasks, '3 open tasks');
    expect(l.prayer, contains('Asr'));
    final none = buildWidgetLines(l10n: L10n.english, fmt: Fmt('en', 'PKR'), spentTodayMinor: 0, openTasks: 0);
    expect(none.tasks, 'No open tasks');
    expect(none.prayer, '');
  });
}
