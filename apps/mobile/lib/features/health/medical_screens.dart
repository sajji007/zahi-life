import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../core/ids.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../shared/depth.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../documents/documents_repository.dart';
import '../documents/documents_screen.dart' show DocumentView, documentsRepoProvider;
import '../security/lock_screen.dart';
import '../wellness/wellness_screen.dart' show healthDisclaimer;
import 'health_book.dart';
import 'medical_records.dart';

String medicalTypeLabel(String Function(String) tr, String type) => switch (type) {
      'report' => tr('Test report'),
      'prescription' => tr('Prescription'),
      'vaccine' => tr('Vaccine'),
      'visit' => tr('Doctor visit'),
      'procedure' => tr('Operation or treatment'),
      _ => tr('Other'),
    };

IconData medicalTypeIcon(String type) => switch (type) {
      'report' => Icons.science_outlined,
      'prescription' => Icons.medication_outlined,
      'vaccine' => Icons.vaccines_outlined,
      'visit' => Icons.medical_services_outlined,
      'procedure' => Icons.local_hospital_outlined,
      _ => Icons.description_outlined,
    };

Color _typeColor(String type) => switch (type) {
      'report' => Brand.sky,
      'prescription' => Brand.purple,
      'vaccine' => Brand.emerald,
      'visit' => Brand.teal,
      'procedure' => Brand.rose,
      _ => Brand.indigo,
    };

String personLabel(BuildContext c, HealthPerson p) => p.name.isEmpty ? c.tr('Me') : p.name;

class MedicalRecordsScreen extends ConsumerStatefulWidget {
  const MedicalRecordsScreen({super.key});
  @override
  ConsumerState<MedicalRecordsScreen> createState() => _MedicalRecordsScreenState();
}

class _MedicalRecordsScreenState extends ConsumerState<MedicalRecordsScreen> {
  String _person = HealthPerson.meId;
  String? _type;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(flagsProvider).value?.medicalRecords ?? true;
    final fmt = ref.watch(fmtProvider);
    final async = ref.watch(medicalBookProvider);
    final book = async.value;
    if (!on) {
      return Scaffold(
        appBar: ZAppBar(title: Text(context.tr('Medical records'))),
        body: EmptyState(icon: Icons.lock_outline, text: context.tr('This section is switched off for now.')),
      );
    }
    if (book == null) {
      return Scaffold(
        appBar: ZAppBar(title: Text(context.tr('Medical records'))),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final person = book.person(_person);
    final list = book.list(personId: person.id, type: _type, query: _query);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Medical records')), actions: [
        IconButton(
          tooltip: context.tr('Add family member'),
          icon: const Icon(Icons.person_add_alt_1),
          onPressed: () async {
            final id = await showFormSheet<String>(context, (_) => const _PersonForm());
            if (id != null && mounted) setState(() => _person = id);
          },
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'med_add',
        onPressed: () => showFormSheet<void>(context, (_) => _RecordForm(personId: person.id)),
        icon: const Icon(Icons.add),
        label: Text(context.tr('Add record')),
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        if (book.people.length > 1)
          _ChipRow(children: [
            for (final x in book.people)
              ChoiceChip(
                avatar: const Icon(Icons.person_outline, size: 18),
                label: Text(personLabel(context, x)),
                selected: x.id == person.id,
                onSelected: (_) => setState(() => _person = x.id),
              ),
          ]),
        EmergencyCard(person: person, onEdit: () => showFormSheet<String>(context, (_) => _PersonForm(person: person))),
        _ChipRow(children: [
          ChoiceChip(label: Text(context.tr('All')), selected: _type == null, onSelected: (_) => setState(() => _type = null)),
          for (final k in medicalTypes)
            ChoiceChip(
              label: Text(medicalTypeLabel(context.tr, k)),
              selected: _type == k,
              onSelected: (_) => setState(() => _type = k),
            ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: context.tr('Search records')),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        if (list.isEmpty)
          EmptyState(
            icon: Icons.folder_shared_outlined,
            text: _query.isEmpty && _type == null
                ? context.tr('Keep test reports, prescriptions and vaccines here, with a photo of the paper.')
                : context.tr('No matching records.'),
          )
        else
          for (final r in list)
            SectionCard(
              accent: _typeColor(r.type),
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MedicalRecordView(recordId: r.id))),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                leading: Bubble3D(icon: medicalTypeIcon(r.type), color: _typeColor(r.type), size: 42),
                title: Text(r.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text([
                  medicalTypeLabel(context.tr, r.type),
                  fmt.date(r.date),
                  if (r.nextDue != null) context.tr('Next: {date}', {'date': fmt.date(r.nextDue!)}),
                ].join(' · ')),
                trailing: r.documentIds.isEmpty ? null : const Icon(Icons.attach_file, size: 20),
              ),
            ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Text(context.tr(healthDisclaimer), style: Theme.of(context).textTheme.bodySmall),
        ),
      ]),
    );
  }
}

