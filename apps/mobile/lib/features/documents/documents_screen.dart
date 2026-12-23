import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../monetization/billing.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../records/records_screen.dart' show DateRow, recordsRepoProvider;
import '../security/lock_screen.dart';
import '../wellness/wellness_screen.dart' show syncRemindersFromRef;
import 'documents_repository.dart';

final documentsRepoProvider = Provider((ref) => DocumentsRepository(
      ref.watch(databaseProvider),
      ref.watch(recordsRepoProvider),
      baseDir: getApplicationSupportDirectory,
      loadKey: () => ref.read(securityServiceProvider).fileKey(),
    ));

IconData _iconFor(String? mime) {
  if (mime == null) return Icons.description_outlined;
  if (mime.startsWith('image/')) return Icons.image_outlined;
  if (mime == 'application/pdf') return Icons.picture_as_pdf_outlined;
  return Icons.insert_drive_file_outlined;
}

String? _mimeFor(String? ext) => switch ((ext ?? '').toLowerCase()) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      'pdf' => 'application/pdf',
      'doc' => 'application/msword',
      'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'txt' => 'text/plain',
      _ => null,
    };

class DocumentsScreen extends ConsumerStatefulWidget {
  const DocumentsScreen({super.key});
  @override
  ConsumerState<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends ConsumerState<DocumentsScreen> {
  String? _category;
  bool _trash = false;

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(documentsRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Documents')), actions: [
        IconButton(
          tooltip: _trash ? context.tr('Show documents') : context.tr('Trash'),
          icon: Icon(_trash ? Icons.folder_outlined : Icons.delete_outline),
          onPressed: () => setState(() => _trash = !_trash),
        ),
      ]),
      floatingActionButton: _trash
          ? null
          : FloatingActionButton.extended(
              heroTag: 'doc_add',
              onPressed: () => showFormSheet<void>(context, (_) => DocumentForm(initialCategory: _category)),
              icon: const Icon(Icons.add),
              label: Text(context.tr('Add document')),
            ),
      body: Column(children: [
        if (!_trash)
          SizedBox(
            height: 52,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(label: Text(context.tr('All')), selected: _category == null, onSelected: (_) => setState(() => _category = null)),
              ),
              for (final e in documentCategories.entries)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                      label: Text(context.tr(e.value)), selected: _category == e.key, onSelected: (_) => setState(() => _category = e.key)),
                ),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Icon(Icons.lock_outline, size: 16, color: Theme.of(context).colorScheme.outline),
            const SizedBox(width: 6),
            Expanded(
              child: Text(context.tr('Files are encrypted and kept only on this phone. Include them in a backup to keep a copy.'),
                  style: Theme.of(context).textTheme.bodySmall),
            ),
          ]),
        ),
        Expanded(
          child: StreamWidget<List<DocumentRow>>(
            keys: [_category, _trash],
            create: () => repo.watch(category: _trash ? null : _category, trash: _trash),
            builder: (c, docs) {
              if (docs.isEmpty) {
                return EmptyState(
                  icon: _trash ? Icons.delete_outline : Icons.folder_open_outlined,
                  text: _trash ? c.tr('Trash is empty.') : c.tr('Keep ID cards, certificates, receipts and policies safe in one place.'),
                );
              }
              return ListView(padding: const EdgeInsets.only(top: 4, bottom: 96), children: [
                for (final d in docs)
                  ListTile(
                    leading: Icon(_iconFor(d.mimeType)),
                    title: Text(d.title),
                    subtitle: Text([
                      c.tr(documentCategories[d.category] ?? 'Other'),
                      if (d.expiresAt != null)
                        d.expiresAt!.isBefore(DateTime.now())
                            ? c.tr('expired {date}', {'date': fmt.date(d.expiresAt!)})
                            : c.tr('expires {date}', {'date': fmt.date(d.expiresAt!)}),
                    ].join(' · ')),
                    trailing: _trash
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(tooltip: c.tr('Restore'), icon: const Icon(Icons.restore), onPressed: () => repo.restore(d.id)),
                            IconButton(
                              tooltip: c.tr('Delete forever'),
                              icon: const Icon(Icons.delete_forever_outlined),
                              onPressed: () async {
                                final ok = await confirmDialog(c,
                                    title: c.tr('Delete forever?'),
                                    body: c.tr('The file is erased from this phone. This cannot be undone.'),
                                    confirm: c.tr('Delete'),
                                    danger: true);
                                if (ok) await repo.deleteForever(d.id);
                              },
                            ),
                          ])
                        : null,
                    onTap: _trash
                        ? null
                        : () async {
                            if (!await unlockOnce(c, ref)) return;
                            if (c.mounted) {
                              await Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => DocumentView(documentId: d.id)));
                            }
                          },
                  ),
              ]);
            },
          ),
        ),
      ]),
    );
  }
}

class DocumentView extends ConsumerStatefulWidget {
  const DocumentView({super.key, required this.documentId});
  final String documentId;
  @override
  ConsumerState<DocumentView> createState() => _DocumentViewState();
}

