import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../services/speech_service.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../security/lock_screen.dart';
import 'notes_repository.dart';
import '../assistant/voice_language.dart';

const _moods = ['😀', '🙂', '😐', '😔', '😢', '😠'];

class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});
  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  NoteView _view = NoteView.all;
  String _query = '';
  String? _folder;

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(notesRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: ZAppBar(
          title: Text(context.tr('Notes')),
          bottom: TabBar(tabs: [Tab(text: context.tr('Notes')), Tab(text: context.tr('Diary'))]),
        ),
        floatingActionButton: Builder(
          builder: (c) => FloatingActionButton(
            tooltip: c.tr('Add'),
            onPressed: () {
              if (DefaultTabController.of(c).index == 1) {
                openDiaryEditor(c);
              } else {
                openNoteEditor(c);
              }
            },
            child: const Icon(Icons.add),
          ),
        ),
        body: TabBarView(children: [
          Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: context.tr('Search notes'), isDense: true),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                for (final v in NoteView.values)
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: ChoiceChip(
                      label: Text(context.tr(switch (v) {
                        NoteView.all => 'All',
                        NoteView.pinned => 'Pinned',
                        NoteView.favorites => 'Favourites',
                        NoteView.archived => 'Archived',
                        NoteView.trash => 'Trash',
                      })),
                      selected: _view == v,
                      onSelected: (_) => setState(() => _view = v),
                    ),
                  ),
                FutureWidget<List<String>>(
                  create: repo.folders,
                  keys: [_view],
                  builder: (c, folders) => folders.isEmpty
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.all(4),
                          child: DropdownButton<String?>(
                            value: _folder,
                            hint: Text(c.tr('Folder')),
                            underline: const SizedBox.shrink(),
                            items: [
                              DropdownMenuItem(value: null, child: Text(c.tr('All folders'))),
                              for (final f in folders) DropdownMenuItem(value: f, child: Text(f)),
                            ],
                            onChanged: (v) => setState(() => _folder = v),
                          ),
                        ),
                ),
              ]),
            ),
            if (_view == NoteView.trash)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(context.tr('Notes in the trash are deleted for good after 30 days.'), style: Theme.of(context).textTheme.bodySmall),
              ),
            Expanded(
              child: StreamWidget<List<NoteRow>>(
                keys: [_view, _query, _folder],
                create: () => repo.watch(view: _view, query: _query, folder: _folder),
                builder: (c, notes) => notes.isEmpty
                    ? EmptyState(icon: Icons.sticky_note_2_outlined, text: c.tr('No notes here yet.'))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 88),
                        itemCount: notes.length,
                        itemBuilder: (c, i) => _NoteTile(note: notes[i], trash: _view == NoteView.trash, fmt: fmt),
                      ),
              ),
            ),
          ]),
          const _DiaryList(),
        ]),
      ),
    );
  }
}

String _preview(NoteRow n) {
  if (n.locked) return '🔒';
  if (n.kind == 'checklist') {
    final items = ChecklistItem.decode(n.body);
    final done = items.where((e) => e.done).length;
    return '☑ $done/${items.length}  ${items.take(3).map((e) => e.text).join(', ')}';
  }
  return n.body.replaceAll('\n', ' ');
}

class _NoteTile extends ConsumerWidget {
  const _NoteTile({required this.note, required this.trash, required this.fmt});
  final NoteRow note;
  final bool trash;
  final Fmt fmt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(notesRepoProvider);
    final tile = ListTile(
      leading: Icon(note.kind == 'checklist' ? Icons.checklist : Icons.notes,
          color: note.pinned ? Theme.of(context).colorScheme.primary : null),
      title: Text(note.title.isEmpty ? context.tr('Untitled') : note.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [_preview(note), if (note.tags.isNotEmpty) note.tags.split(',').map((t) => '#$t').join(' ')]
            .where((s) => s.isNotEmpty)
            .join('\n'),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: trash
          ? Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: context.tr('Restore'),
                icon: const Icon(Icons.restore_from_trash),
                onPressed: () => repo.restoreFromTrash(note.id),
              ),
              IconButton(
                tooltip: context.tr('Delete for good'),
                icon: const Icon(Icons.delete_forever),
                onPressed: () async {
                  if (await confirmDialog(context, title: context.tr('Delete this note for good?'), danger: true)) {
                    await repo.deleteForever(note.id);
                  }
                },
              ),
            ])
          : Row(mainAxisSize: MainAxisSize.min, children: [
              if (note.favorite) const Icon(Icons.star, size: 18),
              if (note.pinned) const Icon(Icons.push_pin, size: 18),
              const SizedBox(width: 4),
              Text(fmt.shortDate(note.updatedAt), style: Theme.of(context).textTheme.bodySmall),
            ]),
      onTap: trash
          ? null
          : () async {
              if (note.locked && !await unlockOnce(context, ref)) return;
              if (context.mounted) openNoteEditor(context, note: note);
            },
    );
    if (trash) return tile;
    return Dismissible(
      key: ValueKey(note.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Theme.of(context).colorScheme.errorContainer,
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsetsDirectional.only(end: 24),
        child: const Icon(Icons.delete_outline),
      ),
      onDismissed: (_) async {
        await repo.moveToTrash(note.id);
        if (context.mounted) {
          showSnack(context, context.tr('Moved to trash'),
              actionLabel: context.tr('Undo'), onAction: () => repo.restoreFromTrash(note.id));
        }
      },
      child: tile,
    );
  }
}

