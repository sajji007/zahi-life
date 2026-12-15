import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import 'billing.dart';

/// Google's official TEST banner unit. Real unit ids are only set through
/// release configuration after AdMob approval; this build never uses them.
const testBannerUnitId = 'ca-app-pub-3940256099942544/6300978111';

/// Screens where an ad may appear. Reminder, medicine, emergency, PIN and
/// document screens are deliberately not in this list.
const adAllowedPlacements = {'reports', 'more'};

/// Ads show only when: the remote/local `ads` flag is on, the user said yes in
/// Privacy settings, the plan is not paid, and the placement is allowed.
bool adsAllowed({required bool flagOn, required bool? consent, required bool adFree, required String placement}) =>
    flagOn && consent == true && !adFree && adAllowedPlacements.contains(placement);

final _adsInit = FutureProvider<bool>((ref) async {
  // Google's consent flow (UMP) runs before any ad request.
  final done = Completer<void>();
  ConsentInformation.instance.requestConsentInfoUpdate(
    ConsentRequestParameters(),
    () => ConsentForm.loadAndShowConsentFormIfRequired((_) => done.complete()),
    (_) => done.complete(),
  );
  await done.future;
  if (!await ConsentInformation.instance.canRequestAds()) return false;
  await MobileAds.instance.initialize();
  return true;
});

class AdSlot extends ConsumerStatefulWidget {
  const AdSlot({super.key, required this.placement});
  final String placement;
  @override
  ConsumerState<AdSlot> createState() => _AdSlotState();
}

class _AdSlotState extends ConsumerState<AdSlot> {
  BannerAd? _ad;
  bool _loaded = false;

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  void _load() {
    if (_ad != null) return;
    _ad = BannerAd(
      size: AdSize.banner,
      adUnitId: testBannerUnitId,
      request: const AdRequest(nonPersonalizedAds: true),
      listener: BannerAdListener(
        onAdLoaded: (_) => mounted ? setState(() => _loaded = true) : null,
        onAdFailedToLoad: (ad, _) => ad.dispose(),
      ),
    )..load();
  }

  @override
  Widget build(BuildContext context) {
    final flags = ref.watch(flagsProvider).value;
    final consent = ref.watch(settingsProvider.select((s) => s.adsConsent));
    final limits = ref.watch(planLimitsProvider).value;
    if (flags == null || limits == null) return const SizedBox.shrink();
    if (!adsAllowed(flagOn: flags.ads, consent: consent, adFree: limits.adFree, placement: widget.placement)) {
      return const SizedBox.shrink();
    }
    final ready = ref.watch(_adsInit).value ?? false;
    if (!ready) return const SizedBox.shrink();
    _load();
    if (!_loaded) return const SizedBox(height: 50);
    return SizedBox(height: 50, child: AdWidget(ad: _ad!));
  }
}
