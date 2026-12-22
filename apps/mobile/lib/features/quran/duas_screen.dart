import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../localization/l10n.dart';
import '../../shared/widgets.dart';
import 'quran_duas.dart';
import 'quran_screens.dart' show TanzilAttribution, quranProgressProvider, quranTextProvider, QuranProgress;

const _green = Color(0xFF0F766E);

class DuasScreen extends ConsumerStatefulWidget {
  const DuasScreen({super.key});
  @override
  ConsumerState<DuasScreen> createState() => _DuasScreenState();
}

class _DuasScreenState extends ConsumerState<DuasScreen> {
  String? _group;

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(flagsProvider).value?.duas ?? true;
    final async = ref.watch(quranTextProvider);
    final text = async.value;
    final size = (ref.watch(quranProgressProvider).value ?? const QuranProgress()).fontSize;
    final t = Theme.of(context);
    Widget page(Widget body) => Scaffold(appBar: ZAppBar(title: Text(context.tr('Duas from the Quran'))), body: body);
    if (!on) return page(EmptyState(icon: Icons.lock_outline, text: context.tr('This section is switched off for now.')));
    if (async.isLoading) return page(const Center(child: CircularProgressIndicator()));
    if (text == null) {
      return page(EmptyState(icon: Icons.menu_book, text: context.tr('The Quran text is not included in this build.')));
    }
    final all = quranDuas((s) => context.tr(s));
    final groups = <String>{for (final d in all) d.group}.toList();
    final list = [for (final d in all) if (_group == null || d.group == _group) d];
    return page(ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
        child: Row(children: [
          ChoiceChip(label: Text(context.tr('All')), selected: _group == null, onSelected: (_) => setState(() => _group = null)),
          for (final g in groups)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 8),
              child: ChoiceChip(label: Text(g), selected: _group == g, onSelected: (_) => setState(() => _group = g)),
            ),
        ]),
      ),
      for (final d in list)
        SectionCard(
          title: d.title,
          accent: _green,
          action: IconButton(
            tooltip: context.tr('Share'),
            icon: const Icon(Icons.share_outlined),
            onPressed: () => SharePlus.instance.share(ShareParams(text: '${d.arabic(text)}\n\n${d.meaning}\n(${d.reference})')),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(d.arabic(text),
                textDirection: TextDirection.rtl, textAlign: TextAlign.right, style: TextStyle(fontSize: size * 0.9, height: 2)),
            const Divider(height: 20),
            Text(d.meaning, style: t.textTheme.bodyLarge),
            const SizedBox(height: 6),
            Text(d.reference, textDirection: TextDirection.ltr, style: t.textTheme.bodySmall),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Text(
          context.tr('The Arabic is shown as whole ayat, unchanged. The meaning is in simple words, not a full translation; check a translation you trust.'),
          style: t.textTheme.bodySmall,
        ),
      ),
      const TanzilAttribution(),
    ]));
  }
}