Future<void> openNoteEditor(BuildContext context, {NoteRow? note, String? initialText}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => NoteEditor(note: note, initialText: initialText)));

class NoteEditor extends ConsumerStatefulWidget {
  const NoteEditor({super.key, this.note, this.initialText});
  final NoteRow? note;
  final String? initialText;
  @override
  ConsumerState<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends ConsumerState<NoteEditor> {
  late final _title = TextEditingController(text: widget.note?.title ?? '');
  late final _body = TextEditingController(
      text: widget.note == null ? (widget.initialText ?? '') : (widget.note!.kind == 'checklist' ? '' : widget.note!.body));
  late final _folder = TextEditingController(text: widget.note?.folder ?? '');
  late final _tags = TextEditingController(text: (widget.note?.tags ?? '').replaceAll(',', ', '));
  late String _kind = widget.note?.kind ?? 'text';
  late List<ChecklistItem> _items =
      widget.note?.kind == 'checklist' ? ChecklistItem.decode(widget.note!.body) : <ChecklistItem>[];
  late bool _pinned = widget.note?.pinned ?? false;
  late bool _favorite = widget.note?.favorite ?? false;
  late bool _locked = widget.note?.locked ?? false;
  bool _listening = false;
  late final SpeechService _speech;
  String? _id;

  @override
  void initState() {
    super.initState();
    _id = widget.note?.id;
    _speech = ref.read(speechServiceProvider);
  }

  @override
  void dispose() {
    if (_listening) _speech.cancel();
    super.dispose();
  }

  String get _bodyText => _kind == 'checklist' ? ChecklistItem.encode(_items) : _body.text;

  Future<bool> _save() async {
    final hasContent = _title.text.trim().isNotEmpty ||
        (_kind == 'checklist' ? _items.isNotEmpty : _body.text.trim().isNotEmpty);
    if (!hasContent) return true;
    try {
      _id = await ref.read(notesRepoProvider).save(
            id: _id,
            title: _title.text,
            body: _bodyText,
            kind: _kind,
            folder: _folder.text,
            tags: _tags.text.split(','),
            pinned: _pinned,
            favorite: _favorite,
            locked: _locked,
          );
      return true;
    } catch (e) {
      if (mounted) showError(context, e);
      return false;
    }
  }

  void _toggleKind() {
    setState(() {
      if (_kind == 'text') {
        _items = _body.text.split('\n').where((l) => l.trim().isNotEmpty).map((l) => ChecklistItem(l.trim(), false)).toList();
        _kind = 'checklist';
      } else {
        _body.text = _items.map((e) => e.text).join('\n');
        _kind = 'text';
      }
    });
  }

  Future<void> _dictate() async {
    final speech = _speech;
    if (_listening) {
      await speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    try {
      final choice = await ref.read(voiceLanguageProvider.future);
      final locale = await speech.localeFor(resolveVoiceLanguage(choice, ref.read(settingsProvider).language));
      if (!mounted) return;
      final before = _body.text;
      setState(() => _listening = true);
      await speech.listen(
        localeId: locale,
        onText: (t, isFinal) {
          if (!mounted) return;
          setState(() {
            if (_kind == 'checklist') {
              if (isFinal && t.trim().isNotEmpty) _items = [..._items, ChecklistItem(t.trim(), false)];
            } else {
              _body.text = before.isEmpty ? t : '$before $t';
            }
            if (isFinal) _listening = false;
          });
        },
        onEnd: (_) {
          if (mounted && _listening) setState(() => _listening = false);
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() => _listening = false);
        showSnack(context, context.tr('Voice input is not available on this device.'));
      }
    }
  }

  Future<void> _addItem() async {
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.tr('Add item')),
        content: TextField(controller: ctrl, autofocus: true, onSubmitted: (v) => Navigator.pop(c, v)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: Text(c.tr('Add'))),
        ],
      ),
    );
    if (text != null && text.trim().isNotEmpty) setState(() => _items = [..._items, ChecklistItem(text.trim(), false)]);
  }

  Future<void> _toggleLock() async {
    final hasPin = await ref.read(securityServiceProvider).hasPin();
    if (!_locked && !hasPin && mounted) {
      showSnack(context, context.tr('Set a PIN in Settings > Security so locked notes ask for it.'));
    }
    setState(() => _locked = !_locked);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _save() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: ZAppBar(
          actions: [
            IconButton(
              tooltip: context.tr('Pin'),
              icon: Icon(_pinned ? Icons.push_pin : Icons.push_pin_outlined),
              onPressed: () => setState(() => _pinned = !_pinned),
            ),
            IconButton(
              tooltip: context.tr('Favourite'),
              icon: Icon(_favorite ? Icons.star : Icons.star_border),
              onPressed: () => setState(() => _favorite = !_favorite),
            ),
            IconButton(
              tooltip: _locked ? context.tr('Unlock note') : context.tr('Lock note'),
              icon: Icon(_locked ? Icons.lock : Icons.lock_open),
              onPressed: _toggleLock,
            ),
            PopupMenuButton<String>(
              onSelected: (v) async {
                final repo = ref.read(notesRepoProvider);
                switch (v) {
                  case 'kind':
                    _toggleKind();
                  case 'share':
                    final text = [_title.text, _kind == 'checklist' ? _items.map((e) => '${e.done ? '☑' : '☐'} ${e.text}').join('\n') : _body.text]
                        .where((s) => s.trim().isNotEmpty)
                        .join('\n\n');
                    if (_locked && !await confirmDialog(context, title: context.tr('Share a locked note?'), body: context.tr('The text will leave the app.'))) {
                      return;
                    }
                    await SharePlus.instance.share(ShareParams(text: text));
                  case 'archive':
                    if (await _save() && _id != null) {
                      await repo.setFlags(_id!, archived: !(widget.note?.isArchived ?? false));
                      if (context.mounted) Navigator.of(context).pop();
                    }
                  case 'delete':
                    if (_id != null) await repo.moveToTrash(_id!);
                    _id = null;
                    _title.clear();
                    _body.clear();
                    _items = [];
                    if (context.mounted) Navigator.of(context).pop();
                }
              },
              itemBuilder: (c) => [
                PopupMenuItem(value: 'kind', child: Text(_kind == 'text' ? c.tr('Turn into checklist') : c.tr('Turn into text'))),
                PopupMenuItem(value: 'share', child: Text(c.tr('Share'))),
                PopupMenuItem(value: 'archive', child: Text(widget.note?.isArchived ?? false ? c.tr('Unarchive') : c.tr('Archive'))),
                PopupMenuItem(value: 'delete', child: Text(c.tr('Move to trash'))),
              ],
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.small(
          tooltip: context.tr('Dictate'),
          onPressed: _dictate,
          child: Icon(_listening ? Icons.stop : Icons.mic),
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), children: [
          TextField(
            controller: _title,
            style: Theme.of(context).textTheme.titleLarge,
            decoration: InputDecoration(hintText: context.tr('Title'), border: InputBorder.none),
          ),
          if (_kind == 'text')
            TextField(
              controller: _body,
              minLines: 8,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              decoration: InputDecoration(hintText: context.tr('Write your note'), border: InputBorder.none),
            )
          else ...[
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              onReorderItem: (a, b) => setState(() {
                final it = _items.removeAt(a);
                _items.insert(b, it);
              }),
              children: [
                for (var i = 0; i < _items.length; i++)
                  CheckboxListTile(
                    key: ValueKey('$i${_items[i].text}'),
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _items[i].done,
                    title: Text(_items[i].text,
                        style: _items[i].done ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
                    secondary: IconButton(
                      tooltip: context.tr('Remove'),
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _items = [..._items]..removeAt(i)),
                    ),
                    onChanged: (v) => setState(() => _items = [
                          for (var j = 0; j < _items.length; j++)
                            j == i ? ChecklistItem(_items[j].text, v ?? false) : _items[j]
                        ]),
                  ),
              ],
            ),
            TextButton.icon(onPressed: _addItem, icon: const Icon(Icons.add), label: Text(context.tr('Add item'))),
          ],
          const Divider(),
          TextField(controller: _folder, decoration: InputDecoration(labelText: context.tr('Folder'), isDense: true)),
          const SizedBox(height: 8),
          TextField(
            controller: _tags,
            decoration: InputDecoration(labelText: context.tr('Tags (comma separated)'), isDense: true),
          ),
        ]),
      ),
    );
  }
}

