import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../core/ids.dart';
import '../../localization/l10n.dart';
import '../../shared/depth.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../wellness/wellness_screen.dart' show healthDisclaimer;
import 'health_book.dart';

const _rose = Brand.rose;

Future<void> _call(BuildContext context, String? phone) async {
  final n = dialable(phone);
  if (n == null) return;
  // Opens the phone's dialer with the number filled in; the user presses call.
  final ok = await launchUrl(Uri(scheme: 'tel', path: n));
  if (!ok && context.mounted) showSnack(context, context.tr('Could not open the phone dialer.'));
}

class HealthScreen extends ConsumerWidget {
  const HealthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(healthBookProvider);
    final records = ref.watch(flagsProvider).value?.medicalRecords ?? true;
    final fmt = ref.watch(fmtProvider);
    final now = DateTime.now();
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Health & doctors'))),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: Text(context.tr('Could not load. Please try again.'))),
        data: (b) {
          final upcoming = b.upcoming(now);
          final past = b.past(now);
          return ListView(padding: const EdgeInsets.only(bottom: 40), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: SizedBox(
                height: 110,
                child: Row(children: [
                  Expanded(
                      child: Tile3D(
                          icon: Icons.monitor_heart_outlined,
                          label: context.tr('BP & sugar'),
                          color: _rose,
                          onTap: () => context.push('/more/wellness'))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Tile3D(
                          icon: Icons.medication_outlined,
                          label: context.tr('Medicines'),
                          color: Brand.purple,
                          onTap: () => context.push('/more/wellness'))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Tile3D(
                          icon: records ? Icons.folder_shared_outlined : Icons.description_outlined,
                          label: records ? context.tr('Medical records') : context.tr('Reports'),
                          color: Brand.sky,
                          onTap: () => context.push(records ? '/more/health/records' : '/more/documents'))),
                ]),
              ),
            ),
            SectionCard(
              title: context.tr('Appointments'),
              icon: Icons.event_available,
              accent: _rose,
              action: IconButton(
                tooltip: context.tr('Add appointment'),
                icon: const Icon(Icons.add_circle, color: _rose),
                onPressed: () => _addAppointment(context, ref, b),
              ),
              child: upcoming.isEmpty
                  ? Text(context.tr('No upcoming appointments.'))
                  : Column(children: [
                      for (final a in upcoming) _AppointmentTile(a: a, doctor: b.doctor(a.doctorId), fmt: fmt),
                    ]),
            ),
            SectionCard(
              title: context.tr('My doctors'),
              icon: Icons.medical_services_outlined,
              accent: Brand.teal,
              action: IconButton(
                tooltip: context.tr('Add doctor'),
                icon: const Icon(Icons.person_add_alt_1, color: Brand.teal),
                onPressed: () => _editDoctor(context, ref, null),
              ),
              child: b.doctors.isEmpty
                  ? Text(context.tr('Save your doctors here with their clinic and phone number.'))
                  : Column(children: [
                      for (final d in b.doctors)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Bubble3D(icon: Icons.person, color: Brand.teal, size: 40),
                          title: Text(d.name),
                          subtitle: Text([d.specialty, d.clinic].whereType<String>().join(' · ')),
                          onTap: () => _editDoctor(context, ref, d),
                          trailing: dialable(d.phone) == null
                              ? null
                              : IconButton(
                                  tooltip: context.tr('Call'),
                                  icon: const Icon(Icons.call, color: Brand.emerald),
                                  onPressed: () => _call(context, d.phone),
                                ),
                        ),
                    ]),
            ),
            SectionCard(
              title: context.tr('Emergency numbers'),
              icon: Icons.emergency_outlined,
              accent: Brand.danger,
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (label, n) in [
                  (context.tr('Rescue 1122'), '1122'),
                  (context.tr('Edhi ambulance 115'), '115'),
                  (context.tr('Police 15'), '15'),
                ])
                  ActionChip(
                    avatar: const Icon(Icons.call, size: 18, color: Brand.danger),
                    label: Text(label),
                    onPressed: () => _call(context, n),
                  ),
              ]),
            ),
            if (past.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: ExpansionTile(
                  title: Text(context.tr('Past appointments ({n})', {'n': past.length})),
                  children: [for (final a in past) _AppointmentTile(a: a, doctor: b.doctor(a.doctorId), fmt: fmt)],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Text(context.tr(healthDisclaimer), style: Theme.of(context).textTheme.bodySmall),
            ),
          ]);
        },
      ),
    );
  }
}

