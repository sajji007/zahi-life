import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app/providers.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../services/geofence_service.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import 'geofence_policy.dart';
import '../../core/digits.dart';

const placeKindNames = {
  'home': 'Home',
  'office': 'Office',
  'school': 'School',
  'market': 'Market',
  'hospital': 'Hospital',
  'pharmacy': 'Pharmacy',
  'custom': 'Other place',
};

const _weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Shows Google Play's required "prominent disclosure" before asking for
/// background location, then asks for the permission in two steps.
Future<bool> ensureBackgroundLocation(BuildContext context, WidgetRef ref) async {
  final s = ref.read(settingsProvider);
  if (!s.backgroundLocationDisclosureAccepted) {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.location_on_outlined),
        title: Text(c.tr('Location for place reminders')),
        content: SingleChildScrollView(
          child: Text(c.tr(
              'Zahi Life collects location data to enable location reminders, such as "remind me to buy milk when I reach the market", '
              'even when the app is closed or not in use.\n\n'
              'Your phone checks only whether you entered or left the places you saved. Zahi Life does not keep a history of where '
              'you go, does not upload your location and does not share it with anyone or use it for ads.\n\n'
              'You can turn this off at any time in your phone settings.')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('No thanks'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.tr('Continue'))),
        ],
      ),
    );
    if (ok != true) return false;
    await ref.read(settingsProvider.notifier).update((x) => x.copyWith(backgroundLocationDisclosureAccepted: true));
  }
  var fg = await Permission.locationWhenInUse.status;
  if (!fg.isGranted) fg = await Permission.locationWhenInUse.request();
  if (!fg.isGranted) return false;
  var bg = await Permission.locationAlways.status;
  if (!bg.isGranted) {
    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(c.tr('One more step')),
          content: Text(c.tr('On the next screen choose "Allow all the time" so reminders work when Zahi Life is closed.')),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('OK')))],
        ),
      );
    }
    bg = await Permission.locationAlways.request();
  }
  return bg.isGranted;
}

class PlacesScreen extends ConsumerStatefulWidget {
  const PlacesScreen({super.key});
  @override
  ConsumerState<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends ConsumerState<PlacesScreen> with WidgetsBindingObserver {
  bool? _supported;
  LocationAccess _access = LocationAccess.unknown;
  String? _lastSync;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final g = ref.read(geofenceServiceProvider);
    final sup = await g.isSupported();
    final acc = await g.access();
    await g.importEvents();
    if (mounted) {
      setState(() {
        _supported = sup;
        _access = acc;
      });
    }
  }