class _DocumentViewState extends ConsumerState<DocumentView> {
  Future<(DocumentRow?, Uint8List?)>? _load;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final repo = ref.read(documentsRepoProvider);
    _load = () async {
      final d = await repo.byId(widget.documentId);
      if (d == null) return (null, null);
      return (d, await repo.readBytes(d));
    }();
  }

  Future<void> _share(DocumentRow d, Uint8List bytes) async {
    final ok = await confirmDialog(context,
        title: context.tr('Share this document?'),
        body: context.tr('A readable copy leaves the app and goes to the app you pick. Only share with people you trust.'),
        confirm: context.tr('Share'));
    if (!ok || !mounted) return;
    final tmp = await getTemporaryDirectory();
    final ext = d.filePath == null ? '' : p.extension(p.basenameWithoutExtension(d.filePath!));
    final safe = d.title.replaceAll(RegExp(r'[^\w\- ]'), '_');
    final f = File(p.join(tmp.path, 'share_${DateTime.now().millisecondsSinceEpoch}', '$safe$ext'));
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes, flush: true);
    try {
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: d.mimeType)], subject: d.title));
    } finally {
      // The share sheet has copied or sent the file by now; remove our copy.
      Future<void>.delayed(const Duration(minutes: 2), () async {
        try {
          await f.parent.delete(recursive: true);
        } catch (_) {}
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final repo = ref.read(documentsRepoProvider);
    return FutureBuilder<(DocumentRow?, Uint8List?)>(
      future: _load,
      builder: (c, s) {
        if (s.hasError) {
          return Scaffold(appBar: ZAppBar(), body: Center(child: Text(c.tr('This file could not be opened. It may be damaged.'))));
        }
        if (!s.hasData) return Scaffold(appBar: ZAppBar(), body: const Center(child: CircularProgressIndicator()));
        final (d, bytes) = s.data!;
        if (d == null) return Scaffold(appBar: ZAppBar(), body: Center(child: Text(c.tr('This document was deleted.'))));
        final isImage = d.mimeType?.startsWith('image/') ?? false;
        return Scaffold(
          appBar: ZAppBar(title: Text(d.title), actions: [
            if (bytes != null) IconButton(tooltip: c.tr('Share'), icon: const Icon(Icons.share_outlined), onPressed: () => _share(d, bytes)),
            IconButton(
              tooltip: c.tr('Edit'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                await showFormSheet<void>(c, (_) => DocumentForm(document: d));
                if (mounted) setState(_reload);
              },
            ),
            IconButton(
              tooltip: c.tr('Move to trash'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                await repo.moveToTrash(d.id);
                await syncRemindersFromRef(ref);
                if (c.mounted) Navigator.pop(c);
              },
            ),
          ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (bytes != null && isImage)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: InteractiveViewer(child: Image.memory(bytes, fit: BoxFit.contain, semanticLabel: d.title)),
              )
            else if (bytes != null)
              Card(
                child: ListTile(
                  leading: Icon(_iconFor(d.mimeType), size: 36),
                  title: Text(c.tr('File attached')),
                  subtitle: Text(c.tr('{kb} KB · use Share to open it in another app', {'kb': (bytes.length / 1024).ceil()})),
                ),
              )
            else
              Text(c.tr('No file attached.')),
            const SizedBox(height: 16),
            Text(c.tr(documentCategories[d.category] ?? 'Other'), style: Theme.of(c).textTheme.labelLarge),
            if (d.issuedAt != null) Text(c.tr('Issued: {date}', {'date': fmt.date(d.issuedAt!)})),
            if (d.expiresAt != null) Text(c.tr('Expires: {date}', {'date': fmt.date(d.expiresAt!)})),
            if (d.note != null) Padding(padding: const EdgeInsets.only(top: 8), child: SelectableText(d.note!)),
          ]),
        );
      },
    );
  }
}

class DocumentForm extends ConsumerStatefulWidget {
  const DocumentForm({super.key, this.document, this.initialCategory});
  final DocumentRow? document;
  final String? initialCategory;
  @override
  ConsumerState<DocumentForm> createState() => _DocumentFormState();
}

class _DocumentFormState extends ConsumerState<DocumentForm> {
  late final _title = TextEditingController(text: widget.document?.title);
  late final _note = TextEditingController(text: widget.document?.note);
  late String _category = widget.document?.category ?? widget.initialCategory ?? 'identity';
  late DateTime? _issued = widget.document?.issuedAt;
  late DateTime? _expires = widget.document?.expiresAt;
  late String? _member = widget.document?.familyMemberId;
  Uint8List? _bytes;
  String? _ext;
  String? _fileName;
  bool _saving = false;

