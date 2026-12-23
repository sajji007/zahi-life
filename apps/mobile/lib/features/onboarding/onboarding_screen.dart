import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/modules.dart';
import '../../app/providers.dart';
import '../../core/branding.dart';
import '../../localization/l10n.dart';
import '../../shared/brand_mark.dart';

class CountryOption {
  const CountryOption(this.code, this.name, this.currency);
  final String code;
  final String name;
  final String currency;
}

const countryOptions = <CountryOption>[
  CountryOption('PK', 'Pakistan', 'PKR'),
  CountryOption('IN', 'India', 'INR'),
  CountryOption('AE', 'United Arab Emirates', 'AED'),
  CountryOption('SA', 'Saudi Arabia', 'SAR'),
  CountryOption('GB', 'United Kingdom', 'GBP'),
  CountryOption('US', 'United States', 'USD'),
  CountryOption('BD', 'Bangladesh', 'BDT'),
  CountryOption('TR', 'Türkiye', 'TRY'),
  CountryOption('QA', 'Qatar', 'QAR'),
  CountryOption('OM', 'Oman', 'OMR'),
  CountryOption('KW', 'Kuwait', 'KWD'),
  CountryOption('MY', 'Malaysia', 'MYR'),
  CountryOption('CA', 'Canada', 'CAD'),
  CountryOption('AU', 'Australia', 'AUD'),
  CountryOption('DE', 'Germany', 'EUR'),
  CountryOption('FR', 'France', 'EUR'),
  CountryOption('ES', 'Spain', 'EUR'),
];

