import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../localization/l10n.dart';
import '../../shared/widgets.dart';
import 'quran_text.dart';

const _green = Color(0xFF0F766E);

/// The bundled Tanzil text, or null when this build does not include it.
final quranTextProvider = FutureProvider<QuranText?>((ref) async {
  try {
    return parseTanzil(await rootBundle.loadString(quranAsset));
  } catch (_) {
    return null;
  }
});

class QuranProgress {
  const QuranProgress({this.surah, this.ayah, this.fontSize = 28});
  final int? surah, ayah;
  final double fontSize;

  Map<String, Object?> toJson() => {'surah': surah, 'ayah': ayah, 'fontSize': fontSize};

  static QuranProgress fromJson(Object? m) {
    if (m is! Map) return const QuranProgress();
    final s = m['surah'], a = m['ayah'], f = m['fontSize'];
    final okS = s is int && s >= 1 && s <= 114;
    final okA = okS && a is int && a >= 1 && a <= ayahCounts[s - 1];
    return QuranProgress(
      surah: okS ? s : null,
      ayah: okA ? a : null,
      fontSize: f is num ? f.toDouble().clamp(18, 48) : 28,
    );
  }
}

class QuranProgressNotifier extends AsyncNotifier<QuranProgress> {
  static const key = 'quran_progress';
  @override
  Future<QuranProgress> build() async {
    final raw = await ref.read(settingsRepoProvider).getRaw(key);
    try {
      return QuranProgress.fromJson(raw == null ? null : jsonDecode(raw));
    } catch (_) {
      return const QuranProgress();
    }
  }

  Future<void> save(QuranProgress p) async {
    state = AsyncData(p);
    await ref.read(settingsRepoProvider).setRaw(key, jsonEncode(p.toJson()));
  }
}

final quranProgressProvider = AsyncNotifierProvider<QuranProgressNotifier, QuranProgress>(QuranProgressNotifier.new);

/// Tanzil's terms ask for the source and a link to tanzil.net.
class TanzilAttribution extends StatelessWidget {
  const TanzilAttribution({super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(children: [
          Text(context.tr('Quran text: Tanzil Project, used without any change.'),
              textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
          TextButton(
            onPressed: () => launchUrl(Uri.parse('https://tanzil.net'), mode: LaunchMode.externalApplication),
            child: const Text('tanzil.net'),
          ),
        ]),
      );
}

Widget _unavailable(BuildContext context, String text) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );

class QuranScreen extends ConsumerStatefulWidget {
  const QuranScreen({super.key});
  @override
  ConsumerState<QuranScreen> createState() => _QuranScreenState();
}

class _QuranScreenState extends ConsumerState<QuranScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(flagsProvider).value?.quran ?? false;
    final text = ref.watch(quranTextProvider);
    final progress = ref.watch(quranProgressProvider).value ?? const QuranProgress();
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Quran'))),
      body: !on
          ? _unavailable(context, context.tr('The Quran section is switched off for now.'))
          : text.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => _unavailable(context, context.tr('The Quran text is not included in this build.')),
              data: (q) {
                if (q == null) return _unavailable(context, context.tr('The Quran text is not included in this build.'));
                final list = searchSurahs(_q);
                return ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
                  if (progress.surah != null)
                    SectionCard(
                      title: context.tr('Continue reading'),
                      icon: Icons.bookmark_outline,
                      accent: _green,
                      onTap: () => context.push('/more/islam/quran/${progress.surah}?ayah=${progress.ayah ?? 1}'),
                      child: Text(context.tr('{surah}, ayah {n}', {
                        'surah': surahNamesLatin[progress.surah! - 1],
                        'n': progress.ayah ?? 1,
                      })),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: TextField(
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: context.tr('Surah name or number'),
                      ),
                      onChanged: (v) => setState(() => _q = v),
                    ),
                  ),
                  for (final s in list)
                    ListTile(
                      leading: CircleAvatar(
                        backgroundColor: _green.withValues(alpha: 0.12),
                        foregroundColor: _green,
                        child: Text('$s'),
                      ),
                      title: Text(surahNamesLatin[s - 1]),
                      subtitle: Text(context.tr('{n} ayat', {'n': ayahCounts[s - 1]})),
                      trailing: Text(surahNamesArabic[s - 1],
                          textDirection: TextDirection.rtl, style: const TextStyle(fontSize: 20, color: _green)),
                      onTap: () => context.push('/more/islam/quran/$s'),
                    ),
                  if (list.isEmpty) _unavailable(context, context.tr('No surah matches.')),
                  const TanzilAttribution(),
                ]);
              },
            ),
    );
  }
}

