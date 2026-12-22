import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../core/dates.dart';
import '../../localization/l10n.dart';
import '../../shared/clock.dart';
import '../../shared/depth.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import 'islam_screens.dart' show hijriFor;
import 'islam_settings.dart';
import 'prayer_log.dart';
import 'prayer_times.dart';
import '../../core/digits.dart';

const _green = Color(0xFF0F766E);

String _markLabel(String Function(String) tr, PrayerMark m) => switch (m) {
      PrayerMark.onTime => tr('Prayed on time'),
      PrayerMark.jamaat => tr('Prayed in jamaat'),
      PrayerMark.late => tr('Prayed late'),
      PrayerMark.missed => tr('Missed (add to qaza)'),
      PrayerMark.excused => tr('Excused'),
    };

(IconData, Color) _markLook(PrayerMark? m) => switch (m) {
      PrayerMark.onTime => (Icons.check_circle, Brand.emerald),
      PrayerMark.jamaat => (Icons.groups, _green),
      PrayerMark.late => (Icons.schedule, Brand.warning),
      PrayerMark.missed => (Icons.cancel, Brand.danger),
      PrayerMark.excused => (Icons.remove_circle, Brand.indigo),
      null => (Icons.radio_button_unchecked, Colors.grey),
    };

class PrayerLogScreen extends ConsumerStatefulWidget {
  const PrayerLogScreen({super.key});
  @override
  ConsumerState<PrayerLogScreen> createState() => _PrayerLogScreenState();
}

class _PrayerLogScreenState extends ConsumerState<PrayerLogScreen> {
  /// Days back from today, so the screen moves on by itself at midnight.
  int _back = 0;

  Future<void> _change(PrayerLog Function(PrayerLog l) f) => ref.read(prayerLogProvider.notifier).change(f);

  @override
  Widget build(BuildContext context) {
    final flags = ref.watch(flagsProvider).value;
    final log = ref.watch(prayerLogProvider).value;
    final today = ref.watch(todayProvider);
    final fmt = ref.watch(fmtProvider);
    final settings = ref.watch(islamSettingsProvider).value ?? const IslamSettings();
    String tr(String t) => context.tr(t);
    if (!(flags?.prayerLog ?? true) || log == null) {
      return Scaffold(
        appBar: ZAppBar(title: Text(context.tr('Prayer record'))),
        body: log == null
            ? const Center(child: CircularProgressIndicator())
            : EmptyState(icon: Icons.lock_outline, text: context.tr('This section is switched off for now.')),
      );
    }
    final day = DateTime(today.year, today.month, today.day - _back);
    final times = settings.calculator?.forDate(day);
    final hToday = hijriFor(today, settings.hijriAdjust);
    // Fasts in the current Hijri month and year.
    var fastsMonth = 0, fastsYear = 0;
    if (hToday != null) {
      for (final f in log.fasts) {
        final d = DateTime.tryParse(f);
        final h = d == null ? null : hijriFor(d, settings.hijriAdjust);
        if (h == null || h.$3 != hToday.$3) continue;
        fastsYear++;
        if (h.$2 == hToday.$2) fastsMonth++;
      }
    }
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Prayer record'))),
      body: ListView(padding: const EdgeInsets.only(top: 6, bottom: 32), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: Raised3D(
            colors: const [Color(0xFF0D9488), _green, Color(0xFF134E4A)],
            child: Row(children: [
              Expanded(child: _Big('${log.prayedOn(today)}/5', context.tr('Today'))),
              Expanded(child: _Big('${log.streak(today)}', context.tr('Full days in a row'))),
              Expanded(child: _Big('${log.qazaTotal}', context.tr('Qaza left'))),
            ]),
          ),
        ),
        SectionCard(
          accent: _green,
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 10),
          child: Column(children: [
            Row(children: [
              IconButton(tooltip: context.tr('Previous day'), icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => _back++)),
              Expanded(
                child: Text(
                  _back == 0 ? context.tr('Today') : (_back == 1 ? context.tr('Yesterday') : fmt.weekdayDate(day)),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                  tooltip: context.tr('Next day'),
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _back == 0 ? null : () => setState(() => _back--)),
            ]),
            for (final p in fivePrayers)
              Builder(builder: (context) {
                final m = log.markOf(day, p);
                final (icon, color) = _markLook(m);
                return ListTile(
                  key: ValueKey('mark_${p.name}'),
                  leading: Icon(icon, color: color, size: 30),
                  title: Text(prayerName(tr, p), style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text([
                    if (times != null) fmt.time(times[p]),
                    if (m != null) _markLabel(tr, m),
                  ].join(' · ')),
                  // One tap marks it prayed (or clears it); the menu has the rest.
                  onTap: () => _change((l) => l.withMark(day, p, m == null ? PrayerMark.onTime : null)),
                  trailing: PopupMenuButton<String>(
                    tooltip: context.tr('More choices'),
                    onSelected: (v) => _change((l) => l.withMark(day, p, PrayerMark.fromCode(v))),
                    itemBuilder: (_) => [
                      for (final x in PrayerMark.values)
                        PopupMenuItem(
                          value: x.code,
                          child: Row(children: [
                            Icon(_markLook(x).$1, color: _markLook(x).$2),
                            const SizedBox(width: 10),
                            Flexible(child: Text(_markLabel(tr, x))),
                          ]),
                        ),
                      if (m != null) PopupMenuItem(value: '-', child: Text(context.tr('Clear'))),
                    ],
                  ),
                );
              }),
          ]),
        ),
        SectionCard(
          title: context.tr('Last 7 days'),
          icon: Icons.calendar_view_week,
          accent: Brand.indigo,
          child: Row(children: [
            for (var i = 6; i >= 0; i--)
              Expanded(
                child: Builder(builder: (context) {
                  final d = DateTime(today.year, today.month, today.day - i);
                  final n = log.prayedOn(d);
                  final full = log.complete(d);
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _back = i),
                    child: Column(children: [
                      Text('${d.day}', style: Theme.of(context).textTheme.labelMedium),
                      const SizedBox(height: 4),
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: full ? _green : _green.withValues(alpha: n == 0 ? 0.08 : 0.15 + n * 0.08),
                        foregroundColor: full ? Colors.white : Theme.of(context).colorScheme.onSurface,
                        child: full ? const Icon(Icons.check, size: 18) : Text('$n'),
                      ),
                    ]),
                  );
                }),
              ),
          ]),
        ),
        SectionCard(
          title: context.tr('Qaza prayers to make up'),
          icon: Icons.history,
          accent: Brand.warning,
          child: Column(children: [
            Text(context.tr('Write how many are left. Press minus each time you pray one.'), style: Theme.of(context).textTheme.bodySmall),
            for (final p in fivePrayers)
              _Counter(label: prayerName(tr, p), value: log.qazaOf(p), onChanged: (v) => _change((l) => l.withQaza(p, v))),
          ]),
        ),
        SectionCard(
          title: context.tr('Fasting'),
          icon: Icons.nightlight_outlined,
          accent: Brand.purple,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (times != null)
              Row(children: [
                Expanded(child: _Fact(context.tr('Sehri ends'), fmt.time(times[Prayer.fajr]))),
                Expanded(child: _Fact(context.tr('Iftar'), fmt.time(times[Prayer.maghrib]))),
              ])
            else
              Text(context.tr('Choose your city in prayer settings first.')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: log.fasted(day),
              title: Text(_back == 0 ? context.tr('I am fasting today') : context.tr('I fasted on {date}', {'date': fmt.shortDate(day)})),
              onChanged: (v) => _change((l) => l.withFast(day, v)),
            ),
            if (hToday != null)
              Row(children: [
                Expanded(child: _Fact(context.tr('This Islamic month'), '$fastsMonth')),
                Expanded(child: _Fact(context.tr('This Islamic year'), '$fastsYear')),
              ]),
            _Counter(
              label: context.tr('Qaza fasts left'),
              value: log.qazaFasts,
              onChanged: (v) => _change((l) => l.withQazaFasts(v)),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Text(
            context.tr('This record is only for you and stays on your phone. For religious rulings ask a scholar you trust.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ]),
    );
  }
}

class _Big extends StatelessWidget {
  const _Big(this.value, this.label);
  final String value, label;
  @override
  Widget build(BuildContext context) => Column(children: [
        Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
      ]);
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      ]);
}

