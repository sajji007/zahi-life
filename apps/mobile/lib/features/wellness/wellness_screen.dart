import 'dart:convert';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/recurrence.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import 'step_sync.dart';
import '../../core/digits.dart';

const healthDisclaimer =
    'For personal tracking only. Zahi Life does not diagnose, treat or give medical advice. Talk to a doctor about your readings.';

class WellnessScreen extends ConsumerWidget {
  const WellnessScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: ZAppBar(
            title: Text(context.tr('Wellness')),
            bottom: TabBar(tabs: [Tab(text: context.tr('Today')), Tab(text: context.tr('Body')), Tab(text: context.tr('Medicines'))]),
          ),
          body: const TabBarView(children: [_TodayTab(), _BodyTab(), _MedicinesTab()]),
        ),
      );
}

Future<String?> _askNumber(BuildContext context, String title, {String? suffix, String? initial}) {
  final c = TextEditingController(text: initial ?? '');
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(suffixText: suffix),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: Text(d.tr('Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: Text(d.tr('Save'))),
      ],
    ),
  );
}

class _TodayTab extends ConsumerStatefulWidget {
  const _TodayTab();
  @override
  ConsumerState<_TodayTab> createState() => _TodayTabState();
}

class _TodayTabState extends ConsumerState<_TodayTab> {
  bool _sensor = false;

  @override
  void initState() {
    super.initState();
    _readSensor();
  }