class SurahScreen extends ConsumerStatefulWidget {
  const SurahScreen({super.key, required this.surah, this.startAyah = 1});
  final int surah;
  final int startAyah;
  @override
  ConsumerState<SurahScreen> createState() => _SurahScreenState();
}

class _SurahScreenState extends ConsumerState<SurahScreen> {
  late int _from = widget.startAyah;

  Future<void> _mark(int ayah) async {
    final p = ref.read(quranProgressProvider).value ?? const QuranProgress();
    await ref.read(quranProgressProvider.notifier).save(QuranProgress(surah: widget.surah, ayah: ayah, fontSize: p.fontSize));
    if (mounted) showSnack(context, context.tr('Saved as last read'));
  }

  Future<void> _font(double delta) async {
    final p = ref.read(quranProgressProvider).value ?? const QuranProgress();
    await ref
        .read(quranProgressProvider.notifier)
        .save(QuranProgress(surah: p.surah, ayah: p.ayah, fontSize: (p.fontSize + delta).clamp(18, 48)));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.surah;
    final on = ref.watch(flagsProvider).value?.quran ?? false;
    final text = ref.watch(quranTextProvider).value;
    final size = (ref.watch(quranProgressProvider).value ?? const QuranProgress()).fontSize;
    final t = Theme.of(context);
    if (s < 1 || s > 114 || !on || text == null) {
      return Scaffold(
        appBar: ZAppBar(title: Text(context.tr('Quran'))),
        body: _unavailable(
            context, on ? context.tr('The Quran text is not included in this build.') : context.tr('The Quran section is switched off for now.')),
      );
    }
    final ayat = text.surahs[s - 1];
    final from = _from.clamp(1, ayat.length);
    return Scaffold(
      appBar: ZAppBar(
        title: Text('$s. ${surahNamesLatin[s - 1]}'),
        actions: [
          IconButton(tooltip: context.tr('Smaller text'), icon: const Icon(Icons.text_decrease), onPressed: () => _font(-2)),
          IconButton(tooltip: context.tr('Bigger text'), icon: const Icon(Icons.text_increase), onPressed: () => _font(2)),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: ayat.length - from + 3,
        itemBuilder: (c, i) {
          if (i == 0) {
            return Column(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(surahNamesArabic[s - 1],
                    textDirection: TextDirection.rtl, style: t.textTheme.headlineMedium?.copyWith(color: _green)),
              ),
              if (from > 1)
                TextButton.icon(
                  onPressed: () => setState(() => _from = 1),
                  icon: const Icon(Icons.vertical_align_top),
                  label: Text(c.tr('Show from the first ayah')),
                ),
            ]);
          }
          if (i == ayat.length - from + 2) return const TanzilAttribution();
          final n = from + i - 1;
          return InkWell(
            onTap: () => _mark(n),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.dividerColor.withValues(alpha: 0.3)))),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: ayat[n - 1]),
                  TextSpan(text: '  (${arabicDigits(n)})', style: TextStyle(color: _green, fontSize: size * 0.8)),
                ]),
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: size, height: 2.0),
              ),
            ),
          );
        },
      ),
    );
  }
}
