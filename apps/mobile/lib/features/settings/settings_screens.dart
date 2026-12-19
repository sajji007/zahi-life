import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_settings.dart';
import '../../app/modules.dart';
import '../../app/providers.dart';
import '../../localization/l10n.dart';
import '../assistant/ai/ai_provider.dart';
import '../../shared/brand_mark.dart';
import '../../shared/widgets.dart';
import '../onboarding/onboarding_screen.dart';
import '../reminders/reminders_screen.dart';
import '../security/lock_screen.dart';

const appVersion = '0.3.0';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flags = ref.watch(flagsProvider).value;
    Widget item(IconData icon, String title, String route, [String? sub]) => ListTile(
          leading: Icon(icon),
          title: Text(context.tr(title)),
          subtitle: sub == null ? null : Text(context.tr(sub)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(route),
        );
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Settings'))),
      body: ListView(children: [
        item(Icons.palette_outlined, 'Appearance and accessibility', '/more/settings/appearance', 'Theme, text size, senior mode'),
        item(Icons.language, 'Language and region', '/more/settings/language'),
        item(Icons.apps, 'Modules', '/more/settings/modules', 'Turn features on or off'),
        item(Icons.dashboard_customize_outlined, 'Home screen', '/more/settings/dashboard'),
        item(Icons.lock_outline, 'Security', '/more/settings/security', 'PIN, fingerprint, app lock'),
        item(Icons.notifications_active_outlined, 'Reminders and battery', '/more/settings/reminders'),
        item(Icons.backup_outlined, 'Backup and restore', '/more/settings/backup', 'Encrypted copy of your data'),
        if (flags?.accountSignIn ?? false)
          item(Icons.cloud_outlined, 'Account and cloud', '/more/account', 'Sign in, cloud copy, family sharing'),
        if (flags?.dataImport ?? true)
          item(Icons.upload_file_outlined, 'Import money data', '/more/finance/import', 'From Hysab Kytab, CSV or Excel'),
        item(Icons.privacy_tip_outlined, 'Privacy and data', '/more/settings/privacy'),
        item(Icons.workspace_premium_outlined, 'Plans', '/more/settings/plans'),
        item(Icons.info_outline, 'About Zahi Life', '/more/settings/about'),
      ]),
    );
  }
}