  /// Shows the automatic step counter switch when the phone has a step
  /// sensor, and copies the latest counts when it is on.
  Future<void> _readSensor() async {
    final sys = ref.read(systemServiceProvider);
    if (!await sys.hasStepSensor()) return;
    if (mounted) setState(() => _sensor = true);
    await ref.read(stepSyncProvider)();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(wellnessRepoProvider);
    final s = ref.watch(settingsProvider);
    final fmt = ref.watch(fmtProvider);
    return ListView(padding: const EdgeInsets.all(16), children: [
      SectionCard(
        title: context.tr('Water'),
        icon: Icons.water_drop_outlined,
        child: StreamWidget<int>(
          create: repo.watchWaterToday,
          builder: (c, ml) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.tr('{ml} of {goal} ml', {'ml': ml, 'goal': s.waterGoalMl}), style: Theme.of(c).textTheme.titleMedium),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: s.waterGoalMl == 0 ? 0 : (ml / s.waterGoalMl).clamp(0, 1).toDouble()),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final a in [150, 250, 500])
                ActionChip(
                  label: Text('+$a ml'),
                  onPressed: () async {
                    final id = await repo.addWater(a);
                    if (c.mounted) showSnack(c, c.tr('Added {ml} ml', {'ml': a}), actionLabel: c.tr('Undo'), onAction: () => repo.deleteWater(id));
                  },
                ),
              ActionChip(
                label: Text(c.tr('Daily goal')),
                onPressed: () async {
                  final v = readInt(await _askNumber(c, c.tr('Daily water goal'), suffix: 'ml', initial: '${s.waterGoalMl}') ?? '');
                  if (v != null && v > 0 && v <= 10000) await ref.read(settingsProvider.notifier).update((x) => x.copyWith(waterGoalMl: v));
                },
              ),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      SectionCard(
        title: context.tr('Steps'),
        icon: Icons.directions_walk,
        child: StreamWidget<StepLogRow?>(
          create: () => repo.watchStepsFor(DateTime.now()),
          builder: (c, row) {
            final steps = row?.steps ?? 0;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.tr('{n} of {goal} steps', {'n': fmt.number(steps), 'goal': fmt.number(s.stepGoal)}), style: Theme.of(c).textTheme.titleMedium),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: s.stepGoal == 0 ? 0 : (steps / s.stepGoal).clamp(0, 1).toDouble()),
              if (row != null) Text(row.source == 'device' ? c.tr('From your phone\'s step counter') : c.tr('Entered by you'), style: Theme.of(c).textTheme.bodySmall),
              Wrap(spacing: 8, children: [
                TextButton(
                  onPressed: () async {
                    final v = readInt(await _askNumber(c, c.tr('Steps today'), initial: steps == 0 ? null : '$steps') ?? '');
                    if (v != null && v >= 0) await repo.setSteps(DateTime.now(), v);
                  },
                  child: Text(c.tr('Enter steps')),
                ),
              ]),
              if (_sensor && (ref.watch(flagsProvider).value?.stepCounter ?? true))
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: ref.watch(autoStepsProvider).value ?? false,
                  title: Text(c.tr('Count my steps automatically')),
                  subtitle: Text(c.tr('Uses the phone\'s step sensor. Steps stay on this phone.')),
                  onChanged: (v) async {
                    final ok = await setAutoSteps(ref, v);
                    if (!ok && c.mounted) {
                      showSnack(c, c.tr('Allow "Physical activity" for Zahi Life in the phone settings to count steps.'));
                    }
                    if (ok && v) await ref.read(stepSyncProvider)();
                  },
                ),
            ]);
          },
        ),
      ),
      const SizedBox(height: 12),
      SectionCard(
        title: context.tr('Sleep'),
        icon: Icons.bedtime_outlined,
        action: IconButton(tooltip: context.tr('Add sleep'), icon: const Icon(Icons.add), onPressed: () => _addSleep(context)),
        child: StreamWidget<List<SleepLogRow>>(
          create: () => repo.watchSleep(limit: 7),
          builder: (c, rows) => rows.isEmpty
              ? Text(c.tr('No sleep logged yet.'))
              : Column(children: [
                  for (final r in rows)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(c.tr('{h} h {m} min', {
                        'h': r.endAt.difference(r.startAt).inMinutes ~/ 60,
                        'm': r.endAt.difference(r.startAt).inMinutes % 60,
                      })),
                      subtitle: Text('${fmt.weekdayDate(r.startAt)} ${fmt.time(r.startAt)} – ${fmt.time(r.endAt)}'),
                      trailing: IconButton(tooltip: c.tr('Delete'), icon: const Icon(Icons.delete_outline), onPressed: () => repo.deleteSleep(r.id)),
                    ),
                ]),
        ),
      ),
    ]);
  }

  Future<void> _addSleep(BuildContext context) async {
    final now = DateTime.now();
    final start = await pickDateTime(context, initial: DateTime(now.year, now.month, now.day - 1, 23));
    if (start == null || !context.mounted) return;
    final end = await pickDateTime(context, initial: start.add(const Duration(hours: 7)), first: start);
    if (end == null || !context.mounted) return;
    try {
      await ref.read(wellnessRepoProvider).addSleep(start, end);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}

class _BodyTab extends ConsumerWidget {
  const _BodyTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(wellnessRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Padding(padding: const EdgeInsets.all(12), child: Text(context.tr(healthDisclaimer))),
      ),
      const SizedBox(height: 12),
      SectionCard(
        title: context.tr('Weight'),
        icon: Icons.monitor_weight_outlined,
        action: IconButton(
          tooltip: context.tr('Add weight'),
          icon: const Icon(Icons.add),
          onPressed: () async {
            final v = readDouble(await _askNumber(context, context.tr('Weight'), suffix: 'kg') ?? '');
            if (v == null) {
              if (context.mounted) showSnack(context, context.tr('Please check the numbers.'));
              return;
            }
            try {
              await repo.addWeight(v);
            } catch (e) {
              if (context.mounted) showError(context, e);
            }
          },
        ),
        child: StreamWidget<List<WeightLogRow>>(
          create: () => repo.watchWeights(limit: 30),
          builder: (c, rows) => rows.isEmpty
              ? Text(c.tr('No weight logged yet.'))
              : Column(children: [
                  if (rows.length > 1)
                    BarChart(
                      values: [for (final r in rows.reversed) (r.weightKg * 10).round()],
                      height: 100,
                      semanticsLabel: c.tr('Weight chart'),
                    ),
                  for (final r in rows.take(5))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${r.weightKg.toStringAsFixed(1)} kg'),
                      subtitle: Text(fmt.dateTime(r.loggedAt)),
                      trailing: IconButton(tooltip: c.tr('Delete'), icon: const Icon(Icons.delete_outline), onPressed: () => repo.deleteWeight(r.id)),
                    ),
                ]),
        ),
      ),
      const SizedBox(height: 12),
      SectionCard(
        title: context.tr('Blood pressure and sugar'),
        icon: Icons.monitor_heart_outlined,
        action: PopupMenuButton<String>(
          icon: const Icon(Icons.add),
          tooltip: context.tr('Add reading'),
          onSelected: (k) => showFormSheet(context, (_) => _ReadingForm(kind: k)),
          itemBuilder: (c) => [
            PopupMenuItem(value: 'blood_pressure', child: Text(c.tr('Blood pressure'))),
            PopupMenuItem(value: 'blood_glucose', child: Text(c.tr('Blood sugar'))),
          ],
        ),
        child: StreamWidget<List<WellnessRecordRow>>(
          create: () => repo.watchRecords(limit: 20),
          builder: (c, rows) => rows.isEmpty
              ? Text(c.tr('No readings yet.'))
              : Column(children: [
                  for (final r in rows)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(r.kind == 'blood_pressure' ? Icons.favorite_border : Icons.bloodtype_outlined),
                      title: Text(r.kind == 'blood_pressure'
                          ? '${r.systolic}/${r.diastolic} mmHg${r.pulse == null ? '' : ' · ${r.pulse} bpm'}'
                          : '${r.glucoseMgdl?.toStringAsFixed(0)} mg/dL${r.context == null ? '' : ' · ${c.tr(r.context!)}'}'),
                      subtitle: Text(fmt.dateTime(r.recordedAt)),
                      trailing: IconButton(tooltip: c.tr('Delete'), icon: const Icon(Icons.delete_outline), onPressed: () => repo.deleteRecord(r.id)),
                    ),
                ]),
        ),
      ),
    ]);
  }
}

