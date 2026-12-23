import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../app/providers.dart';
import '../../core/ids.dart';
import '../../database/app_database.dart';
import 'plans.dart';

/// Google Play Billing through the official in_app_purchase plugin.
///
/// Honest limits of this build:
/// * Purchases are recorded locally as `verified = false`. Server-side
///   verification (backend/functions/verify-purchase) must be deployed and
///   wired before real products go live.
/// * The `billing` feature flag is off by default, so the store is never
///   contacted unless a tester turns it on. Only Play licence-tester (test)
///   purchases should be made until products are configured.
class BillingService {
  BillingService(this.db, {InAppPurchase? iap}) : _iap = iap; // ignore: prefer_initializing_formals
  final AppDatabase db;
  final InAppPurchase? _iap;
  StreamSubscription<List<PurchaseDetails>>? _sub;

  InAppPurchase get iap => _iap ?? InAppPurchase.instance;

  Stream<List<EntitlementRow>> watchEntitlements() => db.select(db.entitlements).watch();

  Future<bool> available() async {
    try {
      return await iap.isAvailable();
    } catch (_) {
      return false;
    }
  }

  Future<List<ProductDetails>> products() async {
    final r = await iap.queryProductDetails(Plans.productIds);
    return r.productDetails;
  }

  void listen() {
    _sub ??= iap.purchaseStream.listen(handle, onError: (_) {});
  }

  Future<void> dispose() async => _sub?.cancel();

  Future<bool> buy(ProductDetails p) {
    final param = PurchaseParam(productDetails: p);
    return iap.buyNonConsumable(purchaseParam: param);
  }

  Future<void> restore() => iap.restorePurchases();

  Future<void> handle(List<PurchaseDetails> list) async {
    for (final p in list) {
      final plan = Plans.byProduct(p.productID);
      if (plan.key == 'free') continue;
      final status = switch (p.status) {
        PurchaseStatus.purchased || PurchaseStatus.restored => 'active',
        PurchaseStatus.pending => 'pending',
        PurchaseStatus.canceled => 'cancelled',
        PurchaseStatus.error => null,
      };
      if (status != null) {
        await recordEntitlement(
          productId: p.productID,
          plan: plan.key,
          status: status,
          token: p.verificationData.serverVerificationData,
        );
      }
      if (p.pendingCompletePurchase) await iap.completePurchase(p);
    }
  }

  /// One row per product. Subscriptions get a 35-day local expiry so that a
  /// lapsed subscription stops counting even without a server; the store's
  /// restore flow renews it while it is still active.
  Future<void> recordEntitlement({required String productId, required String plan, required String status, String? token, DateTime? now}) async {
    final n = now ?? DateTime.now();
    final def = Plans.byProduct(productId);
    final expires = def.period == null ? null : n.add(const Duration(days: 35));
    final existing = await (db.select(db.entitlements)..where((e) => e.productId.equals(productId))).getSingleOrNull();
    final c = EntitlementsCompanion(
      productId: Value(productId),
      plan: Value(plan),
      status: Value(status),
      purchaseTokenHash: Value(token == null || token.isEmpty ? null : PlanLimits.hashToken(token)),
      verified: const Value(false),
      expiresAt: Value(expires),
      updatedAt: Value(n),
    );
    if (existing == null) {
      await db.into(db.entitlements).insert(c.copyWith(id: Value(newId())));
    } else {
      await (db.update(db.entitlements)..where((e) => e.id.equals(existing.id))).write(c);
    }
  }
}

final billingServiceProvider = Provider((ref) {
  final s = BillingService(ref.watch(databaseProvider));
  ref.onDispose(s.dispose);
  return s;
});

final planProvider = StreamProvider<String>((ref) =>
    ref.watch(billingServiceProvider).watchEntitlements().map((rows) => PlanLimits.resolve(rows)));

final planLimitsProvider = FutureProvider<PlanLimits>((ref) async {
  final plan = await ref.watch(planProvider.future);
  final flags = await ref.watch(flagsProvider.future);
  return PlanLimits(plan, billingOn: flags.billing);
});

/// The limits right now, for a button press. Awaiting [planLimitsProvider]
/// here would never finish when no screen is watching it: its stream is
/// paused until then.
Future<PlanLimits> readPlanLimits(WidgetRef ref) async {
  final rows = await ref.read(billingServiceProvider).watchEntitlements().first;
  final flags = await ref.read(flagsProvider.future);
  return PlanLimits(PlanLimits.resolve(rows), billingOn: flags.billing);
}
