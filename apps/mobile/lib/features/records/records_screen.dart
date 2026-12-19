import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/money.dart';
import '../../database/app_database.dart';
import '../../localization/l10n.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../wellness/wellness_screen.dart' show syncRemindersFromRef;
import 'records_repository.dart';

final recordsRepoProvider = Provider((ref) => RecordsRepository(ref.watch(databaseProvider), ref.watch(reminderRepoProvider)));

class RecordsScreen extends ConsumerWidget {
  const RecordsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: ZAppBar(
            title: Text(context.tr('Family, home & vehicles')),
            bottom: TabBar(isScrollable: true, tabs: [
              Tab(text: context.tr('Family')),
              Tab(text: context.tr('Vehicles')),
              Tab(text: context.tr('Home')),
              Tab(text: context.tr('Warranties')),
            ]),
          ),
          body: const TabBarView(children: [_FamilyTab(), _VehiclesTab(), _HomeTab(), _WarrantiesTab()]),
          floatingActionButton: Builder(
            builder: (c) => FloatingActionButton.extended(
              heroTag: 'records_add',
              icon: const Icon(Icons.add),
              label: Text(context.tr('Add')),
              onPressed: () {
                final i = DefaultTabController.of(c).index;
                final form = switch (i) {
                  0 => const FamilyForm(),
                  1 => const VehicleForm(),
                  2 => const HomeItemForm(),
                  _ => const WarrantyForm(),
                } as Widget;
                showFormSheet<void>(c, (_) => form);
              },
            ),
          ),
        ),
      );
}

String? _nz(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

/// A tappable row that picks an optional date.
class DateRow extends ConsumerWidget {
  const DateRow({super.key, required this.label, required this.value, required this.onChanged, this.first, this.icon});
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final DateTime? first;
  final IconData? icon;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.watch(fmtProvider);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon ?? Icons.event_outlined),
      title: Text(context.tr(label)),
      subtitle: Text(value == null ? context.tr('Not set') : fmt.date(value!)),
      trailing: value == null ? null : IconButton(tooltip: context.tr('Clear'), icon: const Icon(Icons.clear), onPressed: () => onChanged(null)),
      onTap: () async {
        final d = await pickDateTime(context, initial: value, withTime: false, first: first ?? DateTime(1900));
        if (d != null) onChanged(d);
      },
    );
  }
}

Future<void> _save(BuildContext context, WidgetRef ref, Future<void> Function() run) async {
  try {
    await run();
    await syncRemindersFromRef(ref);
    if (context.mounted) Navigator.pop(context);
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

Widget _formTitle(BuildContext context, String text) =>
    Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(context.tr(text), style: Theme.of(context).textTheme.titleLarge));

Widget _text(BuildContext context, TextEditingController c, String label, {TextInputType? type, bool autofocus = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        controller: c,
        autofocus: autofocus,
        keyboardType: type,
        textCapitalization: type == null ? TextCapitalization.sentences : TextCapitalization.none,
        decoration: InputDecoration(labelText: context.tr(label)),
      ),
    );

String? _dueLabel(BuildContext context, Fmt fmt, String label, DateTime? at) {
  if (at == null) return null;
  final days = DateTime(at.year, at.month, at.day).difference(DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day)).inDays;
  final when = days < 0
      ? context.tr('expired {date}', {'date': fmt.date(at)})
      : days == 0
          ? context.tr('today')
          : context.tr('{date} ({n} days)', {'date': fmt.date(at), 'n': days});
  return '${context.tr(label)}: $when';
}

// Family -----------------------------------------------------------------------

