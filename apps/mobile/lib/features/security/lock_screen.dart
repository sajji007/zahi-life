import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../localization/l10n.dart';
import '../../shared/brand_mark.dart';
import 'security_service.dart';

final securityServiceProvider = Provider((ref) => SecurityService());

/// Asks for the PIN (or biometrics) and returns true on success.
class UnlockView extends ConsumerStatefulWidget {
  const UnlockView({super.key, required this.onUnlocked, this.reason});
  final VoidCallback onUnlocked;
  final String? reason;
  @override
  ConsumerState<UnlockView> createState() => _UnlockViewState();
}

class _UnlockViewState extends ConsumerState<UnlockView> {
  final _pin = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
  }

  Future<void> _tryBiometric() async {
    if (!ref.read(settingsProvider).biometricUnlock) return;
    final ok = await ref.read(securityServiceProvider).authenticateBiometric(context.tr('Unlock Zahi Life'));
    if (ok && mounted) widget.onUnlocked();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    final sec = ref.read(securityServiceProvider);
    final locked = await sec.lockedFor();
    if (locked != null) {
      setState(() {
        _busy = false;
        _error = context.tr('Too many tries. Wait {s} seconds.', {'s': locked.inSeconds + 1});
      });
      return;
    }
    final ok = await sec.verifyPin(_pin.text);
    if (!mounted) return;
    if (ok) {
      widget.onUnlocked();
    } else {
      setState(() {
        _busy = false;
        _error = context.tr('Wrong PIN');
        _pin.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const BrandMark(),
                const SizedBox(height: 16),
                Text(widget.reason ?? context.tr('Enter your PIN'), style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: _pin,
                    autofocus: true,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 8,
                    textAlign: TextAlign.center,
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(errorText: _error, counterText: ''),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(onPressed: _busy ? null : _submit, child: Text(context.tr('Unlock'))),
                if (ref.watch(settingsProvider).biometricUnlock)
                  TextButton.icon(onPressed: _tryBiometric, icon: const Icon(Icons.fingerprint), label: Text(context.tr('Use fingerprint or face'))),
              ]),
            ),
          ),
        ),
      );
}

/// Shows [child] only after unlocking when the app lock is on. Locks again
/// after the app has been in the background for more than 30 seconds.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> with WidgetsBindingObserver {
  bool _unlocked = false;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _pausedAt = DateTime.now();
    if (state == AppLifecycleState.resumed && _pausedAt != null) {
      if (DateTime.now().difference(_pausedAt!) > const Duration(seconds: 30)) setState(() => _unlocked = false);
      _pausedAt = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lockOn = ref.watch(settingsProvider.select((s) => s.appLock));
    if (!lockOn || _unlocked) return widget.child;
    return UnlockView(onUnlocked: () => setState(() => _unlocked = true));
  }
}

/// For opening a single locked note or diary.
Future<bool> unlockOnce(BuildContext context, WidgetRef ref) async {
  final sec = ref.read(securityServiceProvider);
  if (!await sec.hasPin()) return true; // no PIN set: lock only hides previews
  if (!context.mounted) return false;
  final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (c) => UnlockView(reason: c.tr('Enter your PIN to open'), onUnlocked: () => Navigator.pop(c, true)),
  ));
  return ok ?? false;
}