  Future<void> _pickFile() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'doc', 'docx', 'txt']);
    if (f == null) return;
    final size = await f.xFile.length();
    if (size > DocumentsRepository.maxBytes) {
      if (mounted) showSnack(context, context.tr('This file is larger than 25 MB.'));
      return;
    }
    final b = await f.xFile.readAsBytes();
    setState(() {
      _bytes = b;
      _ext = f.extension;
      _fileName = f.name;
    });
  }

  Future<void> _pickImage(ImageSource source) async {
    final x = await ImagePicker().pickImage(source: source, imageQuality: 85, maxWidth: 2400);
    if (x == null) return;
    final b = await x.readAsBytes();
    setState(() {
      _bytes = b;
      _ext = p.extension(x.name).replaceFirst('.', '').isEmpty ? 'jpg' : p.extension(x.name).replaceFirst('.', '');
      _fileName = x.name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.document;
    final db = ref.watch(databaseProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(d == null ? context.tr('Add document') : context.tr('Edit document'), style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      TextField(
        controller: _title,
        autofocus: d == null,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: context.tr('Title (e.g. CNIC, passport)')),
      ),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: _category,
        decoration: InputDecoration(labelText: context.tr('Category')),
        items: [for (final e in documentCategories.entries) DropdownMenuItem(value: e.key, child: Text(context.tr(e.value)))],
        onChanged: (v) => setState(() => _category = v ?? 'other'),
      ),
      const SizedBox(height: 8),
      FutureWidget<List<FamilyMemberRow>>(
        create: () => (db.select(db.familyMembers)..where((f) => f.isArchived.equals(false))).get(),
        builder: (c, members) => members.isEmpty
            ? const SizedBox.shrink()
            : DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: members.any((m) => m.id == _member) ? _member : null,
                decoration: InputDecoration(labelText: c.tr('Belongs to')),
                items: [
                  DropdownMenuItem(value: null, child: Text(c.tr('Me'))),
                  for (final m in members) DropdownMenuItem(value: m.id, child: Text(m.name)),
                ],
                onChanged: (v) => setState(() => _member = v),
              ),
      ),
      const SizedBox(height: 8),
      Text(
        _fileName != null
            ? context.tr('Selected: {name}', {'name': _fileName})
            : d?.filePath != null
                ? context.tr('A file is attached. Pick a new one to replace it.')
                : context.tr('No file yet'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      Wrap(spacing: 8, children: [
        OutlinedButton.icon(onPressed: () => _pickImage(ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined), label: Text(context.tr('Camera'))),
        OutlinedButton.icon(onPressed: () => _pickImage(ImageSource.gallery), icon: const Icon(Icons.photo_outlined), label: Text(context.tr('Gallery'))),
        OutlinedButton.icon(onPressed: _pickFile, icon: const Icon(Icons.attach_file), label: Text(context.tr('File'))),
      ]),
      DateRow(label: 'Issued on', value: _issued, onChanged: (v) => setState(() => _issued = v)),
      DateRow(label: 'Expires on', value: _expires, onChanged: (v) => setState(() => _expires = v), icon: Icons.hourglass_bottom),
      if (_expires != null) Text(context.tr('You will be reminded 30 days before it expires.'), style: Theme.of(context).textTheme.bodySmall),
      TextField(controller: _note, maxLines: 3, decoration: InputDecoration(labelText: context.tr('Note'))),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: _saving
            ? null
            : () async {
                if (_title.text.trim().isEmpty) return showSnack(context, context.tr('Please enter a title.'));
                final repo = ref.read(documentsRepoProvider);
                if (d == null) {
                  final limits = await readPlanLimits(ref);
                  final count = (await repo.watch().first).length;
                  if (!limits.canAddDocument(count)) {
                    if (context.mounted) {
                      showSnack(context, context.tr('The free plan keeps up to {n} documents.', {'n': limits.documentLimit}),
                          actionLabel: context.tr('See plans'), onAction: () => context.push('/more/settings/plans'));
                    }
                    return;
                  }
                }
                if (!mounted) return;
                setState(() => _saving = true);
                try {
                  if (d == null) {
                    await repo.add(
                      title: _title.text,
                      category: _category,
                      bytes: _bytes,
                      mimeType: _mimeFor(_ext),
                      extension: _ext,
                      issuedAt: _issued,
                      expiresAt: _expires,
                      familyMemberId: _member,
                      note: _note.text,
                    );
                  } else {
                    await repo.update(d.id,
                        title: _title.text,
                        category: _category,
                        issuedAt: _issued,
                        expiresAt: _expires,
                        familyMemberId: _member,
                        note: _note.text,
                        newBytes: _bytes,
                        newMimeType: _mimeFor(_ext),
                        newExtension: _ext);
                  }
                  await syncRemindersFromRef(ref);
                  if (context.mounted) Navigator.pop(context);
                } on DocumentTooLarge {
                  if (context.mounted) showSnack(context, context.tr('This file is larger than 25 MB.'));
                  if (mounted) setState(() => _saving = false);
                } catch (e) {
                  if (context.mounted) showError(context, e);
                  if (mounted) setState(() => _saving = false);
                }
              },
        child: Text(context.tr('Save')),
      ),
    ]);
  }
}
