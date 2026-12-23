import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide Intent;

import '../../core/branding.dart';

import '../../app/providers.dart';
import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/recurrence_picker.dart';
import '../../shared/widgets.dart';
import '../../services/speech_service.dart';
import 'voice_language.dart';
import 'command_executor.dart';
import 'engine/intent.dart';
import 'ai/ai_providers.dart';
import '../../core/digits.dart';
import 'listen_request.dart';

const intentLabels = {
  Intent.addExpense: 'Add expense',
  Intent.addIncome: 'Add income',
  Intent.addDebt: 'Debt record',
  Intent.addReminder: 'Reminder',
  Intent.addShoppingItem: 'Shopping items',
  Intent.addTask: 'Task',
  Intent.addNote: 'Note',
  Intent.addMedicationReminder: 'Medicine reminder',
  Intent.addBill: 'Bill',
  Intent.addSavingsGoal: 'Savings goal',
  Intent.createLocationReminder: 'Location reminder',
  Intent.recordWater: 'Water',
  Intent.recordWeight: 'Weight',
  Intent.searchRecords: 'Search',
  Intent.unknown: 'Not sure',
};

const placeKinds = ['home', 'office', 'school', 'market', 'hospital', 'pharmacy'];
const placeKindLabels = {
  'home': 'Home',
  'office': 'Office',
  'school': 'School',
  'market': 'Market',
  'hospital': 'Hospital',
  'pharmacy': 'Pharmacy',
};

String _assumptionText(BuildContext c, String a) {
  if (a.startsWith('time:')) return c.tr('No time given, so I used {t}', {'t': a.substring(5)});
  if (a.startsWith('currency:')) return c.tr('Currency taken as {c}', {'c': a.substring(9)});
  return switch (a) {
    'date:tomorrow' => c.tr('"Kal" read as tomorrow'),
    'date:yesterday' => c.tr('"Kal" read as yesterday'),
    'date:day_after_tomorrow' => c.tr('"Parson" read as the day after tomorrow'),
    'date:day_before_yesterday' => c.tr('"Parson" read as the day before yesterday'),
    'glass:250ml' => c.tr('One glass counted as 250 ml'),
    'kind:expense_guess' => c.tr('You said an amount, so I took it as money spent. Change it if it is something else.'),
    _ => a,
  };
}