class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
        child: Row(children: [
          for (final c in children) Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: c),
        ]),
      );
}

/// Plain text of the emergency card, for sharing.
String emergencyText(String Function(String, [Map<String, Object?>]) tr, HealthPerson p, String name) => [
      '${tr('Emergency card')}: $name',
      if (p.blood != null) '${tr('Blood group')}: ${p.blood}',
      if (p.allergies != null) '${tr('Allergies')}: ${p.allergies}',
      if (p.conditions != null) '${tr('Illnesses')}: ${p.conditions}',
      if (p.medicines != null) '${tr('Regular medicines')}: ${p.medicines}',
      if (p.contactName != null || p.contactPhone != null)
        '${tr('In an emergency call')}: ${[p.contactName, p.contactPhone].whereType<String>().join(' ')}',
    ].join('\n');

/// Blood group, allergies and who to call, readable at a glance.
class EmergencyCard extends ConsumerWidget {
  const EmergencyCard({super.key, required this.person, this.onEdit});
  final HealthPerson person;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = personLabel(context, person);
    Widget line(String label, String? v) => v == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text.rich(TextSpan(children: [
              TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(text: v),
            ])),
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Raised3D(
        colors: const [Color(0xFFF43F5E), Brand.rose, Color(0xFF9F1239)],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.emergency_outlined),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${context.tr('Emergency card')} · $name',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            if (person.blood != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: const Color(0x40FFFFFF), borderRadius: BorderRadius.circular(16)),
                child: Text(person.blood!,
                    textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
              ),
          ]),
          if (!person.hasCard)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(context.tr('Write the blood group, allergies and a number to call, so help is quick when it is needed.')),
            ),
          line(context.tr('Allergies'), person.allergies),
          line(context.tr('Illnesses'), person.conditions),
          line(context.tr('Regular medicines'), person.medicines),
          line(context.tr('In an emergency call'), person.contactName ?? person.contactPhone),
          const SizedBox(height: 8),
          Wrap(spacing: 4, children: [
            if (onEdit != null)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
                label: Text(context.tr('Edit')),
              ),
            if (person.hasCard)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                onPressed: () async {
                  final text = emergencyText(context.tr, person, name);
                  final ok = await confirmDialog(context,
                      title: context.tr('Share this card?'),
                      body: context.tr('Health details leave the app and go to the app you pick.'),
                      confirm: context.tr('Share'));
                  if (ok) await SharePlus.instance.share(ShareParams(text: text));
                },
                icon: const Icon(Icons.share_outlined),
                label: Text(context.tr('Share')),
              ),
            if (dialable(person.contactPhone) case final n?)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: n)),
                icon: const Icon(Icons.call),
                label: Text(context.tr('Call')),
              ),
          ]),
        ]),
      ),
    );
  }
}

class _PersonForm extends ConsumerStatefulWidget {
  const _PersonForm({this.person});
  final HealthPerson? person;
  @override
  ConsumerState<_PersonForm> createState() => _PersonFormState();
}

