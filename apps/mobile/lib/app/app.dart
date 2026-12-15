import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../features/security/lock_screen.dart';
import '../localization/l10n.dart';
import 'bootstrap.dart';
import 'providers.dart';
import 'router.dart';

class ZahiLifeApp extends ConsumerWidget {
  const ZahiLifeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final l10n = ref.watch(l10nProvider).value ?? L10n.english;
    final lang = appLanguages.firstWhere((l) => l.code == s.language, orElse: () => appLanguages.first);
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'Zahi Life',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(largeIcons: s.effectiveLargeIcons, highContrast: s.highContrast),
      darkTheme: AppTheme.dark(largeIcons: s.effectiveLargeIcons, highContrast: s.highContrast),
      themeMode: s.themeMode,
      locale: Locale(lang.ready ? lang.code : 'en'),
      supportedLocales: [for (final l in appLanguages) Locale(l.code)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return L10nScope(
          l10n: l10n,
          child: MediaQuery(
            data: mq.copyWith(textScaler: TextScaler.linear(mq.textScaler.scale(1) * s.effectiveTextScale)),
            child: Directionality(
              textDirection: lang.rtl && lang.ready ? TextDirection.rtl : TextDirection.ltr,
              child: AppLifecycleHooks(child: AppLockGate(child: child ?? const SizedBox.shrink())),
            ),
          ),
        );
      },
    );
  }
}
