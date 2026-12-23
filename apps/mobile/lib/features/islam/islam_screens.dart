import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../localization/l10n.dart';
import '../../shared/clock.dart';
import '../../shared/depth.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import 'islam_settings.dart';
import 'prayer_log_screen.dart' show TodayPrayerDots;
import 'prayer_times.dart';

const _green = Color(0xFF0F766E);
const _gold = Color(0xFFD97706);

String hijriMonthName(String Function(String) tr, int m) => switch (m) {
      1 => tr('Muharram'),
      2 => tr('Safar'),
      3 => tr('Rabi al-Awwal'),
      4 => tr('Rabi al-Thani'),
      5 => tr('Jumada al-Ula'),
      6 => tr('Jumada al-Akhirah'),
      7 => tr('Rajab'),
      8 => tr('Shaban'),
      9 => tr('Ramadan'),
      10 => tr('Shawwal'),
      11 => tr('Dhul Qadah'),
      _ => tr('Dhul Hijjah'),
    };

/// Hijri date for [d], moved by the user's adjustment for the local moon
/// sighting. Returns null if the date is outside the table the package has.
(int day, int month, int year)? hijriFor(DateTime d, int adjust) {
  try {
    final h = HijriCalendar.fromDate(d.add(Duration(days: adjust)));
    return (h.hDay, h.hMonth, h.hYear);
  } catch (_) {
    return null;
  }
}

String _countdown(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60;
  return h > 0 ? '${h}h ${m}m' : '${m}m';
}

class IslamScreen extends ConsumerStatefulWidget {
  const IslamScreen({super.key});
  @override
  ConsumerState<IslamScreen> createState() => _IslamScreenState();
}