class AppearanceSettings extends ConsumerWidget {
  const AppearanceSettings({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Appearance and accessibility'))),
      body: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SegmentedButton<ThemeMode>(
            segments: [
              ButtonSegment(value: ThemeMode.system, label: Text(context.tr('System'))),
              ButtonSegment(value: ThemeMode.light, label: Text(context.tr('Light'))),
              ButtonSegment(value: ThemeMode.dark, label: Text(context.tr('Dark'))),
            ],
            selected: {s.themeMode},
            onSelectionChanged: (v) => n.update((x) => x.copyWith(themeMode: v.first)),
          ),
        ),
        ListTile(
          title: Text(context.tr('Text size')),
          subtitle: Slider(
            value: s.textScale,
            min: 0.8,
            max: 2.0,
            divisions: 12,
            label: '${(s.textScale * 100).round()}%',
            onChanged: (v) => n.update((x) => x.copyWith(textScale: v)),
          ),
        ),
        SwitchListTile(
          title: Text(context.tr('Senior mode')),
          subtitle: Text(context.tr('Bigger text and icons, simpler home screen')),
          value: s.seniorMode,
          onChanged: (v) => n.update((x) => x.copyWith(seniorMode: v)),
        ),
        SwitchListTile(
          title: Text(context.tr('Large icons')),
          value: s.largeIcons,
          onChanged: (v) => n.update((x) => x.copyWith(largeIcons: v)),
        ),
        SwitchListTile(
          title: Text(context.tr('High contrast')),
          value: s.highContrast,
          onChanged: (v) => n.update((x) => x.copyWith(highContrast: v)),
        ),
        SwitchListTile(
          title: Text(context.tr('Compact home screen')),
          value: s.compactDashboard,
          onChanged: (v) => n.update((x) => x.copyWith(compactDashboard: v)),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            context.tr('Zahi Life also follows your phone settings for screen readers (TalkBack) and bold text.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ]),
    );
  }
}

class LanguageSettings extends ConsumerWidget {
  const LanguageSettings({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Language and region'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(context.tr('App language'), style: Theme.of(context).textTheme.titleSmall),
        RadioGroup<String>(
          groupValue: s.language,
          onChanged: (v) {
            if (v != null) n.update((x) => x.copyWith(language: v));
          },
          child: Column(children: [
            for (final l in appLanguages)
              RadioListTile<String>(
                value: l.code,
                enabled: l.ready,
                title: Text(l.nativeName),
                subtitle: Text(l.ready ? l.englishName : '${l.englishName} · ${context.tr('coming later')}'),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: countryOptions.any((c) => c.code == s.country) ? s.country : null,
          decoration: InputDecoration(labelText: context.tr('Country')),
          items: [for (final c in countryOptions) DropdownMenuItem(value: c.code, child: Text(c.name))],
          onChanged: (v) {
            if (v != null) n.update((x) => x.copyWith(country: v));
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: currencyOptions.contains(s.currency) ? s.currency : null,
          decoration: InputDecoration(labelText: context.tr('Default currency')),
          items: [for (final c in currencyOptions) DropdownMenuItem(value: c, child: Text(c))],
          onChanged: (v) {
            if (v != null) n.update((x) => x.copyWith(currency: v));
          },
        ),
        const SizedBox(height: 8),
        Text(context.tr('Changing the currency does not convert amounts you already saved.'), style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}

class ModulesSettings extends ConsumerWidget {
  const ModulesSettings({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final states = ref.watch(modulesProvider).value ?? const <ModuleState>[];
    final repo = ref.read(settingsRepoProvider);
    final enabled = [for (final s in states) if (s.enabled && (Modules.byKey(s.key)?.ready ?? false)) s.key];
    return Scaffold(
      appBar: ZAppBar(
        title: Text(context.tr('Modules')),
        actions: [
          PopupMenuButton<AppMode>(
            tooltip: context.tr('Use a mode'),
            icon: const Icon(Icons.auto_awesome_outlined),
            onSelected: (m) async {
              if (await confirmDialog(context,
                  title: context.tr('Switch to {mode} mode?', {'mode': context.tr(m.title)}),
                  body: context.tr('This only changes which modules are shown. Your saved records stay.'))) {
                await repo.applyMode(m);
                await ref.read(settingsProvider.notifier).update((x) => x.copyWith(mode: m.key, seniorMode: m.senior ? true : null));
              }
            },
            itemBuilder: (c) => [for (final m in AppMode.all) PopupMenuItem(value: m, child: Text(c.tr(m.title)))],
          ),
        ],
      ),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(context.tr('Turning a module off hides it. Nothing you saved is deleted.')),
        ),
        for (final key in enabled)
          _moduleTile(context, Modules.byKey(key)!, true, () => repo.setModuleEnabled(key, false),
              up: () => repo.moveModule(key, -1), down: () => repo.moveModule(key, 1)),
        const Divider(),
        for (final m in Modules.all)
          if (!enabled.contains(m.key)) _moduleTile(context, m, false, m.ready ? () => repo.setModuleEnabled(m.key, true) : null),
      ]),
    );
  }

  Widget _moduleTile(BuildContext c, ModuleDef m, bool on, VoidCallback? toggle, {VoidCallback? up, VoidCallback? down}) => ListTile(
        leading: Icon(m.icon),
        title: Text(c.tr(m.title)),
        subtitle: m.ready ? null : Text(c.tr('Not built yet')),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (up != null) IconButton(tooltip: c.tr('Move up'), icon: const Icon(Icons.arrow_upward), onPressed: up),
          if (down != null) IconButton(tooltip: c.tr('Move down'), icon: const Icon(Icons.arrow_downward), onPressed: down),
          Switch(value: on, onChanged: toggle == null ? null : (_) => toggle()),
        ]),
      );
}

const cardLabels = {
  'tasks': "Today's tasks",
  'reminders': 'Upcoming reminders',
  'money': 'Money',
  'bills': 'Bills due this week',
  'shopping': 'Shopping',
  'wellness': 'Water today',
  'habits': 'Habits',
  'quick_actions': 'Quick add',
};

class DashboardSettings extends ConsumerWidget {
  const DashboardSettings({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final order = [...s.cardOrder.where(dashboardCards.contains), ...dashboardCards.where((c) => !s.cardOrder.contains(c))]
        .toList();
    void move(int i, int d) {
      final j = i + d;
      if (j < 0 || j >= order.length) return;
      final list = [...order];
      final x = list.removeAt(i);
      list.insert(j, x);
      n.update((v) => v.copyWith(cardOrder: list));
    }

    return Scaffold(
      appBar: ZAppBar(
        title: Text(context.tr('Home screen')),
        actions: [
          TextButton(
            onPressed: () => n.update((v) => v.copyWith(cardOrder: const [], hiddenCards: const [], compactDashboard: false)),
            child: Text(context.tr('Restore defaults')),
          ),
        ],
      ),
      body: ListView(children: [
        for (var i = 0; i < order.length; i++)
          ListTile(
            title: Text(context.tr(cardLabels[order[i]] ?? order[i])),
            leading: Checkbox(
              value: !s.hiddenCards.contains(order[i]),
              onChanged: (v) => n.update((x) => x.copyWith(
                  hiddenCards: v == true ? [...x.hiddenCards.where((h) => h != order[i])] : [...x.hiddenCards, order[i]])),
            ),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(tooltip: context.tr('Move up'), icon: const Icon(Icons.arrow_upward), onPressed: i == 0 ? null : () => move(i, -1)),
              IconButton(
                  tooltip: context.tr('Move down'),
                  icon: const Icon(Icons.arrow_downward),
                  onPressed: i == order.length - 1 ? null : () => move(i, 1)),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(context.tr('Cards for modules that are turned off are not shown.'), style: Theme.of(context).textTheme.bodySmall),
        ),
      ]),
    );
  }
}

class SecuritySettings extends ConsumerStatefulWidget {
  const SecuritySettings({super.key});
  @override
  ConsumerState<SecuritySettings> createState() => _SecuritySettingsState();
}

class _SecuritySettingsState extends ConsumerState<SecuritySettings> {
  bool? _hasPin;
  bool _bio = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final sec = ref.read(securityServiceProvider);
    final has = await sec.hasPin();
    final bio = await sec.biometricAvailable();
    if (mounted) {
      setState(() {
        _hasPin = has;
        _bio = bio;
      });
    }
  }

  Future<String?> _askPin(String title) async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 8,
          decoration: InputDecoration(helperText: c.tr('4 to 8 digits')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: Text(c.tr('OK'))),
        ],
      ),
    );
  }

