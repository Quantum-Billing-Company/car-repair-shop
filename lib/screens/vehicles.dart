import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../print_docs.dart';
import '../repair.dart';
import '../send.dart';
import '../widgets.dart';
import 'clients.dart';
import 'invoice.dart';
import 'job_form.dart';
import 'jobs.dart';

/// Makes most workshops in the region see, offered as you type.
const commonMakes = [
  'Toyota', 'Hyundai', 'Nissan', 'Kia', 'Ford', 'Chevrolet', 'GMC', 'Honda', 'Lexus', 'Mitsubishi', 'Mazda',
  'Isuzu', 'Suzuki', 'Mercedes-Benz', 'BMW', 'Audi', 'Volkswagen', 'Land Rover', 'Jeep', 'Dodge', 'Chrysler',
  'Cadillac', 'Infiniti', 'Genesis', 'Peugeot', 'Renault', 'MG', 'Changan', 'Geely', 'Chery', 'Haval', 'Jetour',
  'Porsche', 'Volvo', 'Subaru', 'Tesla',
];

/// A card line for a car: plate, make and model, owner.
String vehicleLine(Vehicle v, {bool owner = true}) => [
      v.title,
      if ((v.color ?? '').isNotEmpty) v.color!,
      if (owner && (v.partyName ?? '').isNotEmpty) v.partyName!,
    ].where((x) => x.isNotEmpty).join('  ·  ');

/// The car's plate in a box, like the real one.
class PlateChip extends StatelessWidget {
  const PlateChip(this.plate, {super.key, this.big = false});
  final String plate;
  final bool big;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: big ? 12 : 8, vertical: big ? 4 : 2),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Colors.black87, width: big ? 2 : 1.4),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(plate.isEmpty ? '—' : plate,
            textDirection: TextDirection.ltr,
            style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
                fontSize: big ? 20 : 14,
                letterSpacing: 1.2,
                fontFamily: 'Cairo')),
      );
}

/// Chooses one of a customer's cars (or any car), or adds a new one.
Future<Vehicle?> pickVehicle(BuildContext context, {Party? owner}) {
  return showModalBottomSheet<Vehicle>(
    context: context,
    isScrollControlled: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.85, child: _VehiclePicker(owner: owner)),
  );
}

class _VehiclePicker extends StatefulWidget {
  const _VehiclePicker({this.owner});
  final Party? owner;

  @override
  State<_VehiclePicker> createState() => _VehiclePickerState();
}

class _VehiclePickerState extends State<_VehiclePicker> {
  final _q = TextEditingController();
  List<Vehicle> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final q = _q.text.trim();
    // A customer's cars first; typing searches every car.
    final items = await Db.vehicles(q: q, partyId: q.isEmpty ? widget.owner?.id : null, limit: 200);
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _q,
              autofocus: widget.owner == null,
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_vehicle')),
              onChanged: (_) => _load(),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: tr('new_vehicle'),
            icon: const Icon(Icons.add_rounded),
            onPressed: () async {
              final v = await Navigator.push<Vehicle>(
                context,
                MaterialPageRoute(
                  builder: (_) => VehicleForm(
                    vehicle: Vehicle(
                        plate: _q.text.trim(),
                        partyId: widget.owner?.id,
                        partyName: widget.owner?.name,
                        partyPhone: widget.owner?.phone),
                  ),
                ),
              );
              if (v != null && context.mounted) Navigator.pop(context, v);
            },
          ),
        ]),
      ),
      Expanded(
        child: _items.isEmpty
            ? Empty(icon: Icons.directions_car_filled_rounded, message: tr('no_vehicles'))
            : ListView(children: [
                for (final v in _items)
                  ListTile(
                    leading: PlateChip(v.plate),
                    title: Text(v.title.isEmpty ? v.plate : v.title),
                    subtitle: Text([
                      if ((v.partyName ?? '').isNotEmpty) v.partyName!,
                      if (v.mileage > 0) '${app.number(v.mileage)}\u00A0${tr('km')}',
                    ].join('  ·  ')),
                    onTap: () => Navigator.pop(context, v),
                  ),
              ]),
      ),
    ]);
  }
}

