import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../finance/finance_screens.dart';
import '../notes/notes_screens.dart';
import '../reminders/reminders_screen.dart';
import '../security/lock_screen.dart';
import '../tasks/planner_screen.dart';

class SearchHit {
  SearchHit(this.kind, this.title, this.subtitle, this.open);
  final String kind;
  final String title;
  final String? subtitle;
  final Future<void> Function(BuildContext, WidgetRef) open;
}

/// Local search across modules. Locked note bodies are never searched.
Future<List<SearchHit>> searchEverything(AppDatabase db, String query, Fmt fmt) async {
  final q = query.trim();
  if (q.length < 2) return [];
  final like = '%$q%';
  final hits = <SearchHit>[];
  final tasks = await (db.select(db.tasks)
        ..where((t) => t.deletedAt.isNull() & (t.title.like(like) | t.notes.like(like)))
        ..limit(20))
      .get();
  for (final t in tasks) {
    hits.add(SearchHit('Task', t.title, t.dueAt == null ? null : fmt.date(t.dueAt!), (c, r) => showTaskSheet(c, r, existing: t)));
  }
  final notes = await (db.select(db.notes)
        ..where((n) => n.deletedAt.isNull() & (n.title.like(like) | (n.locked.equals(false) & n.body.like(like)) | n.tags.like(like)))
        ..limit(20))
      .get();
  for (final n in notes) {
    hits.add(SearchHit('Note', n.title.isEmpty ? '…' : n.title, n.locked ? '🔒' : null, (c, r) async {
      if (n.locked && !await unlockOnce(c, r)) return;
      if (c.mounted) await openNoteEditor(c, note: n);
    }));
  }
  final rems = await (db.select(db.reminders)
        ..where((x) => x.deletedAt.isNull() & (x.title.like(like) | x.notes.like(like)))
        ..limit(20))
      .get();
  for (final x in rems) {
    hits.add(SearchHit('Reminder', x.title, x.nextOccurrenceAt == null ? null : fmt.dateTime(x.nextOccurrenceAt!),
        (c, r) => showReminderSheet(c, r, existing: x)));
  }
  final txns = await (db.select(db.transactions)
        ..where((t) => t.deletedAt.isNull() & (t.note.like(like) | t.payee.like(like)))
        ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)])
        ..limit(20))
      .get();
  for (final t in txns) {
    hits.add(SearchHit(t.kind == 'expense' ? 'Expense' : 'Income', t.note ?? t.payee ?? '', '${fmt.money(t.amountMinor, t.currency)} · ${fmt.date(t.occurredAt)}',
        (c, r) => showTransactionSheet(c, r, existing: t)));
  }
  final items = await (db.select(db.shoppingItems)..where((i) => i.name.like(like))..limit(20)).get();
  for (final i in items) {
    hits.add(SearchHit('Shopping', i.name, null, (c, r) async => c.push('/more/shopping/${i.listId}')));
  }
  final debts = await (db.select(db.debts)..where((d) => d.deletedAt.isNull() & (d.personName.like(like) | d.note.like(like)))..limit(20)).get();
  for (final d in debts) {
    hits.add(SearchHit('Debt', d.personName, fmt.money(d.amountMinor, d.currency), (c, r) async => c.push('/more/finance/debts')));
  }
  return hits;
}

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initial});
  final String? initial;
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final _ctrl = TextEditingController(text: widget.initial ?? '');
  late String _q = widget.initial ?? '';

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);
    final fmt = ref.watch(fmtProvider);
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _ctrl,
          autofocus: widget.initial == null,
          decoration: InputDecoration(hintText: context.tr('Search tasks, notes, money, reminders'), border: InputBorder.none),
          onChanged: (v) => setState(() => _q = v),
        ),
      ),
      body: _q.trim().length < 2
          ? EmptyState(icon: Icons.search, text: context.tr('Type at least two letters.'))
          : FutureWidget<List<SearchHit>>(
              keys: [_q],
              create: () => searchEverything(db, _q, fmt),
              builder: (c, hits) => hits.isEmpty
                  ? EmptyState(icon: Icons.search_off, text: c.tr('Nothing found for "{q}".', {'q': _q.trim()}))
                  : ListView(children: [
                      for (final h in hits)
                        ListTile(
                          leading: Chip(label: Text(c.tr(h.kind)), visualDensity: VisualDensity.compact),
                          title: Text(h.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: h.subtitle == null ? null : Text(h.subtitle!),
                          onTap: () => h.open(c, ref),
                        ),
                    ]),
            ),
    );
  }
}
