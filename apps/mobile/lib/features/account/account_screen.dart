import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../localization/l10n.dart';
import '../../services/cloud/cloud_client.dart';
import '../../services/cloud/cloud_copy.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../backup/backup_screen.dart';
import '../backup/backup_service.dart';
import '../security/lock_screen.dart';

String cloudErrorText(BuildContext context, Object e) => switch (e) {
      CloudException(code: 'not_configured') => context.tr('Accounts are not switched on yet.'),
      CloudException(code: 'bad_email') => context.tr('Please type a correct email address.'),
      CloudException(code: 'bad_code') => context.tr('That code is wrong or too old. Ask for a new one.'),
      CloudException(code: 'signed_out') => context.tr('Please sign in again.'),
      CloudException(code: 'rate_limited') => context.tr('Too many tries. Please wait a few minutes.'),
      CloudException(code: 'too_big') => context.tr('This backup is too big for a cloud copy. Use Google Drive or a file instead.'),
      CloudException(code: 'network') => context.tr('No internet connection. Try again.'),
      BackupException() => backupErrorText(context, e),
      _ => context.tr('Something went wrong on the server. Try again later.'),
    };

/// Account, cloud copy and the way into family sharing.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flags = ref.watch(flagsProvider).value;
    final client = ref.watch(cloudClientProvider);
    final session = ref.watch(cloudSessionProvider);
    final available = (flags?.accountSignIn ?? false) && client.configured;
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Account and cloud'))),
      body: !available
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Text(context.tr(
                  'Accounts, cloud copy and family sharing are not switched on yet. Everything you add stays on this phone.')),
            )
          : session.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text(cloudErrorText(context, e))),
              data: (s) => ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
                if (s == null) const _SignInCard() else _SignedInCard(email: s.email ?? ''),
                if (s != null && (flags?.cloudSync ?? false)) const _CloudCopyCard(),
                if (s != null && (flags?.familySync ?? false))
                  SectionCard(
                    title: context.tr('Family sharing'),
                    icon: Icons.family_restroom,
                    onTap: () => context.push('/more/family'),
                    child: Text(context.tr('One shopping list and one expense list for the whole family.')),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    context.tr('Your notes, money, health and documents stay on this phone. A cloud copy and family items are locked before they leave the phone, so nobody at Zahi Tech can read them.'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ]),
            ),
    );
  }
}

class _SignInCard extends ConsumerStatefulWidget {
  const _SignInCard();
  @override
  ConsumerState<_SignInCard> createState() => _SignInCardState();
}

class _SignInCardState extends ConsumerState<_SignInCard> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _sent = false, _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _go(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } catch (e) {
      if (mounted) showSnack(context, cloudErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.read(cloudClientProvider);
    return SectionCard(
      title: context.tr('Sign in'),
      icon: Icons.person_outline,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.tr('We send a 6-digit code to your email. No password needed.')),
        const SizedBox(height: 12),
        TextField(
          controller: _email,
          enabled: !_sent,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(labelText: context.tr('Email')),
        ),
        if (_sent) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: context.tr('Code from the email')),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy
              ? null
              : () => _go(() async {
                    if (!_sent) {
                      await c.sendCode(_email.text);
                      setState(() => _sent = true);
                    } else {
                      await c.verifyCode(_email.text, _code.text);
                      ref.invalidate(cloudSessionProvider);
                    }
                  }),
          child: Text(_sent ? context.tr('Sign in') : context.tr('Send code')),
        ),
        if (_sent)
          TextButton(onPressed: _busy ? null : () => setState(() => _sent = false), child: Text(context.tr('Use another email'))),
      ]),
    );
  }
}

class _SignedInCard extends ConsumerWidget {
  const _SignedInCard({required this.email});
  final String email;
  @override
  Widget build(BuildContext context, WidgetRef ref) => SectionCard(
        title: context.tr('Signed in'),
        icon: Icons.verified_user_outlined,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(email),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              await ref.read(cloudClientProvider).signOut();
              ref.invalidate(cloudSessionProvider);
            },
            child: Text(context.tr('Sign out')),
          ),
        ]),
      );
}

final _cloudCopiesProvider = FutureProvider.autoDispose<List<CloudCopyInfo>>((ref) => ref.watch(cloudCopyServiceProvider).list());

class _CloudCopyCard extends ConsumerStatefulWidget {
  const _CloudCopyCard();
  @override
  ConsumerState<_CloudCopyCard> createState() => _CloudCopyCardState();
}

class _CloudCopyCardState extends ConsumerState<_CloudCopyCard> {
  bool _busy = false;

  Future<void> _upload() async {
    final pw = TextEditingController(), pw2 = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.tr('Save a cloud copy')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(c.tr('Choose a password for this copy. You will need it to restore. It cannot be recovered.')),
          TextField(controller: pw, obscureText: true, decoration: InputDecoration(labelText: c.tr('Backup password'))),
          TextField(controller: pw2, obscureText: true, decoration: InputDecoration(labelText: c.tr('Type the password again'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.tr('Save'))),
        ],
      ),
    );
    final a = pw.text, b = pw2.text;
    pw.dispose();
    pw2.dispose();
    if (ok != true || !mounted) return;
    if (a.length < BackupService.minPasswordLength) return showSnack(context, context.tr('Use a password of at least 8 characters.'));
    if (a != b) return showSnack(context, context.tr('The two passwords do not match.'));
    setState(() => _busy = true);
    try {
      await ref.read(cloudCopyServiceProvider).upload(a, device: 'Android');
      ref.invalidate(_cloudCopiesProvider);
      if (mounted) showSnack(context, context.tr('Cloud copy saved'));
    } catch (e) {
      if (mounted) showSnack(context, cloudErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(CloudCopyInfo info) async {
    if (!await unlockOnce(context, ref)) return;
    setState(() => _busy = true);
    try {
      final bytes = await ref.read(cloudCopyServiceProvider).download(info.id);
      if (mounted) await showRestoreFromBytes(context, bytes);
    } catch (e) {
      if (mounted) showSnack(context, cloudErrorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final copies = ref.watch(_cloudCopiesProvider);
    return SectionCard(
      title: context.tr('Cloud copy'),
      icon: Icons.cloud_outlined,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.tr('Keep a locked copy of your data in your account, to restore on a new phone. The newest 3 are kept.')),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _upload,
          icon: const Icon(Icons.cloud_upload_outlined),
          label: Text(context.tr('Save a cloud copy')),
        ),
        const SizedBox(height: 8),
        copies.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text(cloudErrorText(context, e)),
          data: (list) => list.isEmpty
              ? Text(context.tr('No cloud copy yet.'))
              : Column(children: [
                  for (final c in list)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.inventory_2_outlined),
                      title: Text(fmt.dateTime(c.createdAt.toLocal())),
                      subtitle: Text('${(c.sizeBytes / 1024).ceil()} KB'),
                      trailing: TextButton(onPressed: _busy ? null : () => _restore(c), child: Text(context.tr('Restore'))),
                    ),
                ]),
        ),
      ]),
    );
  }
}
