import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../receipt.dart';
import '../repair.dart';
import '../widgets.dart';
import 'clients.dart';
import 'jobs.dart';
import 'staff.dart';
import 'vehicles.dart';

/// Complaints most customers bring, offered as one-tap chips.
const commonComplaints = [
  'cc_service',
  'cc_oil',
  'cc_brakes_noise',
  'cc_ac',
  'cc_engine_light',
  'cc_battery',
  'cc_vibration',
  'cc_leak',
  'cc_overheat',
  'cc_suspension_noise',
  'cc_electrical',
  'cc_accident',
];

/// Checking a car in: the customer, the car and its mileage, what they say
/// is wrong, the walk-around inspection, the fuel, and when it is promised.
/// Also edits these details on an open job card.
class JobForm extends StatefulWidget {
  const JobForm({super.key, this.customer, this.vehicle, this.job, this.booking});
  final Party? customer;
  final Vehicle? vehicle;

  /// An open job card to edit.
  final Job? job;

  /// The booking the car came in for: marked done and linked.
  final Appointment? booking;

  @override
  State<JobForm> createState() => _JobFormState();
}

class _JobFormState extends State<JobForm> {
  late final Job j = widget.job ?? Job(date: DateTime.now());
  late final _km = TextEditingController(text: numText(j.mileage));
  late final _complaint = TextEditingController(text: j.complaint ?? widget.booking?.note ?? '');
  late final _body = TextEditingController(text: j.bodyNotes ?? '');
  late final _bay = TextEditingController(text: j.bay ?? '');
  late final _note = TextEditingController(text: j.note ?? '');
  late final Map<String, String> _insp = {...j.inspection};
  Party? _customer;
  Vehicle? _vehicle;
  Staff? _advisor;
  Staff? _mechanic;
  late int _fuel = j.fuel;
  late bool _urgent = j.urgent;
  late DateTime? _promised = j.promisedAt;
  int? _warrantyOf;
  List<(SaleItem, DateTime, int)> _warrantyLines = [];
  bool _saving = false;

  bool get _editing => j.id != null;

  @override
  void initState() {
    super.initState();
    _warrantyOf = j.warrantyOf;
    _start();
  }

  Future<void> _start() async {
    final b = widget.booking;
    final c = widget.customer ?? await Db.party(j.partyId ?? b?.partyId ?? -1);
    final v = widget.vehicle ?? await Db.vehicle(j.vehicleId ?? b?.vehicleId);
    final adv = j.staffId != null ? await Db.staffMember(j.staffId) : await defaultStaff();
    final mech = await Db.staffMember(j.mechanicId);
    if (!mounted) return;
    setState(() {
      _customer = c ?? (v?.partyId == null ? null : Party(id: v!.partyId, kind: 'C', name: v.partyName ?? '', phone: v.partyPhone));
      _advisor = adv;
      _mechanic = mech;
    });
    if (v != null) await _setVehicle(v);
  }

  Future<void> _setVehicle(Vehicle v) async {
    final w = v.id == null ? <(SaleItem, DateTime, int)>[] : await Db.warrantyLines(v.id!, km: v.mileage);
    if (!mounted) return;
    setState(() {
      _vehicle = v;
      _warrantyLines = w;
      if (!_editing && (parseNum(_km.text) ?? 0) < v.mileage) _km.text = numText(v.mileage);
    });
    if (_customer == null && v.partyId != null) {
      final c = await Db.party(v.partyId!);
      if (mounted) setState(() => _customer = c);
    }
  }

  Future<void> _pickCustomer() async {
    final p = await pickClient(context);
    if (p == null || p.id == null) return;
    setState(() => _customer = p);
    if (_vehicle == null || _vehicle!.partyId != p.id) {
      final cars = await Db.vehicles(partyId: p.id);
      if (cars.length == 1) {
        await _setVehicle(cars.first);
      } else if (mounted) {
        setState(() => _vehicle = null);
        await _pickVehicle();
      }
    }
  }

  Future<void> _pickVehicle() async {
    final v = await pickVehicle(context, owner: _customer);
    if (v == null) return;
    // A car with no owner yet becomes this customer's.
    if (v.partyId == null && _customer?.id != null) {
      v
        ..partyId = _customer!.id
        ..partyName = _customer!.name;
      await Db.saveVehicle(v);
    }
    await _setVehicle(v);
  }

