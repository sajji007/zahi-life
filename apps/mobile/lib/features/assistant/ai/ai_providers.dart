import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../monetization/billing.dart';
import 'ai_provider.dart';

/// Account sign-in is not built into the mobile app yet, so there is no token
/// and the proxy provider stays off. Override this once accounts exist.
final aiAuthTokenProvider = Provider<Future<String?> Function()>((ref) => () async => null);

final aiRouterProvider = Provider<AiRouter>((ref) {
  final s = ref.watch(settingsProvider);
  final flags = ref.watch(flagsProvider).value;
  final local = LocalRuleProvider(defaultCurrency: s.currency);
  final url = ProxyAiProvider.configuredUrl;
  final remoteOn = flags != null && flags.externalAI && s.cloudAiConsent && url.startsWith('https://');
  return AiRouter(
    local: local,
    remote: remoteOn ? ProxyAiProvider(endpoint: Uri.parse(url), authToken: ref.watch(aiAuthTokenProvider)) : null,
    quota: AiQuota(ref.watch(databaseProvider)),
    plan: ref.watch(planProvider).value ?? 'free',
  );
});