  Future<void> _sync() async {
    final r = await ref.read(geofenceServiceProvider).syncWithOs();
    if (mounted) setState(() => _lastSync = r);
    await _check();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(placesRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: ZAppBar(
          title: Text(context.tr('Location reminders')),
          bottom: TabBar(tabs: [Tab(text: context.tr('Reminders')), Tab(text: context.tr('Places')), Tab(text: context.tr('History'))]),
        ),
        floatingActionButton: Builder(
          builder: (c) => FloatingActionButton(
            tooltip: c.tr('Add'),
            onPressed: () async {
              // A reminder needs a place, so the first "+" asks for the place.
              final places = await repo.watchPlaces().first;
              if (!c.mounted) return;
              if (places.isEmpty || DefaultTabController.of(c).index == 1) {
                DefaultTabController.of(c).animateTo(1);
                await showFormSheet(c, (_) => const PlaceForm());
              } else {
                await showFormSheet(c, (_) => const GeofenceForm());
                await _sync();
              }
            },
            child: const Icon(Icons.add),
          ),
        ),
        body: Column(children: [
          if (_supported == false)
            _Banner(Icons.error_outline, context.tr('This phone does not have Google Play location services, so place reminders cannot run.'))
          else if (_supported == true && _access != LocationAccess.always)
            _Banner(
              Icons.location_disabled_outlined,
              context.tr('Place reminders need location "Allow all the time".'),
              action: TextButton(
                onPressed: () async {
                  if (await ensureBackgroundLocation(context, ref)) await _sync();
                  await _check();
                },
                child: Text(context.tr('Allow')),
              ),
            ),
          if (_lastSync != null && _lastSync!.startsWith('error'))
            _Banner(Icons.sync_problem, context.tr('Could not register reminders with the phone ({e}).', {'e': _lastSync})),
          Expanded(
            child: TabBarView(children: [
              StreamWidget<List<GeofenceRow>>(
                create: repo.watchGeofences,
                builder: (c, fences) => fences.isEmpty
                    ? EmptyState(icon: Icons.place_outlined, text: c.tr('No location reminders yet. Save a place first, then add a reminder.'))
                    : ListView(padding: const EdgeInsets.only(bottom: 88), children: [
                        for (final g in fences)
                          ListTile(
                            leading: Icon(g.transition == 'exit' ? Icons.logout : Icons.login),
                            title: Text(g.title),
                            subtitle: Text([
                              g.transition == 'exit' ? c.tr('When I leave') : g.transition == 'dwell' ? c.tr('After I stay a while') : c.tr('When I arrive'),
                              if (g.windowStartMin != null) '${fmt.minutes(g.windowStartMin!)}–${g.windowEndMin == null ? '' : fmt.minutes(g.windowEndMin!)}',
                              if (g.oneTime) c.tr('once'),
                            ].join(' · ')),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              Switch(
                                value: g.active,
                                onChanged: (v) async {
                                  if (v && !await ensureBackgroundLocation(c, ref)) return;
                                  await repo.setGeofenceActive(g.id, v);
                                  await _sync();
                                },
                              ),
                              IconButton(
                                tooltip: c.tr('Delete'),
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () async {
                                  if (await confirmDialog(c, title: c.tr('Delete this location reminder?'), danger: true)) {
                                    await repo.deleteGeofence(g.id);
                                    await _sync();
                                  }
                                },
                              ),
                            ]),
                          ),
                      ]),
              ),
              StreamWidget<List<SavedPlaceRow>>(
                create: repo.watchPlaces,
                builder: (c, places) => places.isEmpty
                    ? EmptyState(icon: Icons.home_work_outlined, text: c.tr('Save places like home, office or market.'))
                    : ListView(padding: const EdgeInsets.only(bottom: 88), children: [
                        for (final p in places)
                          ListTile(
                            leading: const Icon(Icons.place),
                            title: Text(p.name),
                            subtitle: Text('${c.tr(placeKindNames[p.kind] ?? p.kind)} · ${p.radiusM} m'),
                            onTap: () => showFormSheet(c, (_) => PlaceForm(existing: p)),
                          ),
                      ]),
              ),
              StreamWidget<List<GeofenceEventRow>>(
                create: repo.watchEvents,
                builder: (c, events) => events.isEmpty
                    ? EmptyState(icon: Icons.history, text: c.tr('Location reminder alerts will be listed here.'))
                    : ListView(children: [
                        for (final e in events)
                          ListTile(
                            leading: Icon(e.delivered ? Icons.notifications_active_outlined : Icons.notifications_off_outlined),
                            title: Text(fmt.dateTime(e.occurredAt)),
                            subtitle: Text(e.delivered ? c.tr('Alert shown') : c.tr('Skipped: {r}', {'r': c.tr(_reason(e.reason))})),
                          ),
                      ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  static String _reason(String? r) => switch (r) {
        'day_not_selected' => 'not a selected day',
        'outside_time_window' => 'outside the time window',
        'duplicate' => 'duplicate alert',
        'cooldown' => 'too soon after the last alert',
        'already_triggered' => 'one-time reminder already shown',
        _ => r ?? '',
      };
}

class _Banner extends StatelessWidget {
  const _Banner(this.icon, this.text, {this.action});
  final IconData icon;
  final String text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Material(
        color: Theme.of(context).colorScheme.secondaryContainer,
        child: ListTile(leading: Icon(icon), title: Text(text), trailing: action),
      );
}

class PlaceForm extends ConsumerStatefulWidget {
  const PlaceForm({super.key, this.existing});
  final SavedPlaceRow? existing;
  @override
  ConsumerState<PlaceForm> createState() => _PlaceFormState();
}

class _PlaceFormState extends ConsumerState<PlaceForm> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _lat = TextEditingController(text: widget.existing?.latitude.toStringAsFixed(6) ?? '');
  late final _lng = TextEditingController(text: widget.existing?.longitude.toStringAsFixed(6) ?? '');
  late String _kind = widget.existing?.kind ?? 'home';
  late int _radius = widget.existing?.radiusM ?? 200;
  bool _locating = false;

  Future<void> _useCurrent() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) showSnack(context, context.tr('Turn on location on your phone first.'));
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) showSnack(context, context.tr('Location permission was not given. You can type the coordinates instead.'));
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
      _lat.text = pos.latitude.toStringAsFixed(6);
      _lng.text = pos.longitude.toStringAsFixed(6);
    } catch (_) {
      if (mounted) showSnack(context, context.tr('Could not get your location. Try again outdoors or type the coordinates.'));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _save() async {
    final lat = readDouble(_lat.text), lng = readDouble(_lng.text);
    if (_name.text.trim().isEmpty || lat == null || lng == null) {
      showSnack(context, context.tr('Name and location are needed.'));
      return;
    }
    final repo = ref.read(placesRepoProvider);
    try {
      if (widget.existing == null) {
        await repo.addPlace(name: _name.text, kind: _kind, lat: lat, lng: lng, radius: _radius);
      } else {
        await repo.updatePlace(widget.existing!.copyWith(name: _name.text.trim(), kind: _kind, latitude: lat, longitude: lng, radiusM: _radius));
        await ref.read(geofenceServiceProvider).syncWithOs();
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.existing == null ? context.tr('Save a place') : context.tr('Edit place'), style: Theme.of(context).textTheme.titleLarge),
        TextField(controller: _name, decoration: InputDecoration(labelText: context.tr('Name'))),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _kind,
          decoration: InputDecoration(labelText: context.tr('Type')),
          items: [for (final e in placeKindNames.entries) DropdownMenuItem(value: e.key, child: Text(context.tr(e.value)))],
          onChanged: (v) => setState(() => _kind = v ?? _kind),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _locating ? null : _useCurrent,
          icon: _locating ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location),
          label: Text(context.tr('Use where I am now')),
        ),
        Row(children: [
          Expanded(child: TextField(controller: _lat, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: InputDecoration(labelText: context.tr('Latitude')))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: _lng, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: InputDecoration(labelText: context.tr('Longitude')))),
        ]),
        const SizedBox(height: 12),
        Text(context.tr('Area size'), style: Theme.of(context).textTheme.titleSmall),
        Wrap(spacing: 6, children: [
          for (final r in GeofencePolicy.supportedRadii) ChoiceChip(label: Text('$r m'), selected: _radius == r, onSelected: (_) => setState(() => _radius = r)),
        ]),
        Text(context.tr('A bigger area triggers more reliably but less exactly.'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 16),
        Row(children: [
          if (widget.existing != null)
            TextButton(
              onPressed: () async {
                if (await confirmDialog(context, title: context.tr('Delete this place?'), body: context.tr('Its location reminders are deleted too.'), danger: true)) {
                  await ref.read(placesRepoProvider).deletePlace(widget.existing!.id);
                  await ref.read(geofenceServiceProvider).syncWithOs();
                  if (context.mounted) Navigator.pop(context);
                }
              },
              child: Text(context.tr('Delete')),
            ),
          const Spacer(),
          FilledButton(onPressed: _save, child: Text(context.tr('Save'))),
        ]),
      ]);
}

class GeofenceForm extends ConsumerStatefulWidget {
  const GeofenceForm({super.key});
  @override
  ConsumerState<GeofenceForm> createState() => _GeofenceFormState();
}

class _GeofenceFormState extends ConsumerState<GeofenceForm> {
  final _title = TextEditingController();
  final _message = TextEditingController();
  String? _placeId;
  String _transition = 'enter';
  int _days = 127;
  int? _start, _end;
  bool _oneTime = false;
  int _cooldown = 30;

  Future<int?> _pickTime(int? initial) async {
    final t = await showTimePicker(
      context: context,
      initialTime: initial == null ? const TimeOfDay(hour: 9, minute: 0) : TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
    );
    return t == null ? null : t.hour * 60 + t.minute;
  }

  Future<void> _save() async {
    if (_placeId == null || _title.text.trim().isEmpty) {
      showSnack(context, context.tr('Choose a place and write what to remind.'));
      return;
    }
    if (!await ensureBackgroundLocation(context, ref)) {
      if (mounted) showSnack(context, context.tr('Saved as off. Allow location all the time to turn it on.'));
    }
    final granted = await Permission.locationAlways.isGranted;
    try {
      final repo = ref.read(placesRepoProvider);
      final id = await repo.addGeofence(
        placeId: _placeId!,
        title: _title.text,
        message: _message.text.trim().isEmpty ? null : _message.text.trim(),
        transition: _transition,
        windowStartMin: _start,
        windowEndMin: _end,
        daysMask: _days,
        oneTime: _oneTime,
        cooldownMinutes: _cooldown,
      );
      if (!granted) await repo.setGeofenceActive(id, false);
      await ref.read(notificationServiceProvider).requestPermission();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('New location reminder'), style: Theme.of(context).textTheme.titleLarge),
      StreamWidget<List<SavedPlaceRow>>(
        create: ref.read(placesRepoProvider).watchPlaces,
        builder: (c, places) => places.isEmpty
            ? Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(c.tr('Save a place first on the Places tab.')))
            : DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _placeId,
                decoration: InputDecoration(labelText: c.tr('Place')),
                items: [for (final p in places) DropdownMenuItem(value: p.id, child: Text(p.name))],
                onChanged: (v) => setState(() => _placeId = v),
              ),
      ),
      TextField(controller: _title, decoration: InputDecoration(labelText: context.tr('Remind me to'))),
      TextField(controller: _message, decoration: InputDecoration(labelText: context.tr('Extra note (optional)'))),
      const SizedBox(height: 8),
      SegmentedButton<String>(
        segments: [
          ButtonSegment(value: 'enter', label: Text(context.tr('Arrive'))),
          ButtonSegment(value: 'exit', label: Text(context.tr('Leave'))),
          ButtonSegment(value: 'dwell', label: Text(context.tr('Stay'))),
        ],
        selected: {_transition},
        onSelectionChanged: (s) => setState(() => _transition = s.first),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 4, children: [
        for (var i = 0; i < 7; i++)
          FilterChip(
            label: Text(context.tr(_weekdayShort[i])),
            selected: _days & (1 << i) != 0,
            onSelected: (v) {
              final next = v ? _days | (1 << i) : _days & ~(1 << i);
              if (next != 0) setState(() => _days = next);
            },
          ),
      ]),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.schedule),
        title: Text(_start == null ? context.tr('Any time of day') : '${fmt.minutes(_start!)} – ${_end == null ? '…' : fmt.minutes(_end!)}'),
        trailing: _start == null
            ? null
            : IconButton(tooltip: context.tr('Clear'), icon: const Icon(Icons.clear), onPressed: () => setState(() => _start = _end = null)),
        onTap: () async {
          final s = await _pickTime(_start);
          if (s == null || !mounted) return;
          final e = await _pickTime(_end ?? (s + 120) % 1440);
          setState(() {
            _start = s;
            _end = e;
          });
        },
      ),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(context.tr('Only once')), value: _oneTime, onChanged: (v) => setState(() => _oneTime = v)),
      DropdownButtonFormField<int>(
        isExpanded: true,
        initialValue: _cooldown,
        decoration: InputDecoration(labelText: context.tr('Wait before reminding again')),
        items: [
          for (final m in [15, 30, 60, 180, 720]) DropdownMenuItem(value: m, child: Text(context.tr('{n} minutes', {'n': m}))),
        ],
        onChanged: (v) => setState(() => _cooldown = v ?? _cooldown),
      ),
      const SizedBox(height: 8),
      Text(context.tr('Your phone decides exactly when it notices you arrived or left, so alerts can be a few minutes late.'),
          style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 16),
      Align(alignment: AlignmentDirectional.centerEnd, child: FilledButton(onPressed: _save, child: Text(context.tr('Save')))),
    ]);
  }
}