class _IslamScreenState extends ConsumerState<IslamScreen> {
  Timer? _tick;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => setState(() => _now = DateTime.now()));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(islamSettingsProvider);
    return Scaffold(
      appBar: ZAppBar(
        title: Text(context.tr('Prayer & Islam')),
        actions: [
          IconButton(
            tooltip: context.tr('Prayer settings'),
            icon: const Icon(Icons.tune),
            onPressed: () => showModalBottomSheet<void>(
              useRootNavigator: true,
              context: context,
              isScrollControlled: true,
              showDragHandle: true,
              builder: (_) => const PrayerSettingsSheet(),
            ),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: Text(context.tr('Could not load. Please try again.'))),
        data: (s) => s.hasLocation ? _body(context, s) : const _ChooseLocation(),
      ),
    );
  }

  Widget _body(BuildContext context, IslamSettings s) {
    final fmt = ref.watch(fmtProvider);
    final flags = ref.watch(flagsProvider).value;
    final calc = s.calculator!;
    final today = calc.forDate(_now);
    var next = today.nextAfter(_now);
    if (next == null) {
      final t = calc.forDate(_now.add(const Duration(days: 1)));
      next = (Prayer.fajr, t[Prayer.fajr]);
    }
    String tr(String t) => context.tr(t);
    final h = hijriFor(_now, s.hijriAdjust);
    final hijriText = h == null ? '' : '${h.$1} ${hijriMonthName(tr, h.$2)} ${h.$3}';

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Raised3D(
            colors: const [Color(0xFF0D9488), _green, Color(0xFF134E4A)],
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(hijriText, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              Text('${fmt.weekdayDate(_now)} · ${s.place ?? context.tr('My location')}',
                  style: const TextStyle(fontSize: 13, color: Color(0xDDFFFFFF))),
              const SizedBox(height: 14),
              Text(context.tr('Next prayer'), style: const TextStyle(fontSize: 13, color: Color(0xDDFFFFFF))),
              Row(children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(prayerName(tr, next.$1), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                      const SizedBox(width: 10),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(fmt.time(next.$2), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(20)),
                  child: Text(context.tr('in {time}', {'time': _countdown(next.$2.difference(_now))}),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ]),
            ]),
          ),
        ),
        if (h != null && h.$2 == 9)
          SectionCard(
            title: context.tr('Ramadan'),
            icon: Icons.nightlight_outlined,
            accent: const Color(0xFF7C3AED),
            onTap: (flags?.prayerLog ?? true) ? () => context.push('/more/islam/log') : null,
            child: Row(children: [
              Expanded(child: Text('${context.tr('Sehri ends')}: ${fmt.time(today[Prayer.fajr])}')),
              Expanded(child: Text('${context.tr('Iftar')}: ${fmt.time(today[Prayer.maghrib])}')),
            ]),
          ),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.92,
          children: [
            if (flags?.prayerLog ?? true)
              Tile3D(
                  icon: Icons.fact_check_outlined,
                  label: context.tr('Prayer record'),
                  color: const Color(0xFF2563EB),
                  onTap: () => context.push('/more/islam/log')),
            if (flags?.duas ?? true)
              Tile3D(
                  icon: Icons.volunteer_activism_outlined,
                  label: context.tr('Duas'),
                  color: const Color(0xFFDB2777),
                  onTap: () => context.push('/more/islam/duas')),
            Tile3D(icon: Icons.explore, label: context.tr('Qibla'), color: _green, onTap: () => context.push('/more/islam/qibla')),
            Tile3D(icon: Icons.touch_app, label: context.tr('Tasbeeh'), color: _gold, onTap: () => context.push('/more/islam/tasbeeh')),
            // Shown only when the admin turns the Quran section on.
            if (flags?.quran ?? false)
              Tile3D(
                  icon: Icons.menu_book, label: context.tr('Quran'), color: const Color(0xFF7C3AED), onTap: () => context.push('/more/islam/quran')),
          ],
        ),
        SectionCard(
          title: context.tr('Today\'s prayer times'),
          icon: Icons.mosque_outlined,
          accent: _green,
          child: Column(children: [
            for (final p in Prayer.values)
              _PrayerRow(
                name: prayerName(tr, p),
                time: fmt.time(today[p]),
                isNext: p == next.$1 && today[p] == next.$2,
                passed: today[p].isBefore(_now),
                alert: p == Prayer.sunrise ? null : s.alerts.contains(p),
                onAlert: (on) => _toggleAlert(p, on),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Text(
            context.tr('Times are calculated on the phone for your place. Check with your local mosque; you can shift the Hijri date in prayer settings.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Future<void> _toggleAlert(Prayer p, bool on) async {
    if (on) await ref.read(notificationServiceProvider).requestPermission();
    await ref.read(islamSettingsProvider.notifier).change((s) {
      final a = {...s.alerts};
      on ? a.add(p) : a.remove(p);
      return s.copyWith(alerts: a);
    });
    if (mounted) {
      showSnack(context, on ? context.tr('Azaan reminder on.') : context.tr('Azaan reminder off.'));
    }
  }
}

class _PrayerRow extends StatelessWidget {
  const _PrayerRow({required this.name, required this.time, required this.isNext, required this.passed, required this.alert, required this.onAlert});
  final String name, time;
  final bool isNext, passed;
  final bool? alert;
  final ValueChanged<bool> onAlert;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final style = t.textTheme.titleMedium?.copyWith(
      fontWeight: isNext ? FontWeight.w800 : FontWeight.w500,
      color: isNext ? _green : (passed ? t.colorScheme.outline : null),
    );
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: isNext ? BoxDecoration(color: _green.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)) : null,
      child: Row(children: [
        Expanded(child: Text(name, style: style)),
        Text(time, style: style),
        const SizedBox(width: 4),
        if (alert == null)
          const SizedBox(width: 48)
        else
          IconButton(
            tooltip: context.tr('Azaan reminder'),
            icon: Icon(alert! ? Icons.notifications_active : Icons.notifications_off_outlined, color: alert! ? _gold : t.colorScheme.outline),
            onPressed: () => onAlert(!alert!),
          ),
      ]),
    );
  }
}

/// Shown until the user picks a city or allows location once.
class _ChooseLocation extends ConsumerWidget {
  const _ChooseLocation();
  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView(children: [
        const SizedBox(height: 24),
        Center(child: Bubble3D(icon: Icons.mosque, color: _green, size: 84)),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text(context.tr('Choose your city to see prayer times. Nothing leaves your phone.'),
              textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
        ),
        const _LocationPicker(),
      ]);
}

class _LocationPicker extends ConsumerStatefulWidget {
  const _LocationPicker();
  @override
  ConsumerState<_LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends ConsumerState<_LocationPicker> {
  bool _busy = false;

  Future<void> _gps() async {
    setState(() => _busy = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) showSnack(context, context.tr('Turn on location on your phone first.'));
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) showSnack(context, context.tr('Location permission was not given. Choose your city instead.'));
        return;
      }
      // One reading only; it is kept on the phone and never tracked.
      final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 20)));
      await ref.read(islamSettingsProvider.notifier).change((s) =>
          IslamSettings.fromJson({...s.toJson(), 'place': null, 'lat': pos.latitude, 'lng': pos.longitude}));
    } catch (_) {
      if (mounted) showSnack(context, context.tr('Could not get your location. Choose your city instead.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _city(City c) => ref.read(islamSettingsProvider.notifier).change((s) => s.copyWith(place: c.name, lat: c.lat, lng: c.lng));

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(islamSettingsProvider).value;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: FilledButton.icon(
          onPressed: _busy ? null : _gps,
          icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location),
          label: Text(context.tr('Use my location once')),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(context.tr('Or choose a city'), style: Theme.of(context).textTheme.titleSmall),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(spacing: 8, runSpacing: 4, children: [
          for (final c in pakistanCities)
            ChoiceChip(
              label: Text(c.name),
              selected: current?.place == c.name,
              onSelected: (_) => _city(c),
            ),
        ]),
      ),
    ]);
  }
}