class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({super.key, this.dueOnly = false});
  final bool dueOnly;

  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends State<VehiclesScreen> {
  final _q = TextEditingController();
  List<Vehicle>? _items;
  late bool _due = widget.dueOnly;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = _due ? await Db.serviceDue() : await Db.vehicles(q: _q.text.trim());
    if (mounted) setState(() => _items = items);
  }

  Future<void> _open(Vehicle v) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => VehicleScreen(id: v.id!)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(title: Text(tr(_due ? 'service_due' : 'vehicles'))),
      floatingActionButton: FloatingActionButton(
        tooltip: tr('new_vehicle'),
        onPressed: () async {
          final v = await Navigator.push<Vehicle>(context, MaterialPageRoute(builder: (_) => const VehicleForm()));
          if (v != null) _open(v);
        },
        child: const Icon(Icons.add_rounded),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _q,
            enabled: !_due,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_vehicle')),
            onChanged: (_) => _load(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilterChip(
              avatar: const Icon(Icons.event_repeat_rounded, size: 18),
              label: Text(tr('service_due')),
              selected: _due,
              onSelected: (v) {
                setState(() => _due = v);
                _load();
              },
            ),
          ),
        ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.directions_car_filled_rounded, message: tr(_due ? 'no_service_due' : 'no_vehicles'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 88),
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final v = items[i];
                        final due = v.serviceDue();
                        return Card(
                          child: ListTile(
                            onTap: () => _open(v),
                            leading: PlateChip(v.plate),
                            title: Text(v.title.isEmpty ? '-' : v.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text([
                              if ((v.partyName ?? '').isNotEmpty) v.partyName!,
                              if (v.mileage > 0) '${app.number(v.mileage)}\u00A0${tr('km')}',
                              if (due) tr('service_due'),
                            ].join('  ·  ')),
                            trailing: due && (v.partyPhone ?? '').isNotEmpty
                                ? IconButton(
                                    tooltip: tr('send_service_reminder'),
                                    icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                                    onPressed: () => whatsapp(v.partyPhone!, serviceDueMessage(v)),
                                  )
                                : Icon(Icons.chevron_right_rounded, color: cs.outline),
                          ),
                        );
                      },
                    ),
        ),
      ]),
    );
  }
}

/// Adds or edits a car.
class VehicleForm extends StatefulWidget {
  const VehicleForm({super.key, this.vehicle});
  final Vehicle? vehicle;