class _FamilyTab extends ConsumerWidget {
  const _FamilyTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(recordsRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return StreamWidget<List<FamilyMemberRow>>(
      create: repo.watchFamily,
      builder: (c, list) => list.isEmpty
          ? EmptyState(
              icon: Icons.family_restroom_outlined,
              text: c.tr('Add family members to keep birthdays and their documents together.'),
              actionLabel: c.tr('Add person'),
              onAction: () => showFormSheet<void>(c, (_) => const FamilyForm()),
            )
          : ListView(padding: const EdgeInsets.only(bottom: 96), children: [
              for (final f in list)
                ListTile(
                  leading: CircleAvatar(child: Text(f.name.characters.first.toUpperCase())),
                  title: Text(f.name),
                  subtitle: Text([
                    if (f.relation != null) f.relation!,
                    if (f.birthDate != null) c.tr('Birthday {date}', {'date': fmt.date(f.birthDate!)}),
                  ].join(' · ')),
                  onTap: () => showFormSheet<void>(c, (_) => FamilyForm(member: f)),
                ),
            ]),
    );
  }
}

class FamilyForm extends ConsumerStatefulWidget {
  const FamilyForm({super.key, this.member});
  final FamilyMemberRow? member;
  @override
  ConsumerState<FamilyForm> createState() => _FamilyFormState();
}

class _FamilyFormState extends ConsumerState<FamilyForm> {
  late final _name = TextEditingController(text: widget.member?.name);
  late final _relation = TextEditingController(text: widget.member?.relation);
  late final _note = TextEditingController(text: widget.member?.note);
  late DateTime? _birth = widget.member?.birthDate;

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(recordsRepoProvider);
    final m = widget.member;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _formTitle(context, m == null ? 'Add person' : 'Edit person'),
      _text(context, _name, 'Name', autofocus: m == null),
      _text(context, _relation, 'Relation (e.g. mother, son)'),
      DateRow(label: 'Birthday', value: _birth, onChanged: (d) => setState(() => _birth = d), icon: Icons.cake_outlined),
      if (_birth != null)
        Text(context.tr('A yearly birthday reminder is added.'), style: Theme.of(context).textTheme.bodySmall),
      _text(context, _note, 'Note'),
      const SizedBox(height: 8),
      Row(children: [
        if (m != null)
          TextButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: Text(context.tr('Delete')),
            onPressed: () async {
              final ok = await confirmDialog(context, title: context.tr('Delete {name}?', {'name': m.name}), confirm: context.tr('Delete'), danger: true);
              if (ok && context.mounted) await _save(context, ref, () => repo.deleteFamilyMember(m.id));
            },
          ),
        const Spacer(),
        FilledButton(
          onPressed: () => _save(context, ref,
              () => repo.saveFamilyMember(id: m?.id, name: _name.text, relation: _relation.text, birthDate: _birth, note: _note.text)),
          child: Text(context.tr('Save')),
        ),
      ]),
    ]);
  }
}

// Vehicles ---------------------------------------------------------------------

class _VehiclesTab extends ConsumerWidget {
  const _VehiclesTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(recordsRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return StreamWidget<List<VehicleRow>>(
      create: repo.watchVehicles,
      builder: (c, list) => list.isEmpty
          ? EmptyState(
              icon: Icons.directions_car_outlined,
              text: c.tr('Track fuel, services, insurance and token tax for your car or bike.'),
              actionLabel: c.tr('Add vehicle'),
              onAction: () => showFormSheet<void>(c, (_) => const VehicleForm()),
            )
          : ListView(padding: const EdgeInsets.only(bottom: 96), children: [
              for (final v in list)
                SectionCard(
                  title: v.name,
                  icon: Icons.directions_car_outlined,
                  onTap: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => VehicleScreen(vehicleId: v.id))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (v.makeModel != null || v.plateNo != null) Text([?v.makeModel, ?v.plateNo].join(' · ')),
                    if (v.odometerKm != null) Text(c.tr('Odometer: {km} km', {'km': fmt.number(v.odometerKm!)})),
                    ?(_dueLabel(c, fmt, 'Insurance', v.insuranceExpiry) == null ? null : Text(_dueLabel(c, fmt, 'Insurance', v.insuranceExpiry)!)),
                    ?(_dueLabel(c, fmt, 'Registration', v.registrationExpiry) == null
                        ? null
                        : Text(_dueLabel(c, fmt, 'Registration', v.registrationExpiry)!)),
                  ]),
                ),
            ]),
    );
  }
}

