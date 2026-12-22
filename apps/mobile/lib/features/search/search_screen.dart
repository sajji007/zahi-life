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
import '../health/health_book.dart';
import '../health/medical_records.dart';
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
  final bills = await (db.select(db.bills)..where((b) => b.deletedAt.isNull() & b.name.like(like))..limit(20)).get();
  for (final b in bills) {
    hits.add(SearchHit('Bill', b.name, '${fmt.money(b.amountMinor, b.currency)} · ${fmt.date(b.dueAt)}', (c, r) async => c.push('/more/finance/bills')));
  }
  final habits = await (db.select(db.habits)..where((h) => h.name.like(like))..limit(20)).get();
  for (final h in habits) {
    hits.add(SearchHit('Habit', h.name, null, (c, r) async => c.push('/more/habits')));
  }
  // Document titles only; opening the file still asks for the PIN.
  final docs = await (db.select(db.documents)..where((d) => d.deletedAt.isNull() & d.title.like(like))..limit(20)).get();
  for (final d in docs) {
    hits.add(SearchHit('Document', d.title, d.expiresAt == null ? null : fmt.date(d.expiresAt!), (c, r) async => c.push('/more/documents')));
  }
  return hits;
}

/// Doctors and medical records, which are kept outside the search tables.
List<SearchHit> searchHealth(HealthBook book, MedicalBook medical, String query, Fmt fmt) {
  final q = query.trim().toLowerCase();
  if (q.length < 2) return const [];
  bool hit(String? s) => s != null && s.toLowerCase().contains(q);
  return [
    for (final d in book.doctors)
      if (hit(d.name) || hit(d.specialty) || hit(d.clinic))
        SearchHit('Doctor', d.name, [d.specialty, d.clinic].whereType<String>().join(' · '), (c, r) async => c.push('/more/health')),
    for (final m in medical.list(query: q).take(20))
      SearchHit('Medical', m.title, fmt.date(m.date), (c, r) async => c.push('/more/health/records')),
  ];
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
              create: () async {
                final flags = await ref.read(flagsProvider.future);
                final book = flags.health ? await ref.read(healthBookProvider.future) : const HealthBook();
                final medical = flags.health && flags.medicalRecords ? await ref.read(medicalBookProvider.future) : const MedicalBook();
                return [...await searchEverything(db, _q, fmt), ...searchHealth(book, medical, _q, fmt)];
              },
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