  @override
  State<VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends State<VehicleForm> {
  final _form = GlobalKey<FormState>();
  late final Vehicle v = widget.vehicle ?? Vehicle(plate: '');
  late final _plate = TextEditingController(text: v.plate);
  late final _vin = TextEditingController(text: v.vin ?? '');
  late final _make = TextEditingController(text: v.make ?? '');
  late final _model = TextEditingController(text: v.model ?? '');
  late final _year = TextEditingController(text: v.year == null ? '' : '${v.year}');
  late final _color = TextEditingController(text: v.color ?? '');
  late final _engine = TextEditingController(text: v.engine ?? '');
  late final _km = TextEditingController(text: numText(v.mileage));
  late final _nextKm = TextEditingController(text: numText(v.nextServiceKm ?? 0));
  late final _note = TextEditingController(text: v.note ?? '');
  late String? _fuel = v.fuel;
  late DateTime? _nextDate = v.nextServiceDate;
  late Party? _owner =
      v.partyId == null ? null : Party(id: v.partyId, kind: 'C', name: v.partyName ?? '', phone: v.partyPhone);

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final other = await Db.vehicleByPlate(_plate.text, except: v.id);
    if (other != null && mounted) {
      final use = await confirm(
          context, tr('plate_exists').replaceAll('{owner}', other.partyName ?? '-').replaceAll('{car}', other.title));
      if (use && mounted) Navigator.pop(context, other);
      return;
    }
    v
      ..plate = _plate.text.trim().toUpperCase()
      ..vin = _vin.text.trim()
      ..make = _make.text.trim()
      ..model = _model.text.trim()
      ..year = int.tryParse(_year.text.trim())
      ..color = _color.text.trim()
      ..engine = _engine.text.trim()
      ..fuel = _fuel
      ..mileage = (parseNum(_km.text) ?? 0).round()
      ..nextServiceKm = (parseNum(_nextKm.text) ?? 0) > 0 ? parseNum(_nextKm.text)!.round() : null
      ..nextServiceDate = _nextDate
      ..note = _note.text.trim()
      ..partyId = _owner?.id
      ..partyName = _owner?.name
      ..partyPhone = _owner?.phone;
    await Db.saveVehicle(v);
    if (mounted) Navigator.pop(context, v);
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('confirm_delete'))) return;
    await Db.deleteVehicle(v.id!);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12, width: 12);
    final year = DateTime.now().year;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr(v.id == null ? 'new_vehicle' : 'edit_vehicle')),
        actions: [if (v.id != null) IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete)],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text(_owner?.name ?? tr('choose_client')),
              subtitle: Text(tr('owner')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final p = await pickClient(context);
                if (p != null && p.id != null) setState(() => _owner = p);
              },
            ),
          ),
          gap,
          TextFormField(
            controller: _plate,
            autofocus: v.id == null && v.plate.isEmpty,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(labelText: tr('plate'), prefixIcon: const Icon(Icons.pin_rounded), hintText: 'ABC 1234'),
            validator: (x) => (x ?? '').trim().isEmpty ? tr('required') : null,
          ),
          gap,
          TextFormField(
            controller: _vin,
            textCapitalization: TextCapitalization.characters,
            maxLength: 17,
            decoration: InputDecoration(labelText: tr('vin'), counterText: ''),
            validator: (x) {
              final t = (x ?? '').trim();
              if (t.isEmpty) return null;
              return RegExp(r'^[A-HJ-NPR-Za-hj-npr-z0-9]{17}$').hasMatch(t) ? null : tr('bad_vin');
            },
          ),
          gap,
          Row(children: [
            Expanded(
              child: Autocomplete<String>(
                initialValue: TextEditingValue(text: _make.text),
                optionsBuilder: (x) =>
                    x.text.isEmpty ? const [] : commonMakes.where((m) => m.toLowerCase().startsWith(x.text.toLowerCase())),
                onSelected: (x) => _make.text = x,
                fieldViewBuilder: (context, ctl, focus, onSubmit) => TextFormField(
                  controller: ctl,
                  focusNode: focus,
                  decoration: InputDecoration(labelText: tr('make')),
                  onChanged: (x) => _make.text = x,
                ),
              ),
            ),
            gap,
            Expanded(child: TextFormField(controller: _model, decoration: InputDecoration(labelText: tr('model')))),
          ]),
          gap,
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _year,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr('year')),
                validator: (x) {
                  if ((x ?? '').trim().isEmpty) return null;
                  final y = int.tryParse(x!.trim());
                  return y == null || y < 1950 || y > year + 1 ? tr('invalid') : null;
                },
              ),
            ),
            gap,
            Expanded(child: TextFormField(controller: _color, decoration: InputDecoration(labelText: tr('color')))),
          ]),
          gap,
          Row(children: [
            Expanded(child: TextFormField(controller: _engine, decoration: InputDecoration(labelText: tr('engine')))),
            gap,
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _fuel,
                decoration: InputDecoration(labelText: tr('fuel_type')),
                items: [
                  for (final f in Vehicle.fuels) DropdownMenuItem(value: f, child: Text(tr('fuel_$f'))),
                ],
                onChanged: (x) => setState(() => _fuel = x),
              ),
            ),
          ]),
          gap,
          NumField(controller: _km, label: '${tr('mileage')} (${tr('km')})'),
          gap,
          Text(tr('next_service'), style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: NumField(controller: _nextKm, label: '${tr('at_km')} (${tr('km')})')),
            gap,
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.event_rounded),
                label: Text(_nextDate == null ? tr('date') : app.date(_nextDate!)),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _nextDate ?? DateTime.now().add(Duration(days: 30 * app.serviceMonths)),
                    firstDate: DateTime.now().subtract(const Duration(days: 365)),
                    lastDate: DateTime.now().add(const Duration(days: 3 * 365)),
                  );
                  setState(() => _nextDate = d);
                },
              ),
            ),
          ]),
          gap,
          TextFormField(controller: _note, maxLines: 2, decoration: InputDecoration(labelText: tr('note'))),
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: Text(tr('save'))),
        ]),
      ),
    );
  }
}

/// One car: its details, open job card, service history and warranty.
class VehicleScreen extends StatefulWidget {
  const VehicleScreen({super.key, required this.id});
  final int id;

  @override
  State<VehicleScreen> createState() => _VehicleScreenState();
}