class _Counter extends StatelessWidget {
  const _Counter({required this.label, required this.value, required this.onChanged});
  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  Future<void> _type(BuildContext context) async {
    final c = TextEditingController(text: value == 0 ? '' : '$value');
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(label),
        content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text(d.tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: Text(d.tr('Save'))),
        ],
      ),
    );
    if (v == null) return;
    final n = v.isEmpty ? 0 : readInt(v);
    if (n != null && n >= 0) onChanged(n);
  }

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(label)),
        IconButton(
            tooltip: context.tr('One less'),
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: value == 0 ? null : () => onChanged(value - 1)),
        InkWell(
          onTap: () => _type(context),
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 40),
            child: Center(
                widthFactor: 1, child: Text('$value', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          ),
        ),
        IconButton(tooltip: context.tr('One more'), icon: const Icon(Icons.add_circle_outline), onPressed: () => onChanged(value + 1)),
      ]);
}

/// Five small circles for today, used on the home card.
class TodayPrayerDots extends ConsumerWidget {
  const TodayPrayerDots({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final log = ref.watch(prayerLogProvider).value ?? const PrayerLog();
    final today = ref.watch(todayProvider);
    String tr(String t) => context.tr(t);
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      for (final p in fivePrayers)
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              final m = log.markOf(today, p);
              ref.read(prayerLogProvider.notifier).change((l) => l.withMark(today, p, m == null ? PrayerMark.onTime : null));
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                Icon(_markLook(log.markOf(today, p)).$1, color: _markLook(log.markOf(today, p)).$2, size: 26),
                Text(prayerName(tr, p), maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall),
              ]),
            ),
          ),
        ),
    ]);
  }
}

/// Used by the weekly summary.
int prayersThisWeek(PrayerLog log, DateTime weekStart) =>
    log.prayedBetween(weekStart, DateTime(weekStart.year, weekStart.month, weekStart.day + 7));

/// True when the person has recorded anything at all.
bool prayerLogUsed(PrayerLog log) => log.days.isNotEmpty || log.fasts.isNotEmpty;

/// Fasts recorded in the seven days from [weekStart].
int fastsThisWeek(PrayerLog log, DateTime weekStart) => [
      for (var i = 0; i < 7; i++)
        if (log.fasts.contains(Dates.ymd(DateTime(weekStart.year, weekStart.month, weekStart.day + i)))) 1,
    ].length;
