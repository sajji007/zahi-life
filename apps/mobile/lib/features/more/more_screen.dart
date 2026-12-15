import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../localization/l10n.dart';
import '../monetization/ads.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modules = ref.watch(enabledModulesProvider).where((m) => m.route.startsWith('/more/')).toList();
    final large = ref.watch(settingsProvider).effectiveLargeIcons;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('More'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        GridView.count(
          crossAxisCount: large ? 2 : 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: large ? 1.3 : 1,
          children: [
            for (final m in modules)
              Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => context.push(m.route),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(m.icon, size: large ? 40 : 30, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(height: 8),
                      Text(context.tr(m.title), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        ListTile(leading: const Icon(Icons.apps), title: Text(context.tr('Add or remove modules')), onTap: () => context.push('/more/settings/modules')),
        ListTile(leading: const Icon(Icons.search), title: Text(context.tr('Search everything')), onTap: () => context.push('/search')),
        ListTile(leading: const Icon(Icons.settings_outlined), title: Text(context.tr('Settings')), onTap: () => context.push('/more/settings')),
        ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: Text(context.tr('Backup and restore')),
            onTap: () => context.push('/more/settings/backup')),
        const SizedBox(height: 8),
        const AdSlot(placement: 'more'),
      ]),
    );
  }
}