class VehicleScreen extends ConsumerWidget {
  const VehicleScreen({super.key, required this.vehicleId});
  final String vehicleId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(recordsRepoProvider);
    final db = ref.watch(databaseProvider);
    final fmt = ref.watch(fmtProvider);
    return StreamWidget<VehicleRow?>(
      create: () => (db.select(db.vehicles)..where((v) => v.id.equals(vehicleId))).watchSingleOrNull(),
      builder: (c, v) {
        if (v == null) return Scaffold(appBar: ZAppBar(), body: Center(child: Text(c.tr('This vehicle was deleted.'))));
        return Scaffold(
          appBar: ZAppBar(title: Text(v.name), actions: [
            IconButton(
              tooltip: c.tr('Edit'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => showFormSheet<void>(c, (_) => VehicleForm(vehicle: v)),
            ),
          ]),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'vehicle_log',
            onPressed: () => showFormSheet<void>(c, (_) => VehicleLogForm(vehicle: v)),
            icon: const Icon(Icons.add),
            label: Text(c.tr('Add log')),
          ),
          body: StreamWidget<List<VehicleServiceRow>>(
            create: () => repo.watchServices(vehicleId),
            builder: (c, logs) {
              final kpl = RecordsRepository.kmPerLiter(logs);
              final spent = logs.fold<int>(0, (s, l) => s + (l.costMinor ?? 0));
              final cur = ref.read(settingsProvider).currency;
              return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
                SectionCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (v.odometerKm != null) Text(c.tr('Odometer: {km} km', {'km': fmt.number(v.odometerKm!)})),
                    Text(c.tr('Total logged cost: {amount}', {'amount': fmt.money(spent, cur)})),
                    if (kpl != null) Text(c.tr('Fuel average: {kpl} km per litre', {'kpl': kpl.toStringAsFixed(1)})),
                    ?(_dueLabel(c, fmt, 'Insurance', v.insuranceExpiry) == null ? null : Text(_dueLabel(c, fmt, 'Insurance', v.insuranceExpiry)!)),
                    ?(_dueLabel(c, fmt, 'Registration', v.registrationExpiry) == null
                        ? null
                        : Text(_dueLabel(c, fmt, 'Registration', v.registrationExpiry)!)),
                    if (v.oilChangeDueKm != null) Text(c.tr('Oil change due at {km} km', {'km': fmt.number(v.oilChangeDueKm!)})),
                    ?(_dueLabel(c, fmt, 'Oil change', v.oilChangeDueAt) == null ? null : Text(_dueLabel(c, fmt, 'Oil change', v.oilChangeDueAt)!)),
                  ]),
                ),
                if (logs.isEmpty)
                  Padding(padding: const EdgeInsets.all(24), child: Text(c.tr('No fuel or service logs yet.'), textAlign: TextAlign.center)),
                for (final l in logs)
                  Dismissible(
                    key: ValueKey(l.id),
                    direction: DismissDirection.endToStart,
                    background: Container(color: Theme.of(c).colorScheme.errorContainer),
                    confirmDismiss: (_) => confirmDialog(c, title: c.tr('Delete this log?'), confirm: c.tr('Delete'), danger: true),
                    onDismissed: (_) => repo.deleteService(l.id),
                    child: ListTile(
                      leading: Icon(_logIcon(l.kind)),
                      title: Text(c.tr(_logKinds[l.kind] ?? l.kind)),
                      subtitle: Text([
                        fmt.date(l.occurredAt),
                        if (l.odometerKm != null) '${fmt.number(l.odometerKm!)} km',
                        if (l.liters != null) '${l.liters!.toStringAsFixed(1)} L',
                        ?l.note,
                      ].join(' · ')),
                      trailing: l.costMinor == null ? null : Text(fmt.money(l.costMinor!, cur)),
                    ),
                  ),
              ]);
            },
          ),
        );
      },
    );
  }
}

