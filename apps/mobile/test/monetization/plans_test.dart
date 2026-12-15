import 'package:flutter_test/flutter_test.dart';
import 'package:zahi_life/database/app_database.dart';
import 'package:zahi_life/features/monetization/ads.dart';
import 'package:zahi_life/features/monetization/billing.dart';
import 'package:zahi_life/features/monetization/plans.dart';

import '../support/test_db.dart';

EntitlementRow _e(String plan, String status, {DateTime? expires}) => EntitlementRow(
    id: plan, productId: 'p_$plan', plan: plan, status: status, purchaseTokenHash: null, verified: false, expiresAt: expires, updatedAt: DateTime(2026));

void main() {
  final now = DateTime(2026, 12, 15);

  test('plan resolution picks the best live entitlement', () {
    expect(PlanLimits.resolve([], now: now), 'free');
    expect(PlanLimits.resolve([_e('premium', 'active', expires: DateTime(2027))], now: now), 'premium');
    expect(PlanLimits.resolve([_e('premium', 'active', expires: DateTime(2026, 12, 1))], now: now), 'free', reason: 'expired');
    expect(PlanLimits.resolve([_e('premium', 'pending')], now: now), 'free');
    expect(PlanLimits.resolve([_e('premium', 'active'), _e('family', 'grace', expires: DateTime(2027))], now: now), 'family');
  });

  test('limits apply only when billing is switched on', () {
    expect(const PlanLimits('free', billingOn: false).canAddDocument(500), isTrue);
    expect(const PlanLimits('free', billingOn: true).canAddDocument(19), isTrue);
    expect(const PlanLimits('free', billingOn: true).canAddDocument(20), isFalse);
    expect(const PlanLimits('premium', billingOn: true).canAddDocument(500), isTrue);
    expect(const PlanLimits('premium', billingOn: true).adFree, isTrue);
  });

  test('ads need the flag, consent, a free plan and an allowed screen', () {
    expect(adsAllowed(flagOn: true, consent: true, adFree: false, placement: 'reports'), isTrue);
    expect(adsAllowed(flagOn: false, consent: true, adFree: false, placement: 'reports'), isFalse);
    expect(adsAllowed(flagOn: true, consent: null, adFree: false, placement: 'reports'), isFalse);
    expect(adsAllowed(flagOn: true, consent: true, adFree: true, placement: 'reports'), isFalse);
    for (final p in ['reminders', 'medicines', 'emergency', 'lock', 'documents']) {
      expect(adsAllowed(flagOn: true, consent: true, adFree: false, placement: p), isFalse, reason: p);
    }
    expect(testBannerUnitId, startsWith('ca-app-pub-3940256099942544/'), reason: 'only Google test ad units');
  });

  test('purchases store a token hash, never the token', () async {
    final db = openTestDb();
    addTearDown(db.close);
    final billing = BillingService(db);
    await billing.recordEntitlement(productId: 'zahi_life_premium_monthly', plan: 'premium', status: 'active', token: 'secret-token', now: now);
    await billing.recordEntitlement(productId: 'zahi_life_premium_monthly', plan: 'premium', status: 'active', token: 'secret-token', now: now);
    final rows = await db.select(db.entitlements).get();
    expect(rows, hasLength(1));
    expect(rows.single.purchaseTokenHash, isNot(contains('secret')));
    expect(rows.single.purchaseTokenHash, hasLength(64));
    expect(rows.single.verified, isFalse);
    expect(rows.single.expiresAt, now.add(const Duration(days: 35)));
  });
}