class _VehicleScreenState extends State<VehicleScreen> {
  Vehicle? _v;
  List<Job> _jobs = [];
  List<Sale> _sales = [];
  List<(SaleItem, DateTime, int)> _warranty = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final v = await Db.vehicle(widget.id);
    if (v == null) return;
    final jobs = await Db.jobs(vehicleId: v.id, limit: 200);
    final sales = await Db.sales(DateTime(2000), DateTime.now().add(const Duration(days: 1)), vehicleId: v.id);
    final w = await Db.warrantyLines(v.id!, km: v.mileage);
    if (mounted) {
      setState(() {
        _v = v;
        _jobs = jobs;
        _sales = sales.where((s) => !s.voided).toList();
        _warranty = w;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _v;
    final cs = Theme.of(context).colorScheme;
    if (v == null) return Scaffold(appBar: BlueBar(), body: const Center(child: CircularProgressIndicator()));
    final open = _jobs.where((j) => j.open).toList();
    final spent = _sales.fold(0.0, (a, s) => a + s.total);
    return Scaffold(
      appBar: BlueBar(
        title: Text(v.plate),
        actions: [
          IconButton(
            tooltip: tr('edit'),
            icon: const Icon(Icons.edit_rounded),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => VehicleForm(vehicle: v)));
              _load();
            },
          ),
          IconButton(
            tooltip: tr('service_history'),
            icon: const Icon(Icons.print_rounded),
            onPressed: () => printHistory(v),
          ),
        ],
      ),
      floatingActionButton: open.isNotEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                final owner = v.partyId == null ? null : await Db.party(v.partyId!);
                if (!context.mounted) return;
                await Navigator.push(
                    context, MaterialPageRoute(builder: (_) => JobForm(customer: owner, vehicle: v)));
                _load();
              },
              icon: const Icon(Icons.car_repair_rounded),
              label: Text(tr('new_job')),
            ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                PlateChip(v.plate, big: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(v.title.isEmpty ? '-' : v.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                ),
              ]),
              const SizedBox(height: 12),
              if ((v.vin ?? '').isNotEmpty) KV(tr('vin'), v.vin!),
              if ((v.color ?? '').isNotEmpty) KV(tr('color'), v.color!),
              if ((v.engine ?? '').isNotEmpty) KV(tr('engine'), v.engine!),
              if (v.fuel != null) KV(tr('fuel_type'), tr('fuel_${v.fuel}')),
              KV(tr('mileage'), '${app.number(v.mileage)}\u00A0${tr('km')}'),
              if (v.nextServiceKm != null || v.nextServiceDate != null)
                KV(
                  tr('next_service'),
                  [
                    if (v.nextServiceKm != null) '${app.number(v.nextServiceKm!)}\u00A0${tr('km')}',
                    if (v.nextServiceDate != null) app.date(v.nextServiceDate!),
                  ].join('  ·  '),
                  color: v.serviceDue() ? cs.error : null,
                  bold: v.serviceDue(),
                ),
              KV(tr('total_spent'), app.money(spent)),
              if ((v.note ?? '').isNotEmpty) KV(tr('note'), v.note!),
            ]),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.person_rounded),
            title: Text(v.partyName ?? tr('no_owner')),
            subtitle: Text(v.partyPhone ?? ''),
            trailing: (v.partyPhone ?? '').isEmpty
                ? null
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      icon: const Icon(Icons.call_rounded),
                      onPressed: () => launchUrl(Uri(scheme: 'tel', path: v.partyPhone)),
                    ),
                    if (v.serviceDue())
                      IconButton(
                        tooltip: tr('send_service_reminder'),
                        icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                        onPressed: () => whatsapp(v.partyPhone!, serviceDueMessage(v)),
                      ),
                  ]),
            onTap: v.partyId == null
                ? null
                : () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => ClientScreen(id: v.partyId!)));
                    _load();
                  },
          ),
        ),
        if (_warranty.isNotEmpty) ...[
          SectionTitle(tr('under_warranty')),
          Card(
            child: Column(children: [
              for (final w in _warranty)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.verified_user_rounded, color: Color(0xFF2E7D32)),
                  title: Text(w.$1.name),
                  subtitle: Text(
                      '${app.date(w.$2)}${w.$3 > 0 ? '  ·  ${app.number(w.$3)}\u00A0${tr('km')}' : ''}  ·  ${warrantyText(w.$1.warrantyMonths, w.$1.warrantyKm)}'),
                ),
            ]),
          ),
        ],
        SectionTitle(tr('service_history')),
        if (_jobs.isEmpty) Empty(icon: Icons.history_rounded, message: tr('no_history')),
        for (final j in _jobs)
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: (statusColors[j.status] ?? Colors.grey).withValues(alpha: 0.15),
                child: Icon(statusIcons[j.status], color: statusColors[j.status], size: 20),
              ),
              title: Text('#${j.ticket}', maxLines: 1),
              subtitle: Text([
                app.date(j.date),
                if (j.mileage > 0) '${app.number(j.mileage)}\u00A0${tr('km')}',
                if ((j.complaint ?? '').isNotEmpty) j.complaint!,
              ].join('  ·  '), maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: StatusPill(j.status, late: j.isLate()),
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => JobScreen(id: j.id!)));
                _load();
              },
            ),
          ),
        // Counter sales for this car that have no job card.
        for (final s in _sales.where((s) => s.jobId == null))
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.receipt_long_rounded, size: 20)),
              title: Text('${tr('invoice')} #${s.ticket}  ·  ${app.date(s.date)}'),
              trailing: Text(app.money(s.total)),
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceScreen(id: s.id!)));
                _load();
              },
            ),
          ),
      ]),
    );
  }
}