const _logKinds = {'fuel': 'Fuel', 'service': 'Service', 'oil': 'Oil change', 'repair': 'Repair', 'other': 'Other'};
IconData _logIcon(String k) => switch (k) {
      'fuel' => Icons.local_gas_station_outlined,
      'oil' => Icons.oil_barrel_outlined,
      'repair' => Icons.build_outlined,
      'service' => Icons.car_repair,
      _ => Icons.notes,
    };

class VehicleForm extends ConsumerStatefulWidget {
  const VehicleForm({super.key, this.vehicle});
  final VehicleRow? vehicle;
  @override
  ConsumerState<VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends ConsumerState<VehicleForm> {
  late final _name = TextEditingController(text: widget.vehicle?.name);
  late final _model = TextEditingController(text: widget.vehicle?.makeModel);
  late final _plate = TextEditingController(text: widget.vehicle?.plateNo);
  late final _odo = TextEditingController(text: widget.vehicle?.odometerKm?.toString());
  late final _oilKm = TextEditingController(text: widget.vehicle?.oilChangeDueKm?.toString());
  late String? _fuel = widget.vehicle?.fuelType;
  late DateTime? _ins = widget.vehicle?.insuranceExpiry;
  late DateTime? _reg = widget.vehicle?.registrationExpiry;
  late DateTime? _oilAt = widget.vehicle?.oilChangeDueAt;

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(recordsRepoProvider);
    final v = widget.vehicle;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _formTitle(context, v == null ? 'Add vehicle' : 'Edit vehicle'),
      _text(context, _name, 'Name (e.g. My car)', autofocus: v == null),
      _text(context, _model, 'Make and model'),
      _text(context, _plate, 'Registration number'),
      DropdownButtonFormField<String?>(
        initialValue: _fuel,
        decoration: InputDecoration(labelText: context.tr('Fuel')),
        items: [
          DropdownMenuItem(value: null, child: Text(context.tr('Not set'))),
          for (final f in const ['petrol', 'diesel', 'cng', 'hybrid', 'electric'])
            DropdownMenuItem(value: f, child: Text(context.tr(f[0].toUpperCase() + f.substring(1)))),
        ],
        onChanged: (f) => setState(() => _fuel = f),
      ),
      const SizedBox(height: 8),
      _text(context, _odo, 'Odometer (km)', type: TextInputType.number),
      DateRow(label: 'Insurance expiry', value: _ins, onChanged: (d) => setState(() => _ins = d), icon: Icons.shield_outlined),
      DateRow(label: 'Registration / token tax due', value: _reg, onChanged: (d) => setState(() => _reg = d)),
      DateRow(label: 'Next oil change date', value: _oilAt, onChanged: (d) => setState(() => _oilAt = d), icon: Icons.oil_barrel_outlined),
      _text(context, _oilKm, 'Next oil change at (km)', type: TextInputType.number),
      Text(context.tr('Reminders are added before each date.'), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      Row(children: [
        if (v != null)
          TextButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: Text(context.tr('Delete')),
            onPressed: () async {
              final ok = await confirmDialog(context,
                  title: context.tr('Delete {name}?', {'name': v.name}),
                  body: context.tr('Its fuel and service logs are deleted too.'),
                  confirm: context.tr('Delete'),
                  danger: true);
              if (ok && context.mounted) await _save(context, ref, () => repo.deleteVehicle(v.id));
            },
          ),
        const Spacer(),
        FilledButton(
          onPressed: () => _save(
              context,
              ref,
              () => repo.saveVehicle(
                    id: v?.id,
                    name: _name.text,
                    makeModel: _nz(_model),
                    plateNo: _nz(_plate),
                    fuelType: _fuel,
                    odometerKm: int.tryParse(_odo.text.trim()),
                    insuranceExpiry: _ins,
                    registrationExpiry: _reg,
                    oilChangeDueKm: int.tryParse(_oilKm.text.trim()),
                    oilChangeDueAt: _oilAt,
                  )),
          child: Text(context.tr('Save')),
        ),
      ]),
    ]);
  }
}

