import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/runtime_text.dart';
import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../core/recurrence.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/recurrence_picker.dart';
import '../../shared/widgets.dart';
import 'reminder_repository.dart';

const reminderKinds = <String, (String, IconData)>{
  'general': ('General', Icons.alarm),
  'medication': ('Medicine', Icons.medication_outlined),
  'bill': ('Bill', Icons.receipt_outlined),
  'appointment': ('Appointment', Icons.event_outlined),
  'habit': ('Habit', Icons.repeat),
  'document': ('Document expiry', Icons.description_outlined),
  'vehicle': ('Vehicle', Icons.directions_car_outlined),
  'home': ('Home', Icons.home_outlined),
  'task': ('Task', Icons.check_circle_outline),
};

const alertChoices = <int, String>{
  0: 'At the time',
  5: '5 minutes before',
  15: '15 minutes before',
  30: '30 minutes before',
  60: '1 hour before',
  1440: '1 day before',
  10080: '1 week before',
};

Future<void> _sync(WidgetRef ref) async {
  try {
    await ref.read(reminderSchedulerProvider).sync();
  } catch (_) {}
}

class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});
  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  String? _kind;

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(reminderRepoProvider);
    final f = ref.watch(fmtProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: ZAppBar(
          title: Text(context.tr('Reminders')),
          bottom: TabBar(tabs: [Tab(text: context.tr('Upcoming')), Tab(text: context.tr('History'))]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'rem_fab',
          onPressed: () => showReminderSheet(context, ref),
          icon: const Icon(Icons.add_alarm),
          label: Text(context.tr('Add reminder')),
        ),
        body: TabBarView(children: [
          Column(children: [
            const ReminderHealthCard(),
            SizedBox(
              height: 52,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(label: Text(context.tr('All')), selected: _kind == null, onSelected: (_) => setState(() => _kind = null)),
                ),
                for (final e in reminderKinds.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(label: Text(context.tr(e.value.$1)), selected: _kind == e.key, onSelected: (_) => setState(() => _kind = e.key)),
                  ),
              ]),
            ),
            Expanded(
              child: StreamWidget<List<ReminderRow>>(
                keys: [_kind],
                create: () => repo.watch(kind: _kind),
                builder: (context, list) => list.isEmpty
                    ? EmptyState(icon: Icons.alarm_off, text: context.tr('No reminders yet.'), actionLabel: context.tr('Add reminder'), onAction: () => showReminderSheet(context, ref))
                    : ListView(padding: const EdgeInsets.only(bottom: 96), children: [
                        for (final r in list)
                          ListTile(
                            leading: Icon(reminderKinds[r.kind]?.$2 ?? Icons.alarm, color: r.status == 'paused' ? Colors.grey : null),
                            title: Text(localizeTitle(r.title, context.tr)),
                            subtitle: Text([
                              if (r.status == 'paused') context.tr('Paused'),
                              if (r.nextOccurrenceAt != null)
                                f.relative(r.nextOccurrenceAt!, today: context.tr('Today'), tomorrow: context.tr('Tomorrow'), yesterday: context.tr('Yesterday')),
                              if (RecurrenceRule.decode(r.recurrence).repeats) '↻ ${describeRecurrence(RecurrenceRule.decode(r.recurrence), context.tr)}',
                            ].join(' · ')),
                            onTap: () => showReminderSheet(context, ref, existing: r),
                          ),
                      ]),
              ),
            ),
          ]),
          StreamWidget<List<ReminderOccurrenceRow>>(
            create: () => repo.watchHistory(limit: 200),
            builder: (context, list) => list.isEmpty
                ? EmptyState(icon: Icons.history, text: context.tr('Done, snoozed and missed reminders will show here.'))
                : FutureWidget<Map<String, String>>(
                    create: () async {
                      final tr = context.tr;
                      final ids = list.map((o) => o.reminderId).toSet();
                      final db = ref.read(databaseProvider);
                      final rows = await (db.select(db.reminders)..where((r) => r.id.isIn(ids))).get();
                      return {for (final r in rows) r.id: localizeTitle(r.title, tr)};
                    },
                    builder: (context, titles) => ListView(children: [
                      for (final o in list)
                        ListTile(
                          leading: Icon(switch (o.status) {
                            'done' || 'taken' || 'paid' => Icons.check_circle,
                            'missed' => Icons.error_outline,
                            'skipped' => Icons.skip_next,
                            _ => Icons.snooze,
                          }, color: o.status == 'missed' ? Brand.danger : (o.status == 'snoozed' ? null : Brand.green)),
                          title: Text(titles[o.reminderId] ?? '—'),
                          subtitle: Text('${context.tr(o.status[0].toUpperCase() + o.status.substring(1))} · ${f.dateTime(o.scheduledAt)}'),
                        ),
                    ]),
                  ),
          ),
        ]),
      ),
    );
  }
}