  Future<void> _setPin() async {
    final sec = ref.read(securityServiceProvider);
    if (_hasPin == true) {
      final old = await _askPin(context.tr('Current PIN'));
      if (old == null || !await sec.verifyPin(old)) {
        if (mounted) showSnack(context, context.tr('Wrong PIN'));
        return;
      }
    }
    if (!mounted) return;
    final a = await _askPin(context.tr('New PIN'));
    if (a == null || !mounted) return;
    if (!SecurityServiceRules.valid(a)) {
      showSnack(context, context.tr('Use 4 to 8 digits.'));
      return;
    }
    final b = await _askPin(context.tr('Enter the new PIN again'));
    if (!mounted) return;
    if (a != b) {
      showSnack(context, context.tr('The two PINs did not match.'));
      return;
    }
    await sec.setPin(a);
    if (mounted) showSnack(context, context.tr('PIN saved'));
    await _refresh();
  }

  Future<void> _removePin() async {
    final sec = ref.read(securityServiceProvider);
    final old = await _askPin(context.tr('Current PIN'));
    if (old == null || !await sec.verifyPin(old)) {
      if (mounted) showSnack(context, context.tr('Wrong PIN'));
      return;
    }
    await sec.removePin();
    await ref.read(settingsProvider.notifier).update((x) => x.copyWith(appLock: false, biometricUnlock: false));
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final hasPin = _hasPin ?? false;
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Security'))),
      body: _hasPin == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(children: [
              ListTile(
                leading: const Icon(Icons.pin_outlined),
                title: Text(hasPin ? context.tr('Change PIN') : context.tr('Set a PIN')),
                subtitle: Text(context.tr('The PIN is stored only as a protected hash on this phone.')),
                onTap: _setPin,
              ),
              if (hasPin) ListTile(leading: const Icon(Icons.no_encryption_gmailerrorred_outlined), title: Text(context.tr('Remove PIN')), onTap: _removePin),
              SwitchListTile(
                title: Text(context.tr('Lock the app')),
                subtitle: Text(context.tr('Ask for the PIN when Zahi Life opens')),
                value: s.appLock && hasPin,
                onChanged: hasPin ? (v) => n.update((x) => x.copyWith(appLock: v)) : null,
              ),
              SwitchListTile(
                title: Text(context.tr('Unlock with fingerprint or face')),
                subtitle: Text(_bio ? context.tr('Uses your phone\'s own biometric check') : context.tr('Not available on this phone')),
                value: s.biometricUnlock && _bio && hasPin,
                onChanged: hasPin && _bio
                    ? (v) async {
                        if (v && !await ref.read(securityServiceProvider).authenticateBiometric(context.tr('Confirm to turn on'))) return;
                        await n.update((x) => x.copyWith(biometricUnlock: v));
                      }
                    : null,
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.key_off_outlined),
                title: Text(context.tr('Password vault')),
                subtitle: Text(context.tr('Turned off until a separate security review is done.')),
                enabled: false,
              ),
            ]),
    );
  }
}

/// Small static helper so the screen does not need to know the regex.
class SecurityServiceRules {
  static bool valid(String pin) => RegExp(r'^\d{4,8}$').hasMatch(pin);
}