class _Exchange {
  _Exchange(this.said);
  final String said;
  String? answer;
  bool error = false;
}

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});
  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _input = TextEditingController();
  final _log = <_Exchange>[];
  bool _listening = false;
  late final SpeechService _speech;
  String _partial = '';

  @override
  void initState() {
    super.initState();
    _speech = ref.read(speechServiceProvider);
    if (ref.read(listenRequestProvider) > 0) WidgetsBinding.instance.addPostFrameCallback((_) => _listen());
  }

  @override
  void dispose() {
    if (_listening) _speech.cancel();
    _input.dispose();
    super.dispose();
  }

  int _session = 0;

  /// Ends listening once, however the phone reports it: with what was heard,
  /// or with a plain reason. The screen never stays stuck on "Listening…".
  void _finish(int session, String heard, SpeechProblem? problem) {
    if (!mounted || session != _session || !_listening) return;
    setState(() => _listening = false);
    if (heard.trim().isNotEmpty) {
      _handle(heard);
      return;
    }
    showSnack(
      context,
      switch (problem) {
        SpeechProblem.noInternet => context.tr('Voice needs internet on this phone. You can type the command instead.'),
        SpeechProblem.noPermission => context.tr('Allow the microphone for Zahi Life in the phone settings.'),
        SpeechProblem.languageMissing => context.tr('This phone does not have this voice language. Choose English or type the command.'),
        _ => context.tr('I did not hear anything. Tap the mic and speak again.'),
      },
      actionLabel: problem == SpeechProblem.noPermission ? context.tr('Open') : null,
      onAction: () => ref.read(systemServiceProvider).openAppSettings(),
    );
  }

  Future<void> _listen() async {
    final speech = _speech;
    if (_listening) {
      final session = _session;
      try {
        await speech.stop();
      } catch (_) {}
      // The last words normally arrive by themselves; if not, use what is on screen.
      await Future<void>.delayed(const Duration(milliseconds: 900));
      _finish(session, _partial, null);
      return;
    }
    final session = ++_session;
    try {
      final choice = await ref.read(voiceLanguageProvider.future);
      if (!mounted) return;
      final locale = await speech.localeFor(resolveVoiceLanguage(choice, ref.read(settingsProvider).language));
      if (!mounted || session != _session) return;
      setState(() {
        _listening = true;
        _partial = '';
      });
      await speech.listen(
        localeId: locale,
        onText: (t, isFinal) {
          if (!mounted || session != _session || !_listening) return;
          setState(() => _partial = t);
          if (isFinal) _finish(session, t, null);
        },
        onEnd: (problem) => _finish(session, _partial, problem),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _listening = false);
      showSnack(context, context.tr('Voice input is not available here. You can type the command instead.'));
    }
  }

  Future<void> _handle(String text) async {
    final s = ref.read(settingsProvider);
    final ex = _Exchange(text);
    setState(() {
      _log.insert(0, ex);
      _input.clear();
      _partial = '';
    });
    final parsed = await ref.read(aiRouterProvider).interpret(text, language: s.language);
    if (!mounted) return;
    if (parsed == null) {
      setState(() {
        ex.answer = context.tr('Sorry, I did not understand that. Try one of the examples below.');
        ex.error = true;
      });
      return;
    }
    final draft = CommandDraft.from(parsed, defaultCurrency: s.currency);
    CommandDraft? confirmed = draft;
    if (parsed.needsConfirmation) {
      confirmed = await showFormSheet<CommandDraft>(
          context, (c) => CommandPreview(draft: draft, assumptions: parsed.assumptions, original: text));
    }
    if (!mounted) return;
    if (confirmed == null) {
      setState(() => ex.answer = context.tr('Cancelled. Nothing was saved.'));
      return;
    }
    await _execute(ex, confirmed);
  }

  Future<void> _execute(_Exchange ex, CommandDraft d) async {
    try {
      final r = await ref.read(commandExecutorProvider).execute(d);
      if (!mounted) return;
      setState(() => ex.answer = context.tr(r.message, r.args));
      if (r.searchQuery != null) {
        context.push('/search?q=${Uri.encodeQueryComponent(r.searchQuery!)}');
        return;
      }
      showSnack(context, context.tr(r.message, r.args), actionLabel: r.undo == null ? null : context.tr('Undo'), onAction: () async {
        await r.undo?.call();
        if (mounted) setState(() => ex.answer = context.tr('Undone. Nothing is saved.'));
      });
    } on CommandFailure catch (f) {
      if (!mounted) return;
      setState(() {
        ex.answer = context.tr(f.message, f.args.map((k, v) => MapEntry(k, k == 'place' ? context.tr(placeKindLabels[v] ?? '$v') : v)));
        ex.error = true;
      });
      if (f.route != null) {
        showSnack(context, ex.answer!, actionLabel: context.tr('Open'), onAction: () => context.push(f.route!));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        ex.answer = context.tr('Could not save: {e}', {'e': e.toString()});
        ex.error = true;
      });
    }
  }

  static const _examples = [
    'Aaj 500 rupay petrol',
    'Kal subah 9 baje doctor ki appointment yaad dilana',
    'Ali ne mujhe 2000 dene hain',
    'Doodh, anday aur cheeni shopping list mein dalo',
    'Ghar pohanch kar dawa yaad dilana',
    'Do glass pani piya',
    'Bijli ka bill 3500 das tareekh ko',
  ];

  @override
  Widget build(BuildContext context) {
    final large = ref.watch(settingsProvider).effectiveLargeIcons;
    // The mic buttons on other screens ask here, every time they are pressed.
    ref.listen(listenRequestProvider, (_, _) {
      if (!_listening) _listen();
    });
    return Scaffold(
      appBar: ZAppBar(title: Text(context.tr('Assistant'))),
      body: Column(children: [
        Expanded(
          child: ListView(
            reverse: false,
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: Semantics(
                  button: true,
                  label: _listening ? context.tr('Stop listening') : context.tr('Speak a command'),
                  child: GestureDetector(
                    onTap: _listen,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: large ? 128 : 104,
                      height: large ? 128 : 104,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          center: const Alignment(-0.35, -0.45),
                          colors: _listening
                              ? const [Color(0xFFFF8A8A), Brand.rose, Color(0xFF9F1239)]
                              : const [Color(0xFF8DA8FF), Brand.indigo, Color(0xFF312E81)],
                          stops: const [0, 0.55, 1],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (_listening ? Brand.rose : Brand.indigo).withValues(alpha: 0.45),
                            blurRadius: _listening ? 30 : 20,
                            spreadRadius: _listening ? 8 : 1,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Icon(_listening ? Icons.stop : Icons.mic, size: large ? 56 : 44, color: Colors.white),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _listening
                    ? (_partial.isEmpty ? context.tr('Listening…') : _partial)
                    : context.tr('Tap the mic and speak in Urdu, Roman Urdu or English. I always show you what I understood before saving money or health records.'),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Center(
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: 'auto', label: Text(context.tr('App language'))),
                    const ButtonSegment(value: 'ur', label: Text('اردو')),
                    const ButtonSegment(value: 'en', label: Text('English')),
                  ],
                  selected: {ref.watch(voiceLanguageProvider).value ?? 'auto'},
                  onSelectionChanged: (v) => ref.read(voiceLanguageProvider.notifier).set(v.first),
                ),
              ),
              const SizedBox(height: 16),
              for (final ex in _log)
                Card(
                  child: ListTile(
                    title: Text(ex.said),
                    subtitle: ex.answer == null
                        ? const LinearProgressIndicator()
                        : Text(ex.answer!, style: ex.error ? TextStyle(color: Theme.of(context).colorScheme.error) : null),
                    leading: Icon(ex.error ? Icons.error_outline : Icons.record_voice_over_outlined),
                  ),
                ),
              if (_log.isEmpty) ...[
                Text(context.tr('Try saying'), style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in _examples) ActionChip(label: Text(e), onPressed: () => _handle(e)),
                ]),
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: TextField(
              controller: _input,
              textInputAction: TextInputAction.send,
              onSubmitted: (v) {
                if (v.trim().isNotEmpty) _handle(v);
              },
              decoration: InputDecoration(
                hintText: context.tr('Or type a command'),
                suffixIcon: IconButton(
                  tooltip: context.tr('Send'),
                  icon: const Icon(Icons.send),
                  onPressed: () {
                    if (_input.text.trim().isNotEmpty) _handle(_input.text);
                  },
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Editable preview of what the assistant understood. Returns the edited draft
/// on Save, or null on Cancel.
class CommandPreview extends ConsumerStatefulWidget {
  const CommandPreview({super.key, required this.draft, this.assumptions = const [], required this.original});
  final CommandDraft draft;
  final List<String> assumptions;
  final String original;
  @override
  ConsumerState<CommandPreview> createState() => _CommandPreviewState();
}

class _CommandPreviewState extends ConsumerState<CommandPreview> {
  late final CommandDraft d = widget.draft;
  late final _amount = TextEditingController(text: d.amountText);
  late final _title = TextEditingController(text: d.title);
  late final _person = TextEditingController(text: d.person);
  late final _items = TextEditingController(text: d.items.join(', '));
  late final _qty = TextEditingController(text: d.quantity == null ? '' : _num(d.quantity!));
  List<String> _problems = [];

  static String _num(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  bool get _money => const {Intent.addExpense, Intent.addIncome, Intent.addDebt, Intent.addBill, Intent.addSavingsGoal}.contains(d.intent);
  bool get _hasTitle => !const {Intent.addExpense, Intent.addIncome, Intent.addDebt, Intent.addShoppingItem, Intent.recordWater, Intent.recordWeight}
      .contains(d.intent);
  bool get _hasWhen => const {
        Intent.addExpense,
        Intent.addIncome,
        Intent.addReminder,
        Intent.addMedicationReminder,
        Intent.addBill,
        Intent.addTask,
        Intent.addDebt,
      }.contains(d.intent);
  bool get _hasRecurrence => const {Intent.addReminder, Intent.addMedicationReminder, Intent.addBill}.contains(d.intent);

  String _titleLabel(BuildContext c) => switch (d.intent) {
        Intent.addBill => c.tr('Bill name'),
        Intent.addSavingsGoal => c.tr('Goal name'),
        Intent.searchRecords => c.tr('Search for'),
        Intent.addNote => c.tr('Note'),
        Intent.addExpense || Intent.addIncome => c.tr('Description'),
        _ => c.tr('What'),
      };

  void _sync() {
    d.amountText = _amount.text;
    d.title = _title.text;
    d.person = _person.text;
    d.items = _items.text.split(RegExp(r'[,\n]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    d.quantity = readDouble(_qty.text);
  }

  @override
  Widget build(BuildContext context) {
    final fmt = ref.watch(fmtProvider);
    final fieldNames = {
      'amount': context.tr('Amount'),
      'person': context.tr('Person'),
      'time': context.tr('Time'),
      'dueDate': context.tr('Due date'),
      'description': context.tr('Description'),
      'items': context.tr('Items'),
      'place': context.tr('Place'),
      'query': context.tr('Search for'),
      'intent': context.tr('Type'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('Check before saving'), style: Theme.of(context).textTheme.titleLarge),
      Text('“${widget.original}”', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      DropdownButtonFormField<Intent>(
        isExpanded: true,
        initialValue: d.intent,
        decoration: InputDecoration(labelText: context.tr('Type')),
        items: [
          for (final i in Intent.values)
            if (i != Intent.unknown) DropdownMenuItem(value: i, child: Text(context.tr(intentLabels[i]!))),
        ],
        onChanged: (v) => setState(() => d.intent = v ?? d.intent),
      ),
      if (_money)
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: context.tr('Amount'), suffixText: d.currency),
        ),
      if (d.intent == Intent.addExpense || d.intent == Intent.addIncome)
        FutureWidget<List<String>>(
          keys: [d.intent],
          create: () async => [
            for (final c in await ref.read(financeRepoProvider).categories(d.intent == Intent.addExpense ? 'expense' : 'income')) c.name
          ],
          builder: (c, names) => DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: names.contains(d.category) ? d.category : null,
            decoration: InputDecoration(labelText: c.tr('Category')),
            items: [
              DropdownMenuItem(value: null, child: Text(c.tr('Other'))),
              for (final n in names) DropdownMenuItem(value: n, child: Text(c.tr(n))),
            ],
            onChanged: (v) => d.category = v,
          ),
        ),
      if (d.intent == Intent.addDebt) ...[
        TextField(controller: _person, decoration: InputDecoration(labelText: context.tr('Person'))),
        const SizedBox(height: 8),
        SegmentedButton<DebtDirection>(
          segments: [
            ButtonSegment(value: DebtDirection.receivable, label: Text(context.tr('They owe me'))),
            ButtonSegment(value: DebtDirection.payable, label: Text(context.tr('I owe them'))),
          ],
          selected: {d.debtDirection},
          onSelectionChanged: (s) => setState(() => d.debtDirection = s.first),
        ),
      ],
      if (_hasTitle) TextField(controller: _title, decoration: InputDecoration(labelText: _titleLabel(context))),
      if (d.intent == Intent.addShoppingItem)
        TextField(controller: _items, decoration: InputDecoration(labelText: context.tr('Items (comma separated)'))),
      if (d.intent == Intent.recordWater || d.intent == Intent.recordWeight)
        TextField(
          controller: _qty,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: d.intent == Intent.recordWater ? context.tr('Water (ml)') : context.tr('Weight (kg)')),
        ),
      if (_hasWhen)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event),
          title: Text(d.when == null ? context.tr('Pick date and time') : fmt.dateTime(d.when!)),
          trailing: d.when == null ? null : IconButton(tooltip: context.tr('Clear'), icon: const Icon(Icons.clear), onPressed: () => setState(() => d.when = null)),
          onTap: () async {
            final v = await pickDateTime(context, initial: d.when);
            if (v != null) setState(() => d.when = v);
          },
        ),
      if (_hasRecurrence)
        RecurrencePicker(
          value: recurrenceFromKeyword(d.recurrence),
          onChanged: (r) => setState(() => d.recurrence = r.encode()),
        ),
      if (d.intent == Intent.createLocationReminder) ...[
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: d.placeKind,
          decoration: InputDecoration(labelText: context.tr('Place')),
          items: [for (final k in placeKinds) DropdownMenuItem(value: k, child: Text(context.tr(placeKindLabels[k]!)))],
          onChanged: (v) => setState(() => d.placeKind = v),
        ),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'enter', label: Text(context.tr('When I arrive'))),
            ButtonSegment(value: 'exit', label: Text(context.tr('When I leave'))),
          ],
          selected: {d.transition},
          onSelectionChanged: (s) => setState(() => d.transition = s.first),
        ),
        if (d.windowStartMin != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(context.tr('Only after {t}', {'t': fmt.minutes(d.windowStartMin!)})),
          ),
      ],
      if (widget.assumptions.isNotEmpty) ...[
        const SizedBox(height: 8),
        for (final a in widget.assumptions)
          Row(children: [
            const Icon(Icons.info_outline, size: 16),
            const SizedBox(width: 6),
            Expanded(child: Text(_assumptionText(context, a), style: Theme.of(context).textTheme.bodySmall)),
          ]),
      ],
      if (_problems.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            context.tr('Please fill in: {fields}', {'fields': _problems.map((p) => fieldNames[p] ?? p).join(', ')}),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      const SizedBox(height: 16),
      Row(children: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('Cancel'))),
        const Spacer(),
        FilledButton(
          onPressed: () {
            _sync();
            final p = d.problems();
            if (p.isNotEmpty) {
              setState(() => _problems = p);
              return;
            }
            Navigator.pop(context, d);
          },
          child: Text(context.tr('Save')),
        ),
      ]),
    ]);
  }
}
