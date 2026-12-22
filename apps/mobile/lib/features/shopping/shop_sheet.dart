import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/branding.dart';
import '../../localization/l10n.dart';
import '../../shared/widgets.dart';
import 'shop_links.dart';

/// Lets the user look for [item] in an online shop. Only the item's name goes
/// to the shop, in the phone's browser or the shop's own app.
Future<void> showShopSheet(BuildContext context, String item) =>
    showFormSheet<void>(context, (_) => _ShopSheet(item: item));

class _ShopSheet extends ConsumerStatefulWidget {
  const _ShopSheet({required this.item});
  final String item;
  @override
  ConsumerState<_ShopSheet> createState() => _ShopSheetState();
}

class _ShopSheetState extends ConsumerState<_ShopSheet> {
  final _name = TextEditingController(), _url = TextEditingController();
  bool _adding = false;
  bool _bad = false;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _open(ShopLink s) async {
    var ok = false;
    try {
      ok = await launchUrl(s.uriFor(widget.item), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) showSnack(context, context.tr('Could not open this link.'));
  }

  Future<void> _add() async {
    final ok = await ref.read(shopLinksProvider.notifier).add(_name.text, _url.text);
    if (!mounted) return;
    setState(() {
      _bad = !ok;
      if (ok) {
        _adding = false;
        _name.clear();
        _url.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final shops = ref.watch(shopLinksProvider).value ?? builtInShops;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('Find "{item}" online', {'item': widget.item}), style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 4),
      Text(context.tr('Only the item name is sent to the shop you pick. Zahi Life does not sell anything and takes no payment.'),
          style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      for (final s in shops)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.storefront_outlined, color: Brand.pink),
          title: Text(s.name),
          trailing: s.builtIn
              ? const Icon(Icons.open_in_new, size: 20)
              : IconButton(
                  tooltip: context.tr('Delete'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => ref.read(shopLinksProvider.notifier).remove(s.id),
                ),
          onTap: () => _open(s),
        ),
      if (!_adding)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
              onPressed: () => setState(() => _adding = true), icon: const Icon(Icons.add), label: Text(context.tr('Add your own shop'))),
        )
      else ...[
        const SizedBox(height: 8),
        TextField(controller: _name, decoration: InputDecoration(labelText: context.tr('Shop name'))),
        const SizedBox(height: 12),
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          autocorrect: false,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: context.tr('Website address'),
            helperText: context.tr('If the shop has a search link, put {q} where the item name goes.', {'q': '{q}'}),
            helperMaxLines: 3,
            errorText: _bad ? context.tr('Write a name and a correct website address.') : null,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _add, child: Text(context.tr('Save'))),
      ],
    ]);
  }
}
