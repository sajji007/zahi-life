import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../shared/depth.dart';
import '../../localization/l10n.dart';
import '../monetization/ads.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modules = ref.watch(enabledModulesProvider).where((m) => m.route.startsWith('/more/')).toList();
    final large = ref.watch(settingsProvider).effectiveLargeIcons;
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('More'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        GridView.count(
          crossAxisCount: large ? 2 : 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: large ? 1.3 : 0.95,
          children: [
            for (final m in modules)
              Tile3D(
                icon: m.icon,
                label: context.tr(m.title),
                color: Brand.accentFor(m.key),
                large: large,
                onTap: () => context.push(m.route),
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