class PrayerSettingsSheet extends ConsumerWidget {
  const PrayerSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(islamSettingsProvider).value ?? const IslamSettings();
    final n = ref.read(islamSettingsProvider.notifier);
    String methodName(CalcMethod m) => switch (m) {
          CalcMethod.karachi => context.tr('University of Islamic Sciences, Karachi'),
          CalcMethod.mwl => context.tr('Muslim World League'),
          CalcMethod.isna => context.tr('North America (ISNA)'),
          CalcMethod.egypt => context.tr('Egyptian authority'),
          CalcMethod.ummAlQura => context.tr('Umm al-Qura, Makkah'),
        };
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      builder: (c, scroll) => ListView(controller: scroll, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(context.tr('Prayer settings'), style: Theme.of(context).textTheme.titleLarge),
        ),
        const _LocationPicker(),
        const Divider(height: 32),
        ListTile(
          title: Text(context.tr('Calculation method')),
          subtitle: DropdownButton<CalcMethod>(
            isExpanded: true,
            value: s.method,
            items: [for (final m in CalcMethod.values) DropdownMenuItem(value: m, child: Text(methodName(m)))],
            onChanged: (m) => m == null ? null : n.change((x) => x.copyWith(method: m)),
          ),
        ),
        ListTile(
          title: Text(context.tr('Asr time')),
          subtitle: SegmentedButton<AsrSchool>(
            segments: [
              ButtonSegment(value: AsrSchool.hanafi, label: Text(context.tr('Hanafi'))),
              ButtonSegment(value: AsrSchool.shafi, label: Text(context.tr('Shafi, Maliki, Hanbali'))),
            ],
            selected: {s.school},
            onSelectionChanged: (v) => n.change((x) => x.copyWith(school: v.first)),
          ),
        ),
        ListTile(
          title: Text(context.tr('Hijri date adjustment')),
          subtitle: Text(context.tr('Move the Hijri date by a day if your local moon sighting differs.')),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
                onPressed: s.hijriAdjust <= -2 ? null : () => n.change((x) => x.copyWith(hijriAdjust: x.hijriAdjust - 1), resyncAlerts: false),
                icon: const Icon(Icons.remove)),
            Text('${s.hijriAdjust > 0 ? '+' : ''}${s.hijriAdjust}'),
            IconButton(
                onPressed: s.hijriAdjust >= 2 ? null : () => n.change((x) => x.copyWith(hijriAdjust: x.hijriAdjust + 1), resyncAlerts: false),
                icon: const Icon(Icons.add)),
          ]),
        ),
        const SizedBox(height: 24),
      ]),
    );
  }
}