class _PersonFormState extends ConsumerState<_PersonForm> {
  late final HealthPerson? _p = widget.person;
  late final _name = TextEditingController(text: _p?.name);
  late final _allergies = TextEditingController(text: _p?.allergies);
  late final _conditions = TextEditingController(text: _p?.conditions);
  late final _medicines = TextEditingController(text: _p?.medicines);
  late final _contact = TextEditingController(text: _p?.contactName);
  late final _phone = TextEditingController(text: _p?.contactPhone);
  late String? _blood = _p?.blood;

  @override
  void dispose() {
    for (final c in [_name, _allergies, _conditions, _medicines, _contact, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  static String? _t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    final me = _p?.isMe ?? false;
    if (!me && _t(_name) == null) {
      showSnack(context, context.tr('Write a name.'));
      return;
    }
    final id = _p?.id ?? MedicalBookNotifier.newPersonId();
    await ref.read(medicalBookProvider.notifier).savePerson(HealthPerson(
          id: id,
          name: _t(_name) ?? '',
          blood: _blood,
          allergies: _t(_allergies),
          conditions: _t(_conditions),
          medicines: _t(_medicines),
          contactName: _t(_contact),
          contactPhone: _t(_phone),
        ));
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    final person = widget.person;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(person == null ? context.tr('Add family member') : context.tr('Emergency card'), style: Theme.of(context).textTheme.titleLarge),
      gap,
      TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: context.tr('Name'))),
      gap,
      DropdownButtonFormField<String?>(
        isExpanded: true,
        initialValue: _blood,
        decoration: InputDecoration(labelText: context.tr('Blood group')),
        items: [
          DropdownMenuItem(value: null, child: Text(context.tr('Not known'))),
          for (final b in bloodGroups) DropdownMenuItem(value: b, child: Text(b, textDirection: TextDirection.ltr)),
        ],
        onChanged: (v) => setState(() => _blood = v),
      ),
      gap,
      TextField(controller: _allergies, decoration: InputDecoration(labelText: context.tr('Allergies (medicine or food)'))),
      gap,
      TextField(controller: _conditions, decoration: InputDecoration(labelText: context.tr('Illnesses (for example: sugar, asthma)'))),
      gap,
      TextField(controller: _medicines, decoration: InputDecoration(labelText: context.tr('Regular medicines'))),
      gap,
      TextField(controller: _contact, decoration: InputDecoration(labelText: context.tr('Who to call in an emergency'))),
      gap,
      TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: context.tr('Phone'))),
      const SizedBox(height: 16),
      Row(children: [
        if (person != null && !person.isMe)
          TextButton(
            onPressed: () async {
              final ok = await confirmDialog(context,
                  title: context.tr('Delete {name}?', {'name': person.name}),
                  body: context.tr('Their medical records in this list are deleted too. Files stay in Documents.'),
                  confirm: context.tr('Delete'),
                  danger: true);
              if (!ok) return;
              await ref.read(medicalBookProvider.notifier).deletePerson(person.id);
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(context.tr('Delete'), style: const TextStyle(color: Brand.danger)),
          ),
        const Spacer(),
        FilledButton(onPressed: _save, child: Text(context.tr('Save'))),
      ]),
    ]);
  }
}