// ---- diary ------------------------------------------------------------------

class _DiaryList extends ConsumerWidget {
  const _DiaryList();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(notesRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return StreamWidget<List<DiaryEntryRow>>(
      create: repo.watchDiary,
      builder: (c, entries) => entries.isEmpty
          ? EmptyState(icon: Icons.menu_book_outlined, text: c.tr('Your diary is private and stays on this phone.'))
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 88),
              itemCount: entries.length,
              itemBuilder: (c, i) {
                final e = entries[i];
                return ListTile(
                  leading: Text(e.mood ?? '📖', style: const TextStyle(fontSize: 24)),
                  title: Text(e.title?.isNotEmpty ?? false ? e.title! : fmt.weekdayDate(e.entryDate)),
                  subtitle: Text(e.locked ? fmt.date(e.entryDate) : e.body, maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () async {
                    if (e.locked && !await unlockOnce(c, ref)) return;
                    if (c.mounted) openDiaryEditor(c, entry: e);
                  },
                );
              },
            ),
    );
  }
}

Future<void> openDiaryEditor(BuildContext context, {DiaryEntryRow? entry}) =>
    showFormSheet(context, (c) => _DiaryForm(entry: entry));

class _DiaryForm extends ConsumerStatefulWidget {
  const _DiaryForm({this.entry});
  final DiaryEntryRow? entry;
  @override
  ConsumerState<_DiaryForm> createState() => _DiaryFormState();
}