class _ReadingForm extends ConsumerStatefulWidget {
  const _ReadingForm({required this.kind});
  final String kind;
  @override
  ConsumerState<_ReadingForm> createState() => _ReadingFormState();
}

class _ReadingFormState extends ConsumerState<_ReadingForm> {
  final _a = TextEditingController(), _b = TextEditingController(), _c = TextEditingController();
  String _ctx = 'fasting';
  DateTime _at = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final bp = widget.kind == 'blood_pressure';
    final fmt = ref.watch(fmtProvider);
    TextField num(TextEditingController c, String label) =>
        TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: label));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(bp ? context.tr('Blood pressure') : context.tr('Blood sugar'), style: Theme.of(context).textTheme.titleLarge),
      if (bp) ...[
        num(_a, context.tr('Upper number (systolic)')),
        num(_b, context.tr('Lower number (diastolic)')),
        num(_c, context.tr('Pulse (optional)')),
      ] else ...[
        num(_a, 'mg/dL'),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _ctx,
          decoration: InputDecoration(labelText: context.tr('When')),
          items: [
            for (final k in ['fasting', 'before meal', 'after meal', 'random']) DropdownMenuItem(value: k, child: Text(context.tr(k))),
          ],
          onChanged: (v) => setState(() => _ctx = v ?? _ctx),
        ),
      ],
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event),
        title: Text(fmt.dateTime(_at)),
        onTap: () async {
          final v = await pickDateTime(context, initial: _at, first: DateTime(2000));
          if (v != null) setState(() => _at = v);
        },
      ),
      Text(context.tr(healthDisclaimer), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 12),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: FilledButton(
          onPressed: () async {
            final repo = ref.read(wellnessRepoProvider);
            try {
              if (bp) {
                await repo.addBloodPressure(int.parse(latinDigits(_a.text).trim()), int.parse(latinDigits(_b.text).trim()),
                    pulse: readInt(_c.text), at: _at);
              } else {
                await repo.addGlucose(double.parse(latinDigits(_a.text).trim().replaceAll(',', '.')), context: _ctx, at: _at);
              }
              if (context.mounted) Navigator.pop(context);
            } catch (_) {
              if (context.mounted) showSnack(context, context.tr('Please check the numbers.'));
            }
          },
          child: Text(context.tr('Save')),
        ),
      ),
    ]);
  }
}