class VehicleLogForm extends ConsumerStatefulWidget {
  const VehicleLogForm({super.key, required this.vehicle});
  final VehicleRow vehicle;
  @override
  ConsumerState<VehicleLogForm> createState() => _VehicleLogFormState();
}

class _VehicleLogFormState extends ConsumerState<VehicleLogForm> {
  String _kind = 'fuel';
  DateTime _at = DateTime.now();
  final _odo = TextEditingController();
  final _liters = TextEditingController();
  final _cost = TextEditingController();
  final _note = TextEditingController();
  bool _addExpense = true;

  @override
  Widget build(BuildContext context) {
    final cur = ref.watch(settingsProvider.select((s) => s.currency));
    final fmt = ref.watch(fmtProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _formTitle(context, 'Add log'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in _logKinds.entries)
          ChoiceChip(label: Text(context.tr(e.value)), selected: _kind == e.key, onSelected: (_) => setState(() => _kind = e.key)),
      ]),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event_outlined),
        title: Text(fmt.dateTime(_at)),
        onTap: () async {
          final d = await pickDateTime(context, initial: _at);
          if (d != null) setState(() => _at = d);
        },
      ),
      _text(context, _odo, 'Odometer (km)', type: TextInputType.number),
      if (_kind == 'fuel') _text(context, _liters, 'Litres', type: const TextInputType.numberWithOptions(decimal: true)),
      _text(context, _cost, 'Cost ({cur})'.replaceAll('{cur}', cur), type: const TextInputType.numberWithOptions(decimal: true)),
      _text(context, _note, 'Note'),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _addExpense,
        onChanged: (v) => setState(() => _addExpense = v),
        title: Text(context.tr('Also add the cost to Money')),
      ),
      FilledButton(
        onPressed: () async {
          final cost = _cost.text.trim().isEmpty ? null : Money.parse(_cost.text, cur);
          if (_cost.text.trim().isNotEmpty && cost == null) return showSnack(context, context.tr('Please enter a valid amount.'));
          await _save(context, ref, () async {
            String? txn;
            if (_addExpense && cost != null && cost > 0) {
              txn = await ref.read(financeRepoProvider).addTransaction(
                    kind: 'expense',
                    amountMinor: cost,
                    currency: cur,
                    categoryId: _kind == 'fuel' ? 'cat_fuel' : 'cat_transport',
                    occurredAt: _at,
                    note: '${widget.vehicle.name}: ${_logKinds[_kind]}',
                    source: 'vehicle',
                  );
            }
            await ref.read(recordsRepoProvider).addService(
                  vehicleId: widget.vehicle.id,
                  kind: _kind,
                  occurredAt: _at,
                  odometerKm: int.tryParse(_odo.text.trim()),
                  liters: _kind == 'fuel' ? double.tryParse(_liters.text.trim()) : null,
                  costMinor: cost,
                  transactionId: txn,
                  note: _note.text,
                );
          });
        },
        child: Text(context.tr('Save')),
      ),
    ]);
  }
}

// Home ---------------------------------------------------------------------------

const _homeKinds = {'appliance': 'Appliance', 'item': 'Item', 'food': 'Food & pantry'};