class _DiaryFormState extends ConsumerState<_DiaryForm> {
  late DateTime _date = widget.entry?.entryDate ?? DateTime.now();
  late final _title = TextEditingController(text: widget.entry?.title ?? '');
  late final _body = TextEditingController(text: widget.entry?.body ?? '');
  late String? _mood = widget.entry?.mood;

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final repo = ref.read(notesRepoProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.entry == null ? context.tr('New diary entry') : context.tr('Diary entry'), style: Theme.of(context).textTheme.titleLarge),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event),
        title: Text(fmt.date(_date)),
        onTap: () async {
          final d = await pickDateTime(context, initial: _date, withTime: false, first: DateTime(2000));
          if (d != null) setState(() => _date = d);
        },
      ),
      Wrap(spacing: 4, children: [
        for (final m in _moods)
          ChoiceChip(label: Text(m, style: const TextStyle(fontSize: 20)), selected: _mood == m, onSelected: (s) => setState(() => _mood = s ? m : null)),
      ]),
      TextField(controller: _title, decoration: InputDecoration(labelText: context.tr('Title (optional)'))),
      TextField(controller: _body, minLines: 5, maxLines: 12, decoration: InputDecoration(labelText: context.tr('How was your day?'))),
      const SizedBox(height: 16),
      Row(children: [
        if (widget.entry != null)
          TextButton(
            onPressed: () async {
              if (await confirmDialog(context, title: context.tr('Delete this entry?'), danger: true)) {
                await repo.deleteDiary(widget.entry!.id);
                if (context.mounted) Navigator.pop(context);
              }
            },
            child: Text(context.tr('Delete')),
          ),
        const Spacer(),
        FilledButton(
          onPressed: () async {
            if (_body.text.trim().isEmpty) {
              showSnack(context, context.tr('Write something first.'));
              return;
            }
            await repo.saveDiary(id: widget.entry?.id, date: _date, title: _title.text.trim().isEmpty ? null : _title.text.trim(), body: _body.text, mood: _mood);
            if (context.mounted) Navigator.pop(context);
          },
          child: Text(context.tr('Save')),
        ),
      ]),
    ]);
  }
}