class _RecordForm extends ConsumerStatefulWidget {
  const _RecordForm({required this.personId, this.record});
  final String personId;
  final MedicalRecord? record;
  @override
  ConsumerState<_RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends ConsumerState<_RecordForm> {
  late final MedicalRecord? _r = widget.record;
  late final _title = TextEditingController(text: _r?.title);
  late final _place = TextEditingController(text: _r?.place);
  late final _notes = TextEditingController(text: _r?.notes);
  late String _type = _r?.type ?? 'report';
  late DateTime _date = _r?.date ?? DateTime.now();
  late DateTime? _next = _r?.nextDue;
  late String? _doctor = _r?.doctorId;
  final _photos = <XFile>[];
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _place.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _photo(ImageSource source) async {
    final x = await ImagePicker().pickImage(source: source, imageQuality: 85, maxWidth: 2400);
    if (x != null && mounted) setState(() => _photos.add(x));
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      showSnack(context, context.tr('Write a title.'));
      return;
    }
    String? t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final reminderTitle = context.tr('Medical: {title}', {'title': title});
    setState(() => _busy = true);
    try {
      final docs = ref.read(documentsRepoProvider);
      final ids = [...?_r?.documentIds];
      for (final x in _photos) {
        final ext = p.extension(x.name).replaceFirst('.', '');
        ids.add(await docs.add(
          title: title,
          category: 'medical',
          bytes: await x.readAsBytes(),
          mimeType: x.mimeType ?? 'image/${ext == 'png' ? 'png' : 'jpeg'}',
          extension: ext.isEmpty ? 'jpg' : ext,
          issuedAt: _date,
        ));
      }
      if (_next != null) await ref.read(notificationServiceProvider).requestPermission();
      await ref.read(medicalBookProvider.notifier).saveRecord(
            MedicalRecord(
              id: _r?.id ?? newId(),
              type: _type,
              title: title,
              date: _date,
              personId: _r?.personId ?? widget.personId,
              doctorId: _doctor,
              place: t(_place),
              notes: t(_notes),
              documentIds: ids,
              nextDue: _next,
            ),
            reminderTitle: reminderTitle,
          );
      if (mounted) Navigator.pop(context);
    } on DocumentTooLarge {
      if (mounted) {
        setState(() => _busy = false);
        showSnack(context, context.tr('This file is larger than 25 MB.'));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final doctors = ref.watch(healthBookProvider).value?.doctors ?? const <Doctor>[];
    const gap = SizedBox(height: 12);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(_r == null ? context.tr('Add record') : context.tr('Edit record'), style: Theme.of(context).textTheme.titleLarge),
      gap,
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: _type,
        decoration: InputDecoration(labelText: context.tr('Type')),
        items: [for (final k in medicalTypes) DropdownMenuItem(value: k, child: Text(medicalTypeLabel(context.tr, k)))],
        onChanged: (v) => setState(() => _type = v ?? _type),
      ),
      gap,
      TextField(controller: _title, decoration: InputDecoration(labelText: context.tr('Title (for example: blood test, polio drops)'))),
      gap,
      if (doctors.isNotEmpty) ...[
        DropdownButtonFormField<String?>(
          isExpanded: true,
          initialValue: doctors.any((d) => d.id == _doctor) ? _doctor : null,
          decoration: InputDecoration(labelText: context.tr('Doctor')),
          items: [
            DropdownMenuItem(value: null, child: Text(context.tr('None'))),
            for (final d in doctors) DropdownMenuItem(value: d.id, child: Text(d.name)),
          ],
          onChanged: (v) => setState(() => _doctor = v),
        ),
        gap,
      ],
      TextField(controller: _place, decoration: InputDecoration(labelText: context.tr('Hospital or lab (optional)'))),
      gap,
      TextField(controller: _notes, minLines: 1, maxLines: 4, decoration: InputDecoration(labelText: context.tr('Notes (optional)'))),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event),
        title: Text(context.tr('Date: {date}', {'date': fmt.date(_date)})),
        onTap: () async {
          final d = await pickDateTime(context, initial: _date, withTime: false, first: DateTime(1940));
          if (d != null) setState(() => _date = d);
        },
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event_repeat),
        title: Text(_next == null
            ? context.tr('Next dose or check-up (optional)')
            : context.tr('Next: {date}', {'date': fmt.date(_next!)})),
        subtitle: _next == null ? null : Text(context.tr('I will remind you the day before and on the day.')),
        trailing: _next == null
            ? null
            : IconButton(tooltip: context.tr('Remove'), icon: const Icon(Icons.close), onPressed: () => setState(() => _next = null)),
        onTap: () async {
          final now = DateTime.now();
          final first = DateTime(now.year, now.month, now.day);
          final cur = _next;
          final d = await pickDateTime(context,
              initial: cur == null || cur.isBefore(first) ? first.add(const Duration(days: 30)) : cur, withTime: false, first: first);
          if (d != null) setState(() => _next = d);
        },
      ),
      Wrap(spacing: 8, runSpacing: 4, children: [
        ActionChip(
          avatar: const Icon(Icons.photo_camera_outlined, size: 18),
          label: Text(context.tr('Take photo')),
          onPressed: _busy ? null : () => _photo(ImageSource.camera),
        ),
        ActionChip(
          avatar: const Icon(Icons.photo_outlined, size: 18),
          label: Text(context.tr('From gallery')),
          onPressed: _busy ? null : () => _photo(ImageSource.gallery),
        ),
        for (final x in _photos)
          InputChip(
            avatar: const Icon(Icons.attach_file, size: 18),
            label: Text(x.name, overflow: TextOverflow.ellipsis),
            onDeleted: _busy ? null : () => setState(() => _photos.remove(x)),
          ),
      ]),
      Text(context.tr('Photos are locked and kept in Documents on this phone.'), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 16),
      FilledButton(onPressed: _busy ? null : _save, child: Text(context.tr('Save'))),
    ]);
  }
}