  Future<void> _pickPromised() async {
    final cur = _promised ?? promisedAt(DateTime.now(), urgent: _urgent);
    final d = await showDatePicker(
        context: context,
        initialDate: cur,
        firstDate: DateTime.now().subtract(const Duration(days: 1)),
        lastDate: DateTime.now().add(const Duration(days: 180)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(cur));
    if (t == null) return;
    setState(() => _promised = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_customer?.id == null) {
      toast(context, tr('customer_required'));
      return;
    }
    if (_vehicle?.id == null) {
      toast(context, tr('vehicle_required'));
      return;
    }
    final km = (parseNum(_km.text) ?? 0).round();
    if (km > 0 && km < _vehicle!.mileage && !_editing) {
      final ok = await confirm(
          context, tr('mileage_lower').replaceAll('{km}', app.number(_vehicle!.mileage)));
      if (!ok) return;
    }
    if (!_editing) {
      final open = await Db.jobs(vehicleId: _vehicle!.id, statuses: Job.statuses.where((s) => s != 'delivered').toList());
      if (open.isNotEmpty && mounted) {
        final go = await confirm(context, tr('vehicle_has_open_job').replaceAll('{job}', open.first.ticket));
        if (!mounted) return;
        if (go) {
          await Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => JobScreen(id: open.first.id!)));
        }
        return;
      }
    }
    setState(() => _saving = true);
    j
      ..partyId = _customer!.id
      ..partyName = _customer!.name
      ..partyPhone = _customer!.phone
      ..vehicleId = _vehicle!.id
      ..plate = _vehicle!.plate
      ..vehicleTitle = _vehicle!.title
      ..mileage = km
      ..fuel = _fuel
      ..complaint = _complaint.text.trim()
      ..bodyNotes = _body.text.trim()
      ..inspection = _insp
      ..bay = _bay.text.trim()
      ..note = _note.text.trim()
      ..urgent = _urgent
      ..promisedAt = _promised ?? promisedAt(j.date, urgent: _urgent)
      ..staffId = _advisor?.id
      ..staffName = _advisor?.name
      ..mechanicId = _mechanic?.id
      ..mechanicName = _mechanic?.name
      ..warrantyOf = _warrantyOf;
    try {
      await Db.saveJob(j);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        toast(context, '$e');
      }
      return;
    }
    if (widget.booking?.id != null) {
      await Db.setAppointment(widget.booking!.id!, {'status': 'done', 'job_id': j.id, 'vehicle_id': j.vehicleId});
      Db.appointmentsChanged.value++;
    }
    if (!mounted) return;
    if (_editing) {
      Navigator.pop(context, true);
      return;
    }
    if (app.printTags) {
      try {
        await printKeyTag(j, direct: true);
      } catch (e) {
        if (mounted) toast(context, '${tr('print_failed')}: $e');
      }
    }
    if (!mounted) return;
    await Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => JobScreen(id: j.id!, justOpened: true)), result: true);
  }

  Widget _inspection() {
    final cs = Theme.of(context).colorScheme;
    const colors = {'ok': Color(0xFF2E7D32), 'soon': Color(0xFFEF6C00), 'now': Color(0xFFC62828)};
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.fact_check_rounded, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('inspection'), style: const TextStyle(fontWeight: FontWeight.bold))),
            TextButton(
              onPressed: () => setState(() {
                for (final p in inspectionPoints) {
                  _insp.putIfAbsent(p, () => 'ok');
                }
              }),
              child: Text(tr('all_ok')),
            ),
          ]),
          for (final p in inspectionPoints)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Expanded(child: Text(tr('insp_$p'))),
                for (final st in inspectionStates)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 4),
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      showCheckmark: false,
                      label: Text(tr('insp_$st'), style: TextStyle(fontSize: 12, color: _insp[p] == st ? Colors.white : null)),
                      selectedColor: colors[st],
                      selected: _insp[p] == st,
                      onSelected: (on) => setState(() => on ? _insp[p] = st : _insp.remove(p)),
                    ),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const gap = SizedBox(height: 12, width: 12);
    final promised = _promised ?? promisedAt(j.date, urgent: _urgent);
    return Scaffold(
      appBar: BlueBar(
        title: Text(_editing ? '${tr('job_card')} #${j.ticket}' : tr('new_job')),
        actions: [IconButton(onPressed: _saving ? null : _save, icon: const Icon(Icons.check_rounded))],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          color: _customer == null ? cs.secondaryContainer : null,
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person_rounded)),
            title: Text(_customer?.name ?? tr('choose_client')),
            subtitle: Text(_customer == null ? tr('quick_customer') : clientLine(_customer!)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _pickCustomer,
          ),
        ),
        Card(
          color: _vehicle == null ? cs.secondaryContainer : null,
          child: ListTile(
            leading: _vehicle == null
                ? const CircleAvatar(child: Icon(Icons.directions_car_filled_rounded))
                : PlateChip(_vehicle!.plate),
            title: Text(_vehicle == null ? tr('choose_vehicle') : (_vehicle!.title.isEmpty ? _vehicle!.plate : _vehicle!.title)),
            subtitle: _vehicle == null
                ? Text(tr('choose_vehicle_hint'))
                : Text([
                    if ((_vehicle!.vin ?? '').isNotEmpty) _vehicle!.vin!,
                    if (_vehicle!.mileage > 0) '${tr('last_mileage')}: ${app.number(_vehicle!.mileage)}\u00A0${tr('km')}',
                  ].join('  ·  ')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _pickVehicle,
          ),
        ),
        if (_warrantyLines.isNotEmpty)
          Card(
            color: Colors.green.withValues(alpha: 0.08),
            child: SwitchListTile(
              secondary: const Icon(Icons.verified_user_rounded, color: Color(0xFF2E7D32)),
              title: Text(tr('warranty_comeback')),
              subtitle: Text(_warrantyLines.take(3).map((w) => w.$1.name).join('، ')),
              value: _warrantyOf != null,
              onChanged: (on) async {
                if (!on) {
                  setState(() => _warrantyOf = null);
                  return;
                }
                final last = await Db.jobs(vehicleId: _vehicle!.id, statuses: ['delivered'], limit: 1);
                setState(() => _warrantyOf = last.isEmpty ? 0 : last.first.id);
              },
            ),
          ),
        gap,
        Row(children: [
          Expanded(child: NumField(controller: _km, label: '${tr('mileage')} (${tr('km')})')),
          gap,
          Expanded(
            child: TextField(
              controller: _bay,
              decoration: InputDecoration(labelText: tr('bay'), hintText: tr('bay_hint'), prefixIcon: const Icon(Icons.garage_rounded)),
            ),
          ),
        ]),
        gap,
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(children: [
              const Icon(Icons.local_gas_station_rounded),
              const SizedBox(width: 8),
              Text(tr('fuel_level')),
              Expanded(
                child: Slider(
                  value: _fuel.toDouble(),
                  min: 0,
                  max: 8,
                  divisions: 8,
                  label: '$_fuel/8',
                  onChanged: (v) => setState(() => _fuel = v.round()),
                ),
              ),
              Text('$_fuel/8', style: const TextStyle(fontWeight: FontWeight.bold)),
            ]),
          ),
        ),
        gap,
        TextField(
          controller: _complaint,
          maxLines: 3,
          minLines: 2,
          decoration: InputDecoration(labelText: tr('complaint'), hintText: tr('complaint_hint')),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (final c in commonComplaints)
            ActionChip(
              visualDensity: VisualDensity.compact,
              label: Text(tr(c), style: const TextStyle(fontSize: 12)),
              onPressed: () {
                final t = _complaint.text.trim();
                if (t.contains(tr(c))) return;
                _complaint.text = t.isEmpty ? tr(c) : '$t، ${tr(c)}';
              },
            ),
        ]),
        gap,
        _inspection(),
        gap,
        TextField(
          controller: _body,
          maxLines: 2,
          decoration: InputDecoration(
              labelText: tr('body_notes'), hintText: tr('body_notes_hint'), prefixIcon: const Icon(Icons.car_crash_rounded)),
        ),
        gap,
        Card(
          child: Column(children: [
            SwitchListTile(
              secondary: Icon(Icons.bolt_rounded, color: _urgent ? Colors.orange.shade800 : null),
              title: Text(tr('urgent')),
              subtitle: Text(tr('urgent_hint')),
              value: _urgent,
              onChanged: (v) => setState(() {
                _urgent = v;
                if (!_editing) _promised = null;
              }),
            ),
            ListTile(
              leading: const Icon(Icons.event_available_rounded),
              title: Text(tr('promised_at')),
              subtitle: Text(app.dateTime(promised)),
              trailing: const Icon(Icons.edit_calendar_rounded),
              onTap: _pickPromised,
            ),
            if (app.multiStaff) ...[
              ListTile(
                leading: const Icon(Icons.support_agent_rounded),
                title: Text(tr('advisor')),
                subtitle: Text(_advisor?.name ?? tr('no_staff')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final s = await pickStaff(context);
                  if (s != null) setState(() => _advisor = s.id == null ? null : s);
                },
              ),
              ListTile(
                leading: const Icon(Icons.engineering_rounded),
                title: Text(tr('mechanic')),
                subtitle: Text(_mechanic?.name ?? tr('no_staff')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final s = await pickStaff(context, technicians: true);
                  if (s != null) setState(() => _mechanic = s.id == null ? null : s);
                },
              ),
            ],
          ]),
        ),
        gap,
        TextField(controller: _note, decoration: InputDecoration(labelText: tr('note'))),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          icon: const Icon(Icons.check_circle_outline_rounded),
          label: Text(tr(_editing ? 'save' : 'check_in'), style: const TextStyle(fontSize: 18)),
        ),
      ]),
    );
  }
}