const currencyOptions = ['PKR', 'INR', 'AED', 'SAR', 'GBP', 'USD', 'EUR', 'BDT', 'TRY', 'QAR', 'OMR', 'KWD', 'MYR', 'CAD', 'AUD'];

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _page = PageController();
  int _step = 0;
  late String _language = ref.read(settingsProvider).language;
  String _country = 'PK';
  String _currency = 'PKR';
  String _mode = 'personal';
  late Set<String> _modules = AppMode.byKey('personal').modules.toSet();
  final _name = TextEditingController();
  bool _saving = false;

  static const _steps = 6;

  void _next() {
    if (_step < _steps - 1) {
      setState(() => _step++);
      _page.animateToPage(_step, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  void _back() {
    if (_step > 0) {
      setState(() => _step--);
      _page.animateToPage(_step, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  Future<void> _finish() async {
    setState(() => _saving = true);
    final mode = AppMode.byKey(_mode);
    final ordered = [
      ...mode.modules.where(_modules.contains),
      ...Modules.keys.where((k) => _modules.contains(k) && !mode.modules.contains(k)),
    ];
    await ref.read(settingsRepoProvider).setEnabledModules(ordered);
    final name = _name.text.trim();
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(
          onboarded: true,
          language: _language,
          country: _country,
          currency: _currency,
          mode: _mode,
          displayName: name.isEmpty ? null : name,
          seniorMode: mode.senior ? true : s.seniorMode,
        ));
    if (mounted) context.go('/home');
  }

  @override
  void dispose() {
    _page.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _setLanguage(String code) async {
    setState(() => _language = code);
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(language: code));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          if (_step > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: Row(children: [
                IconButton(onPressed: _back, icon: const Icon(Icons.arrow_back), tooltip: context.tr('Back')),
                Expanded(child: LinearProgressIndicator(value: _step / (_steps - 1))),
              ]),
            ),
          Expanded(
            child: PageView(
              controller: _page,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _welcome(t),
                _languageStep(t),
                _countryStep(t),
                _modeStep(t),
                _moduleStep(t),
                _profileStep(t),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _pad(List<Widget> children, {Widget? bottom}) => Column(children: [
        Expanded(child: ListView(padding: const EdgeInsets.all(24), children: children)),
        if (bottom != null) Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 24), child: bottom),
      ]);

  Widget _nextButton(String label, VoidCallback? onPressed) =>
      SizedBox(width: double.infinity, height: 52, child: FilledButton(onPressed: onPressed, child: Text(label)));

  Widget _welcome(ThemeData t) => _pad([
        const SizedBox(height: 48),
        const Center(child: BrandMark(size: 96)),
        const SizedBox(height: 24),
        Text(Brand.productName, textAlign: TextAlign.center, style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(context.tr(Brand.tagline), textAlign: TextAlign.center, style: t.textTheme.titleMedium),
        const SizedBox(height: 24),
        Text(
          context.tr('Money, tasks, reminders, shopping and notes in one place. Everything is saved on this phone and works without internet.'),
          textAlign: TextAlign.center,
          style: t.textTheme.bodyLarge,
        ),
      ], bottom: _nextButton(context.tr('Get started'), _next));

  Widget _languageStep(ThemeData t) => _pad([
        Text(context.tr('Choose your language'), style: t.textTheme.headlineSmall),
        const SizedBox(height: 16),
        RadioGroup<String>(
          groupValue: _language,
          onChanged: (v) {
            if (v != null) _setLanguage(v);
          },
          child: Column(children: [
            for (final l in appLanguages)
              RadioListTile<String>(
                value: l.code,
                enabled: l.ready,
                title: Text(l.nativeName),
                subtitle: Text(l.ready ? l.englishName : '${l.englishName} · ${context.tr('coming soon')}'),
              ),
          ]),
        ),
      ], bottom: _nextButton(context.tr('Continue'), _next));

  Widget _countryStep(ThemeData t) => _pad([
        Text(context.tr('Country and currency'), style: t.textTheme.headlineSmall),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _country,
          decoration: InputDecoration(labelText: context.tr('Country')),
          items: [for (final c in countryOptions) DropdownMenuItem(value: c.code, child: Text(c.name))],
          onChanged: (v) => setState(() {
            _country = v!;
            _currency = countryOptions.firstWhere((c) => c.code == v).currency;
          }),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          isExpanded: true,
          key: ValueKey(_currency),
          initialValue: _currency,
          decoration: InputDecoration(labelText: context.tr('Currency')),
          items: [for (final c in {...currencyOptions, _currency}) DropdownMenuItem(value: c, child: Text(c))],
          onChanged: (v) => setState(() => _currency = v!),
        ),
        const SizedBox(height: 12),
        Text(context.tr('You can change these later in Settings.'), style: t.textTheme.bodySmall),
      ], bottom: _nextButton(context.tr('Continue'), _next));

  Widget _modeStep(ThemeData t) => _pad([
        Text(context.tr('How will you use Zahi Life?'), style: t.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(context.tr('This only picks your starting modules. Nothing is locked.'), style: t.textTheme.bodyMedium),
        const SizedBox(height: 12),
        for (final m in AppMode.all)
          Card(
            color: _mode == m.key ? t.colorScheme.primaryContainer : null,
            child: ListTile(
              leading: Icon(m.icon),
              title: Text(context.tr(m.title)),
              subtitle: Text(context.tr(m.description)),
              trailing: _mode == m.key ? const Icon(Icons.check_circle) : null,
              onTap: () => setState(() {
                _mode = m.key;
                _modules = m.modules.toSet();
              }),
            ),
          ),
      ], bottom: _nextButton(context.tr('Continue'), _next));

  Widget _moduleStep(ThemeData t) => _pad([
        Text(context.tr('Choose your modules'), style: t.textTheme.headlineSmall),
        const SizedBox(height: 8),
        for (final m in Modules.all.where((m) => m.ready))
          CheckboxListTile(
            value: _modules.contains(m.key),
            onChanged: (v) => setState(() => v! ? _modules.add(m.key) : _modules.remove(m.key)),
            secondary: Icon(m.icon),
            title: Text(context.tr(m.title)),
          ),
      ], bottom: _nextButton(context.tr('Continue'), _modules.isEmpty ? null : _next));

  Widget _profileStep(ThemeData t) => _pad([
        Text(context.tr('What should we call you?'), style: t.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(context.tr('Optional. Used only for the greeting on this phone.'), style: t.textTheme.bodyMedium),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: context.tr('Your name (optional)')),
        ),
        const SizedBox(height: 24),
        Card(
          child: ListTile(
            leading: const Icon(Icons.lock_outline),
            title: Text(context.tr('No account needed')),
            subtitle: Text(context.tr('Your data stays on this phone. Online backup and sync can be added later and are off by default.')),
          ),
        ),
      ], bottom: _nextButton(_saving ? context.tr('Saving…') : context.tr('Start using Zahi Life'), _saving ? null : _finish));
}