class MedicalRecordView extends ConsumerWidget {
  const MedicalRecordView({super.key, required this.recordId});
  final String recordId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(medicalBookProvider).value;
    final fmt = ref.watch(fmtProvider);
    final r = book?.records.where((x) => x.id == recordId).firstOrNull;
    if (book == null || r == null) {
      return Scaffold(appBar: ZAppBar(), body: EmptyState(icon: Icons.delete_outline, text: context.tr('This record was deleted.')));
    }
    final doctor = ref.watch(healthBookProvider).value?.doctor(r.doctorId);
    Widget line(IconData i, String text) => ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(i), title: Text(text));
    return Scaffold(
      appBar: ZAppBar(title: Text(r.title), actions: [
        IconButton(
          tooltip: context.tr('Edit'),
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => showFormSheet<void>(context, (_) => _RecordForm(personId: r.personId, record: r)),
        ),
        IconButton(
          tooltip: context.tr('Delete'),
          icon: const Icon(Icons.delete_outline),
          onPressed: () async {
            final ok = await confirmDialog(context,
                title: context.tr('Delete this record?'),
                body: context.tr('Attached files stay in Documents.'),
                confirm: context.tr('Delete'),
                danger: true);
            if (!ok) return;
            await ref.read(medicalBookProvider.notifier).deleteRecord(r.id);
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ]),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        SectionCard(
          title: medicalTypeLabel(context.tr, r.type),
          icon: medicalTypeIcon(r.type),
          accent: _typeColor(r.type),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            line(Icons.person_outline, personLabel(context, book.person(r.personId))),
            line(Icons.event, fmt.date(r.date)),
            if (doctor != null) line(Icons.medical_services_outlined, doctor.name),
            if (r.place != null) line(Icons.local_hospital_outlined, r.place!),
            if (r.nextDue != null) line(Icons.event_repeat, context.tr('Next: {date}', {'date': fmt.date(r.nextDue!)})),
            if (r.notes != null) SelectableText(r.notes!),
          ]),
        ),
        if (r.documentIds.isNotEmpty)
          SectionCard(
            title: context.tr('Attached files'),
            icon: Icons.attach_file,
            accent: Brand.sky,
            child: FutureWidget<List<DocumentRow>>(
              keys: [r.documentIds.join(',')],
              create: () async {
                final repo = ref.read(documentsRepoProvider);
                return [for (final id in r.documentIds) ?await repo.byId(id)];
              },
              builder: (c, docs) => docs.isEmpty
                  ? Text(c.tr('The attached files were deleted from Documents.'))
                  : Column(children: [
                      for (final d in docs)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.image_outlined),
                          title: Text(d.title),
                          subtitle: d.deletedAt == null ? null : Text(c.tr('In the trash')),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            if (!await unlockOnce(c, ref)) return;
                            if (c.mounted) {
                              await Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => DocumentView(documentId: d.id)));
                            }
                          },
                        ),
                    ]),
            ),
          ),
      ]),
    );
  }
}