class _HomeTab extends ConsumerWidget {
  const _HomeTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(recordsRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return StreamWidget<List<HomeItemRow>>(
      create: repo.watchHomeItems,
      builder: (c, list) => list.isEmpty
          ? EmptyState(
              icon: Icons.home_outlined,
              text: c.tr('Keep track of appliances, pantry items and when they need care.'),
              actionLabel: c.tr('Add item'),
              onAction: () => showFormSheet<void>(c, (_) => const HomeItemForm()),
            )
          : ListView(padding: const EdgeInsets.only(bottom: 96), children: [
              for (final h in list)
                ListTile(
                  leading: Icon(switch (h.kind) {
                    'appliance' => Icons.kitchen_outlined,
                    'food' => Icons.inventory_2_outlined,
                    _ => Icons.category_outlined,
                  }),
                  title: Text(h.quantity == 1 ? h.name : '${h.name} × ${h.quantity % 1 == 0 ? h.quantity.toInt() : h.quantity}'),
                  subtitle: Text([
                    c.tr(_homeKinds[h.kind]!),
                    ?h.location,
                    ?_dueLabel(c, fmt, 'Expires', h.expiryDate),
                    ?_dueLabel(c, fmt, 'Maintenance', h.nextMaintenanceAt),
                  ].join(' · ')),
                  onTap: () => showFormSheet<void>(c, (_) => HomeItemForm(item: h)),
                ),
            ]),
    );
  }
}

class HomeItemForm extends ConsumerStatefulWidget {
  const HomeItemForm({super.key, this.item});
  final HomeItemRow? item;
  @override
  ConsumerState<HomeItemForm> createState() => _HomeItemFormState();
}

class _HomeItemFormState extends ConsumerState<HomeItemForm> {
  late final _name = TextEditingController(text: widget.item?.name);
  late final _loc = TextEditingController(text: widget.item?.location);
  late final _qty = TextEditingController(text: (widget.item?.quantity ?? 1).toString().replaceFirst(RegExp(r'\.0$'), ''));
  late final _note = TextEditingController(text: widget.item?.note);
  late String _kind = widget.item?.kind ?? 'item';
  late DateTime? _bought = widget.item?.purchaseDate;
  late DateTime? _expiry = widget.item?.expiryDate;
  late DateTime? _maint = widget.item?.nextMaintenanceAt;

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(recordsRepoProvider);
    final h = widget.item;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _formTitle(context, h == null ? 'Add item' : 'Edit item'),
      SegmentedButton<String>(
        segments: [for (final e in _homeKinds.entries) ButtonSegment(value: e.key, label: Text(context.tr(e.value)))],
        selected: {_kind},
        onSelectionChanged: (s) => setState(() => _kind = s.first),
      ),
      const SizedBox(height: 8),
      _text(context, _name, 'Name', autofocus: h == null),
      _text(context, _loc, 'Where it is kept'),
      _text(context, _qty, 'Quantity', type: const TextInputType.numberWithOptions(decimal: true)),
      DateRow(label: 'Bought on', value: _bought, onChanged: (d) => setState(() => _bought = d)),
      DateRow(label: 'Expiry date', value: _expiry, onChanged: (d) => setState(() => _expiry = d), icon: Icons.hourglass_bottom),
      DateRow(label: 'Next maintenance', value: _maint, onChanged: (d) => setState(() => _maint = d), icon: Icons.build_outlined),
      _text(context, _note, 'Note'),
      Row(children: [
        if (h != null)
          TextButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: Text(context.tr('Delete')),
            onPressed: () async {
              final ok = await confirmDialog(context, title: context.tr('Delete {name}?', {'name': h.name}), confirm: context.tr('Delete'), danger: true);
              if (ok && context.mounted) await _save(context, ref, () => repo.deleteHomeItem(h.id));
            },
          ),
        const Spacer(),
        FilledButton(
          onPressed: () => _save(
              context,
              ref,
              () => repo.saveHomeItem(
                    id: h?.id,
                    name: _name.text,
                    kind: _kind,
                    location: _loc.text,
                    quantity: double.tryParse(_qty.text.trim()) ?? 1,
                    purchaseDate: _bought,
                    expiryDate: _expiry,
                    nextMaintenanceAt: _maint,
                    note: _note.text,
                  )),
          child: Text(context.tr('Save')),
        ),
      ]),
    ]);
  }
}