class _MedicinesTab extends ConsumerWidget {
  const _MedicinesTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(wellnessRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showFormSheet(context, (_) => const MedicineForm()),
        icon: const Icon(Icons.add),
        label: Text(context.tr('Medicine')),
      ),
      body: StreamWidget<List<MedicationScheduleRow>>(
        create: repo.watchMedications,
        builder: (c, meds) => ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 88), children: [
          Text(c.tr('Follow your doctor\'s prescription. Reminders help you remember; they do not replace medical advice.'),
              style: Theme.of(c).textTheme.bodySmall),
          const SizedBox(height: 8),
          if (meds.isEmpty) EmptyState(icon: Icons.medication_outlined, text: c.tr('No medicines added.')),
          for (final m in meds)
            Card(
              child: ListTile(
                leading: const Icon(Icons.medication_outlined),
                title: Text(m.name),
                subtitle: Text([
                  if (m.dosageText != null) m.dosageText!,
                  [for (final t in (jsonDecode(m.times) as List).cast<int>()) fmt.minutes(t)].join(', '),
                ].join(' · ')),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Switch(
                    value: m.active,
                    onChanged: (v) async {
                      await repo.setMedicationActive(m.id, v);
                      await _setLinkedReminders(ref, m.id, v ? 'active' : 'paused');
                    },
                  ),
                  IconButton(
                    tooltip: c.tr('Delete'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      if (!await confirmDialog(c, title: c.tr('Delete {name}?', {'name': m.name}), danger: true)) return;
                      await _setLinkedReminders(ref, m.id, null);
                      await repo.deleteMedication(m.id);
                    },
                  ),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Pauses, resumes or (status null) deletes the reminders made for a medicine.
Future<void> _setLinkedReminders(WidgetRef ref, String medId, String? status) async {
  final db = ref.read(databaseProvider);
  final rows = await (db.select(db.reminders)..where((r) => r.linkedEntity.equals('medication') & r.linkedId.equals(medId))).get();
  final rem = ref.read(reminderRepoProvider);
  for (final r in rows) {
    if (status == null) {
      await rem.softDelete(r.id);
    } else {
      await rem.setStatus(r.id, status);
    }
  }
  await syncRemindersFromRef(ref);
}

Future<void> syncRemindersFromRef(WidgetRef ref) async {
  try {
    await ref.read(reminderSchedulerProvider).sync();
  } catch (_) {}
}

class MedicineForm extends ConsumerStatefulWidget {
  const MedicineForm({super.key});
  @override
  ConsumerState<MedicineForm> createState() => _MedicineFormState();
}

class _MedicineFormState extends ConsumerState<MedicineForm> {
  final _name = TextEditingController(), _dose = TextEditingController(), _instr = TextEditingController();
  final _times = <int>[8 * 60];
  bool _remind = true;

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('Add medicine'), style: Theme.of(context).textTheme.titleLarge),
      TextField(controller: _name, decoration: InputDecoration(labelText: context.tr('Medicine name'))),
      TextField(controller: _dose, decoration: InputDecoration(labelText: context.tr('Dose as written on the prescription (optional)'))),
      TextField(controller: _instr, decoration: InputDecoration(labelText: context.tr('Instructions, e.g. after food (optional)'))),
      const SizedBox(height: 8),
      Text(context.tr('Times'), style: Theme.of(context).textTheme.titleSmall),
      Wrap(spacing: 6, children: [
        for (var i = 0; i < _times.length; i++)
          InputChip(
            label: Text(fmt.minutes(_times[i])),
            onDeleted: _times.length > 1 ? () => setState(() => _times.removeAt(i)) : null,
          ),
        ActionChip(
          avatar: const Icon(Icons.add, size: 18),
          label: Text(context.tr('Add time')),
          onPressed: () async {
            final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 20, minute: 0));
            if (t != null && !_times.contains(t.hour * 60 + t.minute)) setState(() => _times.add(t.hour * 60 + t.minute));
          },
        ),
      ]),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(context.tr('Remind me every day')), value: _remind, onChanged: (v) => setState(() => _remind = v)),
      const SizedBox(height: 12),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: FilledButton(
          onPressed: () async {
            if (_name.text.trim().isEmpty) {
              showSnack(context, context.tr('Write the medicine name.'));
              return;
            }
            final wellness = ref.read(wellnessRepoProvider);
            final rem = ref.read(reminderRepoProvider);
            final now = DateTime.now();
            final id = await wellness.addMedication(
              name: _name.text,
              dosage: _dose.text.trim().isEmpty ? null : _dose.text.trim(),
              instructions: _instr.text.trim().isEmpty ? null : _instr.text.trim(),
              timesMin: _times,
            );
            if (_remind) {
              await ref.read(notificationServiceProvider).requestPermission();
              for (final t in _times) {
                await rem.create(
                  title: _name.text.trim(),
                  notes: _dose.text.trim().isEmpty ? null : _dose.text.trim(),
                  startAt: DateTime(now.year, now.month, now.day, t ~/ 60, t % 60),
                  kind: 'medication',
                  recurrence: RecurrenceRule.daily,
                  linkedEntity: 'medication',
                  linkedId: id,
                );
              }
              await syncRemindersFromRef(ref);
            }
            if (context.mounted) Navigator.pop(context);
          },
          child: Text(context.tr('Save')),
        ),
      ),
    ]);
  }
}