/// Compass pointing at the Kaaba. Uses the phone's magnetometer and
/// accelerometer only while this screen is open.
class QiblaScreen extends ConsumerStatefulWidget {
  const QiblaScreen({super.key});
  @override
  ConsumerState<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends ConsumerState<QiblaScreen> {
  StreamSubscription<AccelerometerEvent>? _acc;
  StreamSubscription<MagnetometerEvent>? _mag;
  List<double>? _g, _m;
  double? _heading;
  bool _noSensor = false;

  @override
  void initState() {
    super.initState();
    _acc = accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen((e) {
      _g = _lowPass([e.x, e.y, e.z], _g);
      _update();
    }, onError: (_) => setState(() => _noSensor = true));
    _mag = magnetometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen((e) {
      _m = _lowPass([e.x, e.y, e.z], _m);
      _update();
    }, onError: (_) => setState(() => _noSensor = true));
  }

  static List<double> _lowPass(List<double> v, List<double>? prev) =>
      prev == null ? v : [for (var i = 0; i < 3; i++) prev[i] + 0.15 * (v[i] - prev[i])];

  void _update() {
    final h = compassHeading(_g, _m);
    if (h != null && mounted) setState(() => _heading = h);
  }

  @override
  void dispose() {
    _acc?.cancel();
    _mag?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(islamSettingsProvider).value;
    final qibla = s?.hasLocation == true ? qiblaBearing(s!.lat!, s.lng!) : null;
    final heading = _heading;
    final turn = qibla == null || heading == null ? null : ((qibla - heading + 540) % 360) - 180;
    final aligned = turn != null && turn.abs() < 4;
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Qibla'))),
      body: qibla == null
          ? EmptyState(icon: Icons.explore_off, text: context.tr('Choose your city in prayer settings first.'))
          : ListView(padding: const EdgeInsets.all(20), children: [
              Text(context.tr('Qibla is {deg}° from north.', {'deg': qibla.round()}),
                  textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 24),
              AspectRatio(
                aspectRatio: 1,
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [
                      Depth.lighten(aligned ? _green : Brand.indigo, 0.85),
                      Depth.lighten(aligned ? _green : Brand.indigo, 0.55),
                    ]),
                    boxShadow: Depth.shadow(aligned ? _green : Brand.indigo),
                  ),
                  child: heading == null
                      ? Center(child: Text(_noSensor ? context.tr('This phone has no compass sensor.') : context.tr('Hold the phone flat…'), textAlign: TextAlign.center))
                      : Transform.rotate(
                          angle: (qibla - heading) * math.pi / 180,
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(Icons.navigation, size: 120, color: aligned ? _green : _gold),
                            const Icon(Icons.mosque, size: 36, color: _green),
                          ]),
                        ),
                ),
              ),
              const SizedBox(height: 20),
              if (turn != null)
                Text(
                  aligned
                      ? context.tr('You are facing the Qibla.')
                      : turn > 0
                          ? context.tr('Turn right {deg}°', {'deg': turn.round()})
                          : context.tr('Turn left {deg}°', {'deg': (-turn).round()}),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: aligned ? _green : null),
                ),
              const SizedBox(height: 12),
              Text(
                context.tr('Keep the phone flat and away from metal and magnets. If the arrow jumps, move the phone in a figure 8 a few times.'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ]),
    );
  }
}

/// Compass heading in degrees from magnetic north (0..360), from gravity and
/// magnetic field readings in phone axes. Same maths as Android's
/// SensorManager.getRotationMatrix + getOrientation. Null if the readings
/// cannot give a direction (free fall, or field parallel to gravity).
double? compassHeading(List<double>? g, List<double>? m) {
  if (g == null || m == null) return null;
  var (ax, ay, az) = (g[0], g[1], g[2]);
  final (ex, ey, ez) = (m[0], m[1], m[2]);
  var hx = ey * az - ez * ay, hy = ez * ax - ex * az, hz = ex * ay - ey * ax;
  final normH = math.sqrt(hx * hx + hy * hy + hz * hz);
  final normA = math.sqrt(ax * ax + ay * ay + az * az);
  if (normH < 0.1 || normA < 0.1) return null;
  hx /= normH;
  hy /= normH;
  hz /= normH;
  ax /= normA;
  ay /= normA;
  az /= normA;
  final my = az * hx - ax * hz;
  final az_ = math.atan2(hy, my) * 180 / math.pi;
  return (az_ + 360) % 360;
}

class TasbeehScreen extends ConsumerStatefulWidget {
  const TasbeehScreen({super.key});
  @override
  ConsumerState<TasbeehScreen> createState() => _TasbeehScreenState();
}

class _TasbeehScreenState extends ConsumerState<TasbeehScreen> {
  int? _count;
  Timer? _save;