class ReminderSettings extends StatelessWidget {
  const ReminderSettings({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: ZAppBar(title: Text(context.tr('Reminders and battery'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const ReminderHealthCard(),
          const SizedBox(height: 16),
          Text(
            context.tr('Some phones stop apps in the background to save battery. If reminders come late, allow Zahi Life to run '
                'without battery limits and allow exact alarms. Phone makers such as Xiaomi, Oppo, Vivo and Samsung have their own '
                'extra battery settings.'),
          ),
        ]),
      );
}

class PrivacySettings extends ConsumerWidget {
  const PrivacySettings({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Privacy and data'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(context.tr('Where your data lives'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(context.tr('Everything you save in Zahi Life stays in a database on this phone. There is no account and nothing is uploaded. '
            'Android cloud backup is turned off for this app, so make your own password-protected backup from Settings, Backup and restore.')),
        const SizedBox(height: 12),
        Text(context.tr('Permissions are asked only when you use a feature that needs them: notifications for reminders, location for '
            'place reminders, microphone for voice commands, camera for scanning.')),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => ref.read(systemServiceProvider).openAppSettings(),
          icon: const Icon(Icons.settings_applications_outlined),
          label: Text(context.tr('Open phone permission settings')),
        ),
        const Divider(height: 32),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(context.tr('Show ads')),
          subtitle: Text(context.tr('Off by default. This build only uses Google test ads, never on reminder, medicine or emergency screens.')),
          value: s.adsConsent ?? false,
          onChanged: (v) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(adsConsent: v)),
        ),
        if ((ref.watch(flagsProvider).value?.externalAI ?? false) && ProxyAiProvider.configuredUrl.startsWith('https://'))
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.tr('Online help for voice commands')),
            subtitle: Text(context.tr('When a command is not understood on the phone, its text is sent to the Zahi Tech server once. '
                'Off by default. Recordings and your records are never sent.')),
            value: s.cloudAiConsent,
            onChanged: (v) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(cloudAiConsent: v)),
          )
        else
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.tr('Online help for voice commands')),
            subtitle: Text(context.tr('Off in this version. Voice commands are understood on the phone.')),
          ),
        const Divider(height: 32),
        Text(context.tr('Erase everything'), style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Theme.of(context).colorScheme.error)),
        const SizedBox(height: 6),
        Text(context.tr('Deletes all records, notes, reminders and settings on this phone. This cannot be undone.')),
        const SizedBox(height: 8),
        FilledButton.tonal(
          style: FilledButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
          onPressed: () => _erase(context, ref),
          child: Text(context.tr('Erase all data')),
        ),
      ]),
    );
  }

  Future<void> _erase(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController();
    final word = context.tr('DELETE');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.tr('Erase all data?')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(c.tr('Type {word} to confirm.', {'word': word})),
          TextField(controller: ctrl, autofocus: true),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim() == word), child: Text(c.tr('Erase'))),
        ],
      ),
    );
    if (ok != true) return;
    final db = ref.read(databaseProvider);
    final cur = ref.read(settingsProvider).currency;
    await ref.read(notificationServiceProvider).cancelAll();
    await db.wipeAllData(currency: cur);
    await ref.read(securityServiceProvider).removePin();
    await ref.read(geofenceServiceProvider).syncWithOs();
    await ref.read(settingsProvider.notifier).update((_) => const AppSettings());
    if (context.mounted) context.go('/onboarding');
  }
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: ZAppBar(title: Text(context.tr('About Zahi Life'))),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          const Center(child: BrandMark()),
          const SizedBox(height: 12),
          Center(child: Text('Zahi Life', style: Theme.of(context).textTheme.headlineSmall)),
          Center(child: Text('One App. Every Day. Everyone.', style: Theme.of(context).textTheme.bodyMedium)),
          Center(child: Text(context.tr('Version {v} · Zahi Tech', {'v': appVersion}), style: Theme.of(context).textTheme.bodySmall)),
          const SizedBox(height: 24),
          Text(context.tr('Health and medicine features are for personal tracking only. They do not diagnose or treat anything. '
              'Ask a doctor about any health concern.')),
          const SizedBox(height: 12),
          Text(context.tr('Money features keep records only. Zahi Life does not hold, move or invest money.')),
          const SizedBox(height: 12),
          Text(context.tr('Reminders depend on your phone allowing notifications and alarms, so their exact timing cannot be guaranteed.')),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: () => showLicensePage(context: context, applicationName: 'Zahi Life', applicationVersion: appVersion),
            child: Text(context.tr('Open source licences')),
          ),
        ]),
      );
}
