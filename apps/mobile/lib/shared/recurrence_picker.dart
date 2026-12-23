import 'package:material_ui/material_ui.dart';

import '../core/recurrence.dart';
import '../localization/l10n.dart';

const _weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Picks once / daily / weekly (with days) / monthly / yearly / every N days.
class RecurrencePicker extends StatelessWidget {
  const RecurrencePicker({super.key, required this.value, required this.onChanged, this.anchor});
  final RecurrenceRule value;
  final ValueChanged<RecurrenceRule> onChanged;
  final DateTime? anchor;

  @override
  Widget build(BuildContext context) {
    final options = <RecurrenceFreq, String>{
      RecurrenceFreq.none: context.tr('Once'),
      RecurrenceFreq.daily: context.tr('Daily'),
      RecurrenceFreq.weekly: context.tr('Weekly'),
      RecurrenceFreq.monthly: context.tr('Monthly'),
      RecurrenceFreq.yearly: context.tr('Yearly'),
      RecurrenceFreq.everyNDays: context.tr('Every few days'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DropdownButtonFormField<RecurrenceFreq>(
        isExpanded: true,
        initialValue: value.freq,
        decoration: InputDecoration(labelText: context.tr('Repeat')),
        items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (f) {
          if (f == null) return;
          onChanged(switch (f) {
            RecurrenceFreq.weekly => RecurrenceRule(freq: f, weekdays: [anchor?.weekday ?? DateTime.now().weekday]),
            RecurrenceFreq.everyNDays => const RecurrenceRule(freq: RecurrenceFreq.everyNDays, interval: 2),
            _ => RecurrenceRule(freq: f),
          });
        },
      ),
      if (value.freq == RecurrenceFreq.weekly)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(spacing: 6, children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                label: Text(context.tr(_weekdayNames[d - 1])),
                selected: value.weekdays.contains(d),
                onSelected: (sel) {
                  final days = {...value.weekdays};
                  sel ? days.add(d) : days.remove(d);
                  if (days.isEmpty) return;
                  onChanged(RecurrenceRule(freq: RecurrenceFreq.weekly, weekdays: days.toList()..sort()));
                },
              ),
          ]),
        ),
      if (value.freq == RecurrenceFreq.everyNDays)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Text(context.tr('Every')),
            const SizedBox(width: 8),
            IconButton(
                onPressed: value.interval > 2 ? () => onChanged(RecurrenceRule(freq: RecurrenceFreq.everyNDays, interval: value.interval - 1)) : null,
                icon: const Icon(Icons.remove)),
            Text('${value.interval}'),
            IconButton(
                onPressed: value.interval < 60 ? () => onChanged(RecurrenceRule(freq: RecurrenceFreq.everyNDays, interval: value.interval + 1)) : null,
                icon: const Icon(Icons.add)),
            Text(context.tr('days')),
          ]),
        ),
    ]);
  }
}
