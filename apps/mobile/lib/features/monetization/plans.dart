import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;

import '../../database/app_database.dart';

/// Paid plans. Prices shown in the store always come from Google Play; the
/// numbers here are only the planned defaults (PKR) used for docs and as a
/// label while the store is unreachable. Product ids must match the products
/// created in Play Console. During development only Play's test purchase
/// flow (licence testers) may be used.
class PlanDef {
  const PlanDef(this.key, this.title, this.productId, this.defaultPricePkr, this.period, this.perks);
  final String key; // free, premium, family, lifetime
  final String title;
  final String? productId;
  final int defaultPricePkr;
  final String? period; // month, null for one-time
  final List<String> perks;
}

class Plans {
  const Plans._();
  static const free = PlanDef('free', 'Free', null, 0, null, [
    'All core modules',
    'Offline voice commands',
    'Encrypted backup',
    'Up to 20 documents in the locker',
  ]);
  static const premium = PlanDef('premium', 'Premium', 'zahi_life_premium_monthly', 199, 'month', [
    'Everything in Free',
    'No ads',
    'Unlimited documents',
    'Priority support',
  ]);
  static const family = PlanDef('family', 'Family', 'zahi_life_family_monthly', 399, 'month', [
    'Everything in Premium',
    'Family sharing when cloud sync launches',
  ]);
  static const lifetime = PlanDef('lifetime', 'Lifetime', 'zahi_life_lifetime', 1499, null, [
    'Premium features, paid once',
  ]);
  static const all = [free, premium, family, lifetime];
  static const paid = [premium, family, lifetime];
  static Set<String> get productIds => {for (final p in paid) p.productId!};

  static PlanDef byProduct(String productId) => paid.firstWhere((p) => p.productId == productId, orElse: () => free);
  static int rank(String plan) => switch (plan) { 'family' => 3, 'lifetime' => 2, 'premium' => 1, _ => 0 };
}

/// What the current plan allows. When billing is switched off in this build
/// nothing is limited, so no one is blocked by a store that is not live.
class PlanLimits {
  const PlanLimits(this.plan, {required this.billingOn});
  final String plan;
  final bool billingOn;

  bool get isPaid => plan != 'free';
  bool get adFree => isPaid;
  int? get documentLimit => (!billingOn || isPaid) ? null : 20;
  bool canAddDocument(int current) => documentLimit == null || current < documentLimit!;

  /// The best plan among entitlements that are active now.
  static String resolve(List<EntitlementRow> rows, {DateTime? now}) {
    final n = now ?? DateTime.now();
    var best = 'free';
    for (final e in rows) {
      final live = (e.status == 'active' || e.status == 'grace') && (e.expiresAt == null || e.expiresAt!.isAfter(n));
      if (live && Plans.rank(e.plan) > Plans.rank(best)) best = e.plan;
    }
    return best;
  }

  /// Purchase tokens are never stored; only a SHA-256 hash to spot repeats.
  static String hashToken(String token) => crypto.sha256.convert(utf8.encode(token)).toString();
}