/// Explains why reminders might arrive late and links to the right settings.
class ReminderHealthCard extends ConsumerStatefulWidget {
  const ReminderHealthCard({super.key});
  @override
  ConsumerState<ReminderHealthCard> createState() => _ReminderHealthCardState();
}

class _ReminderHealthCardState extends ConsumerState<ReminderHealthCard> with WidgetsBindingObserver {
  bool? _exact;
  bool? _battery;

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
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final sys = ref.read(systemServiceProvider);
    final exact = await sys.canScheduleExactAlarms();
    final battery = await sys.isIgnoringBatteryOptimizations();
    await ref.read(notificationServiceProvider).refreshExactAlarmState();
    if (mounted) {
      setState(() {
        _exact = exact;
        _battery = battery;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sys = ref.read(systemServiceProvider);
    if (_exact != false && _battery != false) return const SizedBox.shrink();
    return SectionCard(
      icon: Icons.info_outline,
      title: context.tr('Reminders may arrive late'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_exact == false) ...[
          Text(context.tr('Exact timing is off for this app, so Android may delay reminders by a few minutes.')),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
                onPressed: () async {
                  await sys.openExactAlarmSettings();
                },
                child: Text(context.tr('Allow exact timing'))),
          ),
        ],
        if (_battery == false) ...[
          Text(context.tr('Battery saving can stop reminders on some phones. If reminders are missed, allow Zahi Life to run in the background.')),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(onPressed: sys.openBatterySettings, child: Text(context.tr('Battery settings'))),
          ),
        ],
      ]),
    );
  }
}

Future<void> showReminderSheet(BuildContext context, WidgetRef ref, {ReminderRow? existing, String kind = 'general', String? title}) =>
    showFormSheet(context, (c) => _ReminderForm(existing: existing, initialKind: kind, initialTitle: title));

