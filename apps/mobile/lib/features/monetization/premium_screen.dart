import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../localization/l10n.dart';
import '../../shared/widgets.dart';
import 'billing.dart';
import 'plans.dart';

class PremiumScreen extends ConsumerStatefulWidget {
  const PremiumScreen({super.key});
  @override
  ConsumerState<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends ConsumerState<PremiumScreen> {
  Future<(bool, List<ProductDetails>)>? _store;

  @override
  void initState() {
    super.initState();
    final flags = ref.read(flagsProvider).value;
    if (flags?.billing ?? false) {
      final b = ref.read(billingServiceProvider)..listen();
      _store = () async {
        if (!await b.available()) return (false, const <ProductDetails>[]);
        return (true, await b.products());
      }();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final plan = ref.watch(planProvider).value ?? 'free';
    final billingOn = ref.watch(flagsProvider).value?.billing ?? false;
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Plans'))),
      body: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text(context.tr('Your plan: {plan}', {'plan': context.tr(Plans.all.firstWhere((p) => p.key == plan).title)}),
              style: t.textTheme.titleMedium),
        ),
        if (!billingOn)
          SectionCard(
            icon: Icons.info_outline,
            title: context.tr('Purchases are not open yet'),
            child: Text(context.tr('Every feature in this version is free to use. Paid plans will open after testing.')),
          ),
        for (final p in Plans.all)
          FutureBuilder<(bool, List<ProductDetails>)>(
            future: _store,
            builder: (c, s) {
              final product = s.data?.$2.where((d) => d.id == p.productId).firstOrNull;
              final price = product?.price ??
                  (p.defaultPricePkr == 0
                      ? c.tr('Free')
                      : p.period == null
                          ? c.tr('PKR {n} once (planned)', {'n': p.defaultPricePkr})
                          : c.tr('PKR {n} a month (planned)', {'n': p.defaultPricePkr}));
              return SectionCard(
                title: c.tr(p.title),
                icon: p.key == plan ? Icons.check_circle : Icons.workspace_premium_outlined,
                action: Text(price, style: t.textTheme.titleSmall),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final perk in p.perks)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(children: [const Icon(Icons.check, size: 18), const SizedBox(width: 8), Expanded(child: Text(c.tr(perk)))]),
                    ),
                  if (billingOn && p.productId != null && p.key != plan) ...[
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: product == null
                          ? null
                          : () async {
                              try {
                                await ref.read(billingServiceProvider).buy(product);
                              } catch (e) {
                                if (c.mounted) showError(c, e);
                              }
                            },
                      child: Text(product == null ? c.tr('Not available in the store yet') : c.tr('Choose {plan}', {'plan': c.tr(p.title)})),
                    ),
                  ],
                ]),
              );
            },
          ),
        if (billingOn)
          Center(
            child: TextButton(
              onPressed: () async {
                await ref.read(billingServiceProvider).restore();
                if (context.mounted) showSnack(context, context.tr('Checking Google Play for your purchases'));
              },
              child: Text(context.tr('Restore purchases')),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            context.tr('Payments are handled by Google Play. Subscriptions renew until you cancel them in the Play Store. '
                'The app never sees your card details.'),
            style: t.textTheme.bodySmall,
          ),
        ),
      ]),
    );
  }
}
