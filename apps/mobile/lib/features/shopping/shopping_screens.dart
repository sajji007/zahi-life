import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/money.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/live.dart';
import '../../shared/widgets.dart';
import '../../core/branding.dart';
import 'shopping_categories.dart';
import 'shop_sheet.dart';
import 'shopping_line.dart';
import 'shopping_repository.dart';
import '../../core/digits.dart';

class ShoppingListsScreen extends ConsumerWidget {
  const ShoppingListsScreen({super.key});

  Future<void> _newList(BuildContext context, WidgetRef ref, {bool template = false}) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(template ? c.tr('New template') : c.tr('New list')),
        content: TextField(controller: ctrl, autofocus: true, decoration: InputDecoration(labelText: c.tr('Name'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: Text(c.tr('Create'))),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    final id = await ref.read(shoppingRepoProvider).createList(name, isTemplate: template);
    if (context.mounted) context.push('/more/shopping/$id');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(shoppingRepoProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: ZAppBar(
          title: Text(context.tr('Shopping')),
          bottom: TabBar(tabs: [Tab(text: context.tr('Lists')), Tab(text: context.tr('Templates'))]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'shop_fab',
          onPressed: () => _newList(context, ref),
          icon: const Icon(Icons.add),
          label: Text(context.tr('New list')),
        ),
        body: TabBarView(children: [
          StreamWidget<List<ShoppingListRow>>(
            create: () => repo.watchLists(),
            builder: (context, lists) => lists.isEmpty
                ? EmptyState(icon: Icons.shopping_cart_outlined, text: context.tr('Make a list for the market, groceries or anything you need.'), actionLabel: context.tr('New list'), onAction: () => _newList(context, ref))
                : ListView(padding: const EdgeInsets.only(bottom: 96), children: [for (final l in lists) _ListTile(list: l)]),
          ),
          StreamWidget<List<ShoppingListRow>>(
            create: () => repo.watchLists(templates: true),
            builder: (context, lists) => ListView(padding: const EdgeInsets.only(bottom: 96), children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(context.tr('Templates are lists you reuse, like monthly grocery. Start a fresh copy whenever you shop.')),
              ),
              if (!lists.any((l) => l.name == 'Monthly grocery'))
                ListTile(
                  leading: const Icon(Icons.auto_awesome),
                  title: Text(context.tr('Add a monthly grocery template')),
                  subtitle: Text(context.tr('Atta, rice, daal, oil, sugar, tea and more')),
                  onTap: () => repo.createGroceryTemplate(),
                ),
              for (final l in lists)
                ListTile(
                  leading: const Icon(Icons.content_copy),
                  title: Text(context.tr(l.name)),
                  onTap: () => context.push('/more/shopping/${l.id}'),
                  trailing: FilledButton.tonal(
                    onPressed: () async {
                      final id = await repo.instantiate(l.id, name: '${context.tr(l.name)} ${ref.read(fmtProvider).shortDate(DateTime.now())}');
                      if (context.mounted) context.push('/more/shopping/$id');
                    },
                    child: Text(context.tr('Use')),
                  ),
                ),
              ListTile(leading: const Icon(Icons.add), title: Text(context.tr('New template')), onTap: () => _newList(context, ref, template: true)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ListTile extends ConsumerWidget {
  const _ListTile({required this.list});
  final ShoppingListRow list;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(shoppingRepoProvider);
    final db = ref.watch(databaseProvider);
    return StreamWidget<ListTotals>(
      create: () => liveQuery(db, {db.shoppingItems}, () => repo.totals(list.id)),
      builder: (context, t) => ListTile(
        leading: const Icon(Icons.list_alt),
        title: Text(context.tr(list.name)),
        subtitle: Text(context.tr('{done} of {total} bought', {'done': t.purchasedCount, 'total': t.itemCount})),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/more/shopping/${list.id}'),
      ),
    );
  }
}

class ShoppingListScreen extends ConsumerStatefulWidget {
  const ShoppingListScreen({super.key, required this.listId});
  final String listId;
  @override
  ConsumerState<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends ConsumerState<ShoppingListScreen> {
  final _add = TextEditingController();

  Future<void> _addItem() async {
    final text = _add.text.trim();
    if (text.isEmpty) return;
    // "2 kg sugar", "cheeni 2 kilo", or several items with commas.
    final repo = ref.read(shoppingRepoProvider);
    for (final line in parseShoppingText(text)) {
      await repo.addItem(widget.listId, line.name, quantity: line.quantity, unit: line.unit);
    }
    _add.clear();
  }

  Future<void> _record(ShoppingListRow list) async {
    final repo = ref.read(shoppingRepoProvider);
    final f = ref.read(fmtProvider);
    final pending = await repo.unrecordedPurchases(widget.listId);
    final total = pending.fold<int>(0, (s, i) => s + (i.actualMinor ?? 0));
    if (!mounted) return;
    if (pending.isEmpty || total <= 0) {
      showSnack(context, context.tr('Mark items as bought and enter their prices first.'));
      return;
    }
    final ok = await confirmDialog(context,
        title: context.tr('Add to expenses?'),
        body: context.tr('{count} bought items, total {amount}, will be saved as one expense. Items already recorded are skipped.',
            {'count': pending.length, 'amount': f.money(total)}));
    if (!ok) return;
    try {
      await repo.recordPurchasesAsExpense(widget.listId, currency: ref.read(settingsProvider).currency);
      if (mounted) showSnack(context, context.tr('Expense saved'));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(shoppingRepoProvider);
    final db = ref.watch(databaseProvider);
    final f = ref.watch(fmtProvider);
    return StreamWidget<ShoppingListRow?>(
      create: () => (db.select(db.shoppingLists)..where((l) => l.id.equals(widget.listId))).watchSingleOrNull(),
      builder: (context, list) {
        if (list == null) return Scaffold(appBar: ZAppBar(), body: EmptyState(icon: Icons.delete_outline, text: context.tr('This list was deleted.')));
        return Scaffold(
          appBar: ZAppBar(
            title: Text(context.tr(list.name)),
            actions: [
              IconButton(
                tooltip: context.tr('Share list'),
                icon: const Icon(Icons.share),
                onPressed: () async => SharePlus.instance.share(ShareParams(text: await repo.shareText(widget.listId))),
              ),
              PopupMenuButton<String>(
                onSelected: (v) async {
                  switch (v) {
                    case 'record':
                      await _record(list);
                    case 'rename':
                      final ctrl = TextEditingController(text: list.name);
                      final name = await showDialog<String>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: Text(c.tr('Rename list')),
                          content: TextField(controller: ctrl, autofocus: true),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('Cancel'))),
                            FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: Text(c.tr('Save'))),
                          ],
                        ),
                      );
                      if (name != null && name.trim().isNotEmpty) await repo.renameList(list.id, name.trim());
                    case 'archive':
                      await repo.archiveList(list.id, !list.isArchived);
                      if (context.mounted) context.pop();
                    case 'delete':
                      if (await confirmDialog(context, title: context.tr('Delete this list?'), danger: true, confirm: context.tr('Delete'))) {
                        await repo.deleteList(list.id);
                        if (context.mounted) context.pop();
                      }
                  }
                },
                itemBuilder: (c) => [
                  if (!list.isTemplate) PopupMenuItem(value: 'record', child: Text(c.tr('Add bought items to expenses'))),
                  PopupMenuItem(value: 'rename', child: Text(c.tr('Rename'))),
                  if (!list.isTemplate) PopupMenuItem(value: 'archive', child: Text(list.isArchived ? c.tr('Unarchive') : c.tr('Archive'))),
                  PopupMenuItem(value: 'delete', child: Text(c.tr('Delete'))),
                ],
              ),
            ],
          ),
          body: Column(children: [
            StreamWidget<ListTotals>(
              create: () => liveQuery(db, {db.shoppingItems}, () => repo.totals(widget.listId)),
              builder: (context, t) => t.itemCount == 0
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Row(children: [
                        Expanded(child: Text(context.tr('{done} of {total} bought', {'done': t.purchasedCount, 'total': t.itemCount}))),
                        if (t.estimatedMinor > 0) Text(context.tr('Estimate {amount}', {'amount': f.money(t.estimatedMinor)})),
                        if (t.actualMinor > 0) ...[const SizedBox(width: 12), Text(context.tr('Spent {amount}', {'amount': f.money(t.actualMinor)}))],
                      ]),
                    ),
            ),
            Expanded(
              child: StreamWidget<List<ShoppingItemRow>>(
                create: () => repo.watchItems(widget.listId),
                builder: (context, items) => items.isEmpty
                    ? EmptyState(icon: Icons.add_shopping_cart, text: context.tr('Type an item below, like "2 kg sugar".'))
                    : ListView(children: [
                        for (final g in _groups(items)) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
                            child: Row(children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(color: _catColor(g.$1), shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                g.$1 == '_done' ? context.tr('In the cart') : shoppingCategoryLabel(context.tr, g.$1),
                                style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800, color: _catColor(g.$1)),
                              ),
                              const SizedBox(width: 6),
                              Text('${g.$2.length}', style: Theme.of(context).textTheme.labelMedium),
                            ]),
                          ),
                          for (final i in g.$2) _itemTile(list, i, f),
                        ],
                      ]),
              ),
            ),
            _FrequentItems(listId: widget.listId, onAdd: (name) => ref.read(shoppingRepoProvider).addItem(widget.listId, name)),
            SafeArea(
              child: Padding(
                // room for the round mic button of the bottom bar
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 34),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _add,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addItem(),
                      decoration: InputDecoration(hintText: context.tr('Add item')),
                    ),
                  ),
                  IconButton.filled(onPressed: _addItem, icon: const Icon(Icons.add), tooltip: context.tr('Add')),
                ]),
              ),
            ),
          ]),
        );
      },
    );
  }

  Widget _itemTile(ShoppingListRow list, ShoppingItemRow i, Fmt f) {
    final repo = ref.read(shoppingRepoProvider);
    return Dismissible(
      key: ValueKey(i.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => repo.deleteItem(i.id),
      background: Container(color: Colors.red.shade400, alignment: AlignmentDirectional.centerEnd, padding: const EdgeInsets.all(16), child: const Icon(Icons.delete, color: Colors.white)),
      child: CheckboxListTile(
        controlAffinity: ListTileControlAffinity.leading,
        value: i.purchased,
        onChanged: list.isTemplate ? null : (v) => _toggle(i, v ?? false),
        title: Text(_label(i), style: i.purchased ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
        subtitle: Text([
          if (i.estimatedMinor != null) context.tr('Estimate {amount}', {'amount': f.money(i.estimatedMinor!)}),
          if (i.actualMinor != null) context.tr('Paid {amount}', {'amount': f.money(i.actualMinor!)}),
          if (i.transactionId != null) context.tr('Recorded'),
        ].join(' · ')),
        secondary: Row(mainAxisSize: MainAxisSize.min, children: [
          if (!i.purchased && (ref.watch(flagsProvider).value?.shopLinks ?? true))
            IconButton(
              tooltip: context.tr('Find online'),
              icon: const Icon(Icons.travel_explore),
              onPressed: () => showShopSheet(context, i.name),
            ),
          IconButton(
            tooltip: context.tr('Edit item'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _editItem(i),
          ),
        ]),
      ),
    );
  }

  /// Ticking an item asks for the price paid (optional), so the spend can be
  /// saved to expenses later without typing every price again.
  Future<void> _toggle(ShoppingItemRow i, bool bought) async {
    final repo = ref.read(shoppingRepoProvider);
    if (!bought || i.actualMinor != null) {
      await repo.setPurchased(i.id, bought);
      return;
    }
    final cur = ref.read(settingsProvider).currency;
    final c = TextEditingController(
        text: i.estimatedMinor == null ? '' : Money.toMajor(i.estimatedMinor!, cur).toString().replaceAll(RegExp(r'\.0$'), ''));
    final price = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(d.tr('Price paid for {item}?', {'item': i.name})),
        content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number, decoration: InputDecoration(hintText: d.tr('Leave empty to skip'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, ''), child: Text(d.tr('Skip'))),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: Text(d.tr('Save'))),
        ],
      ),
    );
    if (price == null) return; // dialog dismissed: leave the item as it was
    await repo.setPurchased(i.id, true, actualMinor: Money.parse(price, cur));
  }

  static List<(String, List<ShoppingItemRow>)> _groups(List<ShoppingItemRow> items) {
    final open = <String, List<ShoppingItemRow>>{};
    final done = <ShoppingItemRow>[];
    for (final i in items) {
      if (i.purchased) {
        done.add(i);
      } else {
        open.putIfAbsent(shoppingCategoryOrder.contains(i.category) ? i.category! : 'other', () => []).add(i);
      }
    }
    return [
      for (final c in shoppingCategoryOrder)
        if (open[c] case final l?) (c, l),
      if (done.isNotEmpty) ('_done', done),
    ];
  }

  static Color _catColor(String c) => switch (c) {
        'vegetables' => Brand.emerald,
        'fruit' => Brand.orange,
        'dairy' => Brand.sky,
        'meat' => Brand.rose,
        'grocery' => Brand.amber,
        'bakery' => const Color(0xFFB45309),
        'drinks' => Brand.teal,
        'household' => Brand.indigo,
        'personal' => Brand.pink,
        'medicine' => Brand.purple,
        'baby' => const Color(0xFFDB2777),
        '_done' => Colors.grey,
        _ => Brand.royalBlue,
      };

  String _label(ShoppingItemRow i) {
    final q = i.quantity == i.quantity.roundToDouble() ? i.quantity.toInt().toString() : i.quantity.toString();
    final showQ = i.quantity != 1 || i.unit != null;
    return showQ ? '$q${i.unit == null ? '' : ' ${i.unit}'} ${i.name}' : i.name;
  }

  Future<void> _editItem(ShoppingItemRow i) async {
    final cur = ref.read(settingsProvider).currency;
    String plain(int? m) => m == null ? '' : Money.toMajor(m, cur).toString().replaceAll(RegExp(r'\.0$'), '');
    final name = TextEditingController(text: i.name);
    final qty = TextEditingController(text: i.quantity.toString().replaceAll(RegExp(r'\.0$'), ''));
    final unit = TextEditingController(text: i.unit ?? '');
    final est = TextEditingController(text: plain(i.estimatedMinor));
    final act = TextEditingController(text: plain(i.actualMinor));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.tr('Edit item')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: InputDecoration(labelText: c.tr('Item'))),
            Row(children: [
              Expanded(child: TextField(controller: qty, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: c.tr('Quantity')))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: unit, decoration: InputDecoration(labelText: c.tr('Unit')))),
            ]),
            TextField(controller: est, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: c.tr('Estimated price'))),
            TextField(controller: act, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: c.tr('Price paid'))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.tr('Save'))),
        ],
      ),
    );
    if (ok != true) return;
    final q = readDouble(qty.text);
    if (name.text.trim().isEmpty || q == null || q <= 0) {
      if (mounted) showSnack(context, context.tr('Please check the values you entered.'));
      return;
    }
    await ref.read(shoppingRepoProvider).updateItem(i.copyWith(
          name: name.text.trim(),
          quantity: q,
          unit: Value(unit.text.trim().isEmpty ? null : unit.text.trim()),
          estimatedMinor: Value(Money.parse(est.text, cur)),
          actualMinor: Value(Money.parse(act.text, cur)),
          purchased: act.text.trim().isNotEmpty ? true : i.purchased,
        ));
  }
}

/// Chips for the items the user buys most, so a weekly list takes a few taps.
class _FrequentItems extends ConsumerWidget {
  const _FrequentItems({required this.listId, required this.onAdd});
  final String listId;
  final Future<String> Function(String name) onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final repo = ref.watch(shoppingRepoProvider);
    return StreamWidget<List<String>>(
      create: () => liveQuery(db, {db.shoppingItems}, () => repo.frequentItems(listId)),
      builder: (context, names) => names.isEmpty
          ? const SizedBox.shrink()
          : SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                children: [
                  Center(child: Text(context.tr('Often bought:'), style: Theme.of(context).textTheme.labelMedium)),
                  const SizedBox(width: 6),
                  for (final n in names)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        avatar: const Icon(Icons.add, size: 16),
                        label: Text(n),
                        onPressed: () => onAdd(n),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