// Warranties --------------------------------------------------------------------------

class _WarrantiesTab extends ConsumerWidget {
  const _WarrantiesTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(recordsRepoProvider);
    final fmt = ref.watch(fmtProvider);
    return StreamWidget<List<WarrantyRow>>(
      create: repo.watchWarranties,
      builder: (c, list) => list.isEmpty
          ? EmptyState(
              icon: Icons.verified_outlined,
              text: c.tr('Save warranty dates so you know when a free repair is still possible.'),
              actionLabel: c.tr('Add warranty'),
              onAction: () => showFormSheet<void>(c, (_) => const WarrantyForm()),
            )
          : ListView(padding: const EdgeInsets.only(bottom: 96), children: [
              for (final w in list)
                ListTile(
                  leading: Icon(w.expiresAt.isBefore(DateTime.now()) ? Icons.gpp_bad_outlined : Icons.verified_outlined),
                  title: Text(w.itemName),
                  subtitle: Text([?w.vendor, _dueLabel(c, fmt, 'Ends', w.expiresAt)!].join(' · ')),
                  onTap: () => showFormSheet<void>(c, (_) => WarrantyForm(warranty: w)),
                ),
            ]),
    );
  }
}

class WarrantyForm extends ConsumerStatefulWidget {
  const WarrantyForm({super.key, this.warranty});
  final WarrantyRow? warranty;
  @override
  ConsumerState<WarrantyForm> createState() => _WarrantyFormState();
}

class _WarrantyFormState extends ConsumerState<WarrantyForm> {
  late final _name = TextEditingController(text: widget.warranty?.itemName);
  late final _vendor = TextEditingController(text: widget.warranty?.vendor);
  late final _note = TextEditingController(text: widget.warranty?.note);
  late DateTime? _bought = widget.warranty?.purchaseDate;
  late DateTime? _ends = widget.warranty?.expiresAt;

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(recordsRepoProvider);
    final w = widget.warranty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _formTitle(context, w == null ? 'Add warranty' : 'Edit warranty'),
      _text(context, _name, 'Item', autofocus: w == null),
      _text(context, _vendor, 'Shop or brand'),
      DateRow(label: 'Bought on', value: _bought, onChanged: (d) => setState(() => _bought = d)),
      DateRow(label: 'Warranty ends', value: _ends, onChanged: (d) => setState(() => _ends = d), icon: Icons.verified_outlined),
      Row(children: [
        for (final m in const [6, 12, 24])
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: ActionChip(
              label: Text(context.tr('{n} months', {'n': m})),
              onPressed: () {
                final b = _bought ?? DateTime.now();
                setState(() => _ends = DateTime(b.year, b.month + m, b.day));
              },
            ),
          ),
      ]),
      _text(context, _note, 'Note'),
      Row(children: [
        if (w != null)
          TextButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: Text(context.tr('Delete')),
            onPressed: () async {
              final ok = await confirmDialog(context, title: context.tr('Delete {name}?', {'name': w.itemName}), confirm: context.tr('Delete'), danger: true);
              if (ok && context.mounted) await _save(context, ref, () => repo.deleteWarranty(w.id));
            },
          ),
        const Spacer(),
        FilledButton(
          onPressed: () {
            if (_ends == null) return showSnack(context, context.tr('Please choose when the warranty ends.'));
            _save(
                context,
                ref,
                () => repo.saveWarranty(
                    id: w?.id, itemName: _name.text, vendor: _vendor.text, purchaseDate: _bought, expiresAt: _ends!, note: _note.text));
          },
          child: Text(context.tr('Save')),
        ),
      ]),
    ]);
  }
}
