import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/money.dart';
import '../../localization/l10n.dart';
import '../../services/cloud/cloud_client.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../account/account_screen.dart' show cloudErrorText;
import 'family_share.dart';

final familyDataProvider = FutureProvider.autoDispose<FamilyData>((ref) async {
  final m = await ref.watch(familyMembershipProvider.future);
  if (m == null) return const FamilyData();
  return ref.watch(familyServiceProvider).pull();
});

String familyErrorText(BuildContext context, Object e) => switch (e) {
      FamilyException(code: 'bad_invite') => context.tr('This invite code is not right. Ask for the code again.'),
      FamilyException(code: 'already_in_family') => context.tr('You are already in a family. Leave it first.'),
      FamilyException() => context.tr('You are not in a family yet.'),
      _ => cloudErrorText(context, e),
    };

class FamilyScreen extends ConsumerStatefulWidget {
  const FamilyScreen({super.key});
  @override
  ConsumerState<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends ConsumerState<FamilyScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() job, {bool refresh = true}) async {
    setState(() => _busy = true);
    try {
      await job();
      if (refresh) {
        ref.invalidate(familyMembershipProvider);
        ref.invalidate(familyDataProvider);
      }
    } catch (e) {
      if (mounted) showSnack(context, familyErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _ask(String title, String label, {String? hint}) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, decoration: InputDecoration(labelText: label, hintText: hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(d.tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(d.tr('OK'))),
        ],
      ),
    );
    final v = c.text.trim();
    c.dispose();
    return ok == true && v.isNotEmpty ? v : null;
  }

  @override
  Widget build(BuildContext context) {
    final flags = ref.watch(flagsProvider).value;
    final session = ref.watch(cloudSessionProvider).value;
    final member = ref.watch(familyMembershipProvider);
    final on = (flags?.familySync ?? false) && (flags?.accountSignIn ?? false);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Family sharing'))),
      body: !on
          ? Padding(padding: const EdgeInsets.all(24), child: Text(context.tr('Family sharing is not switched on yet.')))
          : session == null
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(context.tr('Sign in first, then create a family or join one with an invite code.')),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: () => context.push('/more/account'), child: Text(context.tr('Sign in'))),
                  ]),
                )
              : member.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text(familyErrorText(context, e))),
                  data: (m) => m == null ? _noFamily(context) : _FamilyHome(membership: m, busy: _busy, run: _run, ask: _ask),
                ),
    );
  }

  Widget _noFamily(BuildContext context) => ListView(padding: const EdgeInsets.all(8), children: [
        SectionCard(
          title: context.tr('Start a family'),
          icon: Icons.group_add_outlined,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(context.tr('You get an invite code to send to your family on WhatsApp or as a QR code.')),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () async {
                      final name = await _ask(context.tr('Your name in the family'), context.tr('Name'), hint: context.tr('e.g. Abbu'));
                      if (name != null) await _run(() => ref.read(familyServiceProvider).create(name));
                    },
              child: Text(context.tr('Create family')),
            ),
          ]),
        ),
        SectionCard(
          title: context.tr('Join a family'),
          icon: Icons.login,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(context.tr('Paste the invite code that a family member sent you.')),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      final nameTitle = context.tr('Your name in the family'), nameLabel = context.tr('Name');
                      final code = await _ask(context.tr('Invite code'), context.tr('Invite code'));
                      if (code == null || !mounted) return;
                      final name = await _ask(nameTitle, nameLabel);
                      if (name != null) await _run(() => ref.read(familyServiceProvider).join(code, name));
                    },
              child: Text(context.tr('Join with a code')),
            ),
          ]),
        ),
      ]);
}

class _FamilyHome extends ConsumerWidget {
  const _FamilyHome({required this.membership, required this.busy, required this.run, required this.ask});
  final FamilyMembership membership;
  final bool busy;
  final Future<void> Function(Future<void> Function() job, {bool refresh}) run;
  final Future<String?> Function(String title, String label, {String? hint}) ask;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(familyDataProvider);
    final fmt = ref.watch(fmtProvider);
    final svc = ref.read(familyServiceProvider);
    final now = DateTime.now();
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(familyDataProvider),
      child: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text(familyErrorText(context, e)))]),
        data: (d) => ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
          SectionCard(
            title: context.tr('Family shopping list'),
            icon: Icons.shopping_cart_outlined,
            action: IconButton(
              tooltip: context.tr('Add item'),
              icon: const Icon(Icons.add),
              onPressed: busy
                  ? null
                  : () async {
                      final n = await ask(context.tr('Add item'), context.tr('Item'), hint: context.tr('e.g. Doodh 2 kg'));
                      if (n != null) await run(() => svc.addShopping(n));
                    },
            ),
            child: d.shopping.isEmpty
                ? Text(context.tr('The family list is empty.'))
                : Column(children: [
                    for (final s in d.shopping)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: s.done,
                        title: Text(s.name, style: s.done ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
                        subtitle: s.by.isEmpty ? null : Text(context.tr('Added by {name}', {'name': s.by})),
                        secondary: IconButton(
                          tooltip: context.tr('Remove'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: busy ? null : () => run(() => svc.remove(s.id)),
                        ),
                        onChanged: busy ? null : (v) => run(() => svc.setDone(s, v ?? false)),
                      ),
                  ]),
          ),
          SectionCard(
            title: context.tr('Family spending'),
            icon: Icons.account_balance_wallet_outlined,
            action: IconButton(
              tooltip: context.tr('Add spending'),
              icon: const Icon(Icons.add),
              onPressed: busy
                  ? null
                  : () async {
                      final noteTitle = context.tr('What was it for?'), noteLabel = context.tr('Note'), noteHint = context.tr('e.g. Sabzi');
                      final a = await ask(context.tr('Add spending'), context.tr('Amount'));
                      final minor = a == null ? null : Money.parse(a, fmt.currency);
                      if (minor == null) return;
                      final note = await ask(noteTitle, noteLabel, hint: noteHint);
                      await run(() => svc.addExpense(minor, note: note ?? ''));
                    },
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(context.tr('This month: {amount}', {'amount': fmt.money(d.spentIn(now.year, now.month))}),
                  style: Theme.of(context).textTheme.titleMedium),
              for (final e in d.expenses.take(30))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(fmt.money(e.amountMinor)),
                  subtitle: Text([fmt.date(e.at), if (e.note.isNotEmpty) e.note, if (e.by.isNotEmpty) e.by].join(' · ')),
                  trailing: IconButton(
                    tooltip: context.tr('Remove'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: busy ? null : () => run(() => svc.remove(e.id)),
                  ),
                ),
            ]),
          ),
          SectionCard(
            title: context.tr('Invite family'),
            icon: Icons.qr_code,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(context.tr('Anyone with this code can join and see the family list and spending. Share it only with family.')),
              const SizedBox(height: 12),
              Center(
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(8),
                  child: QrImageView(data: membership.inviteCode, size: 180),
                ),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: membership.inviteCode));
                      if (context.mounted) showSnack(context, context.tr('Copied'));
                    },
                    icon: const Icon(Icons.copy),
                    label: Text(context.tr('Copy')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => SharePlus.instance.share(ShareParams(text: membership.inviteCode)),
                    icon: const Icon(Icons.share),
                    label: Text(context.tr('Share')),
                  ),
                ),
              ]),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextButton(
              onPressed: busy ? null : () => run(() => svc.leave()),
              child: Text(context.tr('Leave this family on this phone')),
            ),
          ),
        ]),
      ),
    );
  }
}