class _AppointmentTile extends ConsumerWidget {
  const _AppointmentTile({required this.a, required this.doctor, required this.fmt});
  final Appointment a;
  final Doctor? doctor;
  final Fmt fmt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = a.title ?? doctor?.name ?? context.tr('Appointment');
    final sub = [
      '${fmt.weekdayDate(a.at)} ${fmt.time(a.at)}',
      if (a.title != null && doctor != null) doctor!.name,
      if (doctor?.clinic != null) doctor!.clinic!,
    ].join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(a.done ? Icons.check_circle : Icons.event, color: a.done ? Brand.emerald : _rose),
      title: Text(title, style: a.done ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
      subtitle: Text(a.notes == null ? sub : '$sub\n${a.notes}'),
      isThreeLine: a.notes != null,
      trailing: PopupMenuButton<String>(
        onSelected: (v) async {
          final n = ref.read(healthBookProvider.notifier);
          switch (v) {
            case 'done':
              await n.setDone(a.id, !a.done);
            case 'call':
              await _call(context, doctor?.phone);
            case 'delete':
              if (await confirmDialog(context, title: context.tr('Delete this appointment?'), danger: true)) {
                await n.deleteAppointment(a.id);
              }
          }
        },
        itemBuilder: (c) => [
          PopupMenuItem(value: 'done', child: Text(a.done ? c.tr('Mark as not done') : c.tr('Mark as done'))),
          if (dialable(doctor?.phone) != null) PopupMenuItem(value: 'call', child: Text(c.tr('Call'))),
          PopupMenuItem(value: 'delete', child: Text(c.tr('Delete'))),
        ],
      ),
    );
  }
}

Future<void> _editDoctor(BuildContext context, WidgetRef ref, Doctor? d) async {
  final name = TextEditingController(text: d?.name);
  final spec = TextEditingController(text: d?.specialty);
  final clinic = TextEditingController(text: d?.clinic);
  final phone = TextEditingController(text: d?.phone);
  final notes = TextEditingController(text: d?.notes);
  final result = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(d == null ? c.tr('Add doctor') : c.tr('Edit doctor')),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autofocus: d == null, decoration: InputDecoration(labelText: c.tr('Name'))),
          TextField(controller: spec, decoration: InputDecoration(labelText: c.tr('Speciality (for example: heart, child, skin)'))),
          TextField(controller: clinic, decoration: InputDecoration(labelText: c.tr('Clinic or hospital'))),
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: c.tr('Phone'))),
          TextField(controller: notes, maxLines: 2, decoration: InputDecoration(labelText: c.tr('Notes (timings, fee)'))),
        ]),
      ),
      actions: [
        if (d != null) TextButton(onPressed: () => Navigator.pop(c, 'delete'), child: Text(c.tr('Delete'), style: const TextStyle(color: Brand.danger))),
        TextButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, 'save'), child: Text(c.tr('Save'))),
      ],
    ),
  );
  final n = ref.read(healthBookProvider.notifier);
  if (result == 'delete' && d != null) {
    await n.deleteDoctor(d.id);
  } else if (result == 'save') {
    if (name.text.trim().isEmpty) {
      if (context.mounted) showSnack(context, context.tr('Please write the doctor\'s name.'));
      return;
    }
    String? t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    await n.saveDoctor(Doctor(id: d?.id ?? newId(), name: name.text.trim(), specialty: t(spec), clinic: t(clinic), phone: t(phone), notes: t(notes)));
  }
}

Future<void> _addAppointment(BuildContext context, WidgetRef ref, HealthBook b) async {
  final at = await pickDateTime(context, first: DateTime.now().subtract(const Duration(days: 365)));
  if (at == null || !context.mounted) return;
  String? doctorId = b.doctors.isEmpty ? null : b.doctors.first.id;
  final title = TextEditingController();
  final notes = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(c.tr('Add appointment')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (b.doctors.isNotEmpty)
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: doctorId,
                decoration: InputDecoration(labelText: c.tr('Doctor')),
                items: [
                  for (final d in b.doctors) DropdownMenuItem(value: d.id, child: Text(d.name)),
                  DropdownMenuItem(value: null, child: Text(c.tr('Other'))),
                ],
                onChanged: (v) => set(() => doctorId = v),
              ),
            TextField(controller: title, decoration: InputDecoration(labelText: c.tr('What for (for example: check-up, test)'))),
            TextField(controller: notes, maxLines: 2, decoration: InputDecoration(labelText: c.tr('Notes'))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.tr('Save'))),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  final doctor = b.doctor(doctorId);
  final what = title.text.trim().isEmpty ? null : title.text.trim();
  final reminderTitle = context.tr('Doctor appointment: {who}', {'who': what ?? doctor?.name ?? context.tr('Appointment')});
  try {
    await ref.read(healthBookProvider.notifier).addAppointment(
          at: at,
          doctorId: doctorId,
          title: what,
          notes: notes.text.trim().isEmpty ? null : notes.text.trim(),
          reminderTitle: reminderTitle,
        );
    if (context.mounted) {
      showSnack(context, at.isAfter(DateTime.now()) ? context.tr('Saved. I will remind you a day before and 2 hours before.') : context.tr('Saved.'));
    }
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}