class _ReminderForm extends ConsumerStatefulWidget {
  const _ReminderForm({this.existing, required this.initialKind, this.initialTitle});
  final ReminderRow? existing;
  final String initialKind;
  final String? initialTitle;
  @override
  ConsumerState<_ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends ConsumerState<_ReminderForm> {
  late final _title = TextEditingController(text: widget.existing?.title ?? widget.initialTitle ?? '');
  late final _notes = TextEditingController(text: widget.existing?.notes ?? '');
  late String _kind = widget.existing?.kind ?? widget.initialKind;
  late DateTime _when = widget.existing?.nextOccurrenceAt ?? widget.existing?.startAt ?? _defaultTime();
  late RecurrenceRule _rule = RecurrenceRule.decode(widget.existing?.recurrence);
  late Set<int> _alerts = widget.existing == null ? {0} : ReminderRepository.decodeOffsets(widget.existing!.alertOffsets).toSet();
  bool _busy = false;

  static DateTime _defaultTime() {
    final n = DateTime.now().add(const Duration(hours: 1));
    return DateTime(n.year, n.month, n.day, n.hour);
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      showSnack(context, context.tr('Please write what to remind you about.'));
      return;
    }
    if (!_rule.repeats && _when.isBefore(DateTime.now())) {
      showSnack(context, context.tr('Please pick a time in the future.'));
      return;
    }
    setState(() => _busy = true);
    final repo = ref.read(reminderRepoProvider);
    final notes = _notes.text.trim().isEmpty ? null : _notes.text.trim();
    try {
      await ref.read(notificationServiceProvider).requestPermission();
      if (widget.existing == null) {
        await repo.create(title: _title.text, notes: notes, startAt: _when, kind: _kind, recurrence: _rule, alertOffsets: _alerts.toList()..sort());
      } else {
        await repo.update(widget.existing!.copyWith(
          title: _title.text.trim(),
          notes: Value(notes),
          kind: _kind,
          startAt: _when,
          recurrence: Value(_rule.encode()),
          alertOffsets: jsonEncode(_alerts.toList()..sort()),
        ));
      }
      await _sync(ref);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = ref.watch(fmtProvider);
    final r = widget.existing;
    final repo = ref.read(reminderRepoProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(r == null ? context.tr('New reminder') : context.tr('Edit reminder'), style: Theme.of(context).textTheme.titleLarge)),
        if (r != null) ...[
          IconButton(
            tooltip: r.status == 'paused' ? context.tr('Resume') : context.tr('Pause'),
            icon: Icon(r.status == 'paused' ? Icons.play_arrow : Icons.pause),
            onPressed: () async {
              await repo.setStatus(r.id, r.status == 'paused' ? 'active' : 'paused');
              await _sync(ref);
              if (context.mounted) Navigator.pop(context);
            },
          ),
          IconButton(
            tooltip: context.tr('Delete'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              await repo.softDelete(r.id);
              await _sync(ref);
              if (context.mounted) {
                Navigator.pop(context);
                showSnack(context, context.tr('Reminder deleted'), actionLabel: context.tr('Undo'), onAction: () async {
                  await repo.restore(r.id);
                  await _sync(ref);
                });
              }
            },
          ),
        ],
      ]),
      const SizedBox(height: 12),
      TextField(controller: _title, autofocus: r == null, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: context.tr('Remind me to'))),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: _kind,
        decoration: InputDecoration(labelText: context.tr('Type')),
        items: [for (final e in reminderKinds.entries) DropdownMenuItem(value: e.key, child: Row(children: [Icon(e.value.$2, size: 20), const SizedBox(width: 8), Text(context.tr(e.value.$1))]))],
        onChanged: (v) => setState(() => _kind = v!),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.schedule),
        title: Text(f.dateTime(_when)),
        trailing: TextButton(
            onPressed: () async {
              final d = await pickDateTime(context, initial: _when);
              if (d != null) setState(() => _when = d);
            },
            child: Text(context.tr('Change'))),
      ),
      RecurrencePicker(value: _rule, anchor: _when, onChanged: (v) => setState(() => _rule = v)),
      const SizedBox(height: 12),
      Text(context.tr('Alerts'), style: Theme.of(context).textTheme.labelLarge),
      Wrap(spacing: 6, children: [
        for (final e in alertChoices.entries)
          FilterChip(
            label: Text(context.tr(e.value)),
            selected: _alerts.contains(e.key),
            onSelected: (sel) => setState(() {
              final next = {..._alerts};
              sel ? next.add(e.key) : next.remove(e.key);
              if (next.isNotEmpty) _alerts = next;
            }),
          ),
      ]),
      const SizedBox(height: 12),
      TextField(controller: _notes, maxLines: 3, minLines: 1, decoration: InputDecoration(labelText: context.tr('Notes (optional)'))),
      if (_kind == 'medication')
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(context.tr('Medicine reminders only remind you of times you set. Follow your doctor\'s advice.'),
              style: Theme.of(context).textTheme.bodySmall),
        ),
      const SizedBox(height: 16),
      FilledButton(onPressed: _busy ? null : _save, child: Text(context.tr('Save'))),
    ]);
  }
}