  /// Kept here because `ref` can no longer be used while the screen closes.
  late final IslamSettingsNotifier _settings;

  @override
  void initState() {
    super.initState();
    _settings = ref.read(islamSettingsProvider.notifier);
  }

  void _tap(IslamSettings s) {
    final c = (_count ?? s.tasbeehCount) + 1;
    setState(() => _count = c);
    if (c % s.tasbeehTarget == 0) {
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.selectionClick();
    }
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 800), _persist);
  }

  void _persist() {
    final c = _count;
    if (c == null) return;
    _settings.change((s) => s.copyWith(tasbeehCount: c), resyncAlerts: false);
  }

  @override
  void dispose() {
    _save?.cancel();
    _persist();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(islamSettingsProvider).value ?? const IslamSettings();
    final count = _count ?? s.tasbeehCount;
    final target = s.tasbeehTarget;
    final round = count ~/ target;
    final inRound = count % target;
    return Scaffold(
      appBar: ZAppBar(
        title: Text(context.tr('Tasbeeh')),
        actions: [
          PopupMenuButton<int>(
            tooltip: context.tr('Target'),
            icon: const Icon(Icons.flag_outlined),
            onSelected: (t) => ref.read(islamSettingsProvider.notifier).change((x) => x.copyWith(tasbeehTarget: t), resyncAlerts: false),
            itemBuilder: (_) => [for (final t in const [33, 99, 100, 1000]) PopupMenuItem(value: t, child: Text('$t'))],
          ),
          IconButton(
            tooltip: context.tr('Reset'),
            icon: const Icon(Icons.restart_alt),
            onPressed: () async {
              if (!await confirmDialog(context, title: context.tr('Reset the count to zero?'))) return;
              setState(() => _count = 0);
              _persist();
            },
          ),
        ],
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _tap(s),
        child: Column(children: [
          const SizedBox(height: 24),
          Text(context.tr('Round {n}', {'n': round + 1}), style: Theme.of(context).textTheme.titleMedium),
          Expanded(
            child: Center(
              child: Semantics(
                button: true,
                label: context.tr('Tap anywhere to count'),
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(center: Alignment(-0.3, -0.4), colors: [Color(0xFFFCD34D), _gold, Color(0xFF92400E)]),
                    boxShadow: Depth.shadow(_gold, strength: 1.4),
                  ),
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('$inRound', style: const TextStyle(fontSize: 72, fontWeight: FontWeight.w900, color: Color(0xFFFFFFFF))),
                      Text('/ $target', style: const TextStyle(fontSize: 18, color: Color(0xEEFFFFFF))),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          Text(context.tr('Total: {n}', {'n': count}), style: Theme.of(context).textTheme.titleLarge),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(context.tr('Tap anywhere to count'), style: Theme.of(context).textTheme.bodyMedium),
          ),
        ]),
      ),
    );
  }
}

/// Small dashboard card: the next prayer and how long until it.
class NextPrayerCard extends ConsumerWidget {
  const NextPrayerCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(islamSettingsProvider).value;
    final fmt = ref.watch(fmtProvider);
    String tr(String t) => context.tr(t);
    Widget body;
    if (s == null || !s.hasLocation) {
      body = Text(context.tr('Choose your city to see prayer times.'));
    } else {
      final now = ref.watch(clockProvider);
      final calc = s.calculator!;
      var next = calc.forDate(now).nextAfter(now);
      next ??= (Prayer.fajr, calc.forDate(now.add(const Duration(days: 1)))[Prayer.fajr]);
      final h = hijriFor(now, s.hijriAdjust);
      body = Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${prayerName(tr, next.$1)} · ${fmt.time(next.$2)}',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: _green)),
            Text(context.tr('in {time}', {'time': _countdown(next.$2.difference(now))})),
          ]),
        ),
        if (h != null) Text('${h.$1} ${hijriMonthName(tr, h.$2)}', style: Theme.of(context).textTheme.bodyMedium),
      ]);
    }
    return SectionCard(
      title: context.tr('Next prayer'),
      icon: Icons.mosque_outlined,
      accent: _green,
      onTap: () => context.push('/more/islam'),
      child: (ref.watch(flagsProvider).value?.prayerLog ?? true)
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [body, const SizedBox(height: 8), const TodayPrayerDots()])
          : body,
    );
  }
}
