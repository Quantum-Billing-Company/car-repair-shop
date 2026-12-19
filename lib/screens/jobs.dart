import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../print_docs.dart';
import '../receipt.dart';
import '../repair.dart';
import '../send.dart';
import '../widgets.dart';
import 'appointments.dart';
import 'clients.dart';
import 'invoice.dart';
import 'job_form.dart';
import 'products.dart';
import 'scanner.dart';
import 'sell.dart';
import 'staff.dart';
import 'vehicles.dart';

/// Finds a job card by scanning its key tag, or typing its number or the
/// car's plate, and opens it.
Future<void> findJob(BuildContext context) async {
  final c = TextEditingController();
  final code = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('find_job')),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: InputDecoration(
          labelText: tr('job_or_plate'),
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: hasCameraScan
              ? IconButton(
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  onPressed: () async {
                    final v = await scanBarcode(ctx);
                    if (v != null && ctx.mounted) Navigator.pop(ctx, v);
                  },
                )
              : null,
        ),
        // A USB scanner types the code and presses Enter.
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('ok'))),
      ],
    ),
  );
  if (code == null || code.trim().isEmpty || !context.mounted) return;
  final j = await Db.jobByCode(code);
  if (!context.mounted) return;
  if (j != null) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => JobScreen(id: j.id!)));
    return;
  }
  // A known car with no open job card: open the car.
  final v = await Db.vehicleByPlate(code);
  if (!context.mounted) return;
  if (v != null) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => VehicleScreen(id: v.id!)));
  } else {
    toast(context, tr('job_not_found'));
  }
}

/// The job board: cars in the workshop, ready for collection, and handed over.
class JobsScreen extends StatefulWidget {
  const JobsScreen({super.key, this.tab = 0});
  final int tab;

  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> with SingleTickerProviderStateMixin {
  static const _tabs = [
    ['received', 'diagnosis', 'approval', 'repair', 'parts'],
    ['ready'],
    ['delivered'],
  ];
  late final _tc = TabController(length: _tabs.length, vsync: this, initialIndex: widget.tab);
  final _q = TextEditingController();
  List<Job>? _items;
  BoardCounts? _b;
  String? _status;

  @override
  void initState() {
    super.initState();
    _tc.addListener(() {
      if (!_tc.indexIsChanging) {
        _status = null;
        _load();
      }
    });
    Db.jobsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Db.jobsChanged.removeListener(_load);
    _tc.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final items = await Db.jobs(
        statuses: _status == null ? _tabs[_tc.index] : [_status!], q: _q.text.trim(), limit: _tc.index == 2 ? 100 : 500);
    final b = await Db.board();
    if (mounted) {
      setState(() {
        _items = items;
        _b = b;
      });
    }
  }

  Future<void> _open(Job j) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => JobScreen(id: j.id!)));
    _load();
  }

  String _tabLabel(int i) {
    final b = _b;
    final n = b == null ? null : [b.inShop - b.ready, b.ready, null][i];
    final label = tr(['in_workshop', 'ready_cars', 'js_delivered'][i]);
    return n == null ? label : '$label ($n)';
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr('jobs')),
        actions: [
          IconButton(
            tooltip: tr('find_job'),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            onPressed: () async {
              await findJob(context);
              _load();
            },
          ),
        ],
        bottom: TabBar(
          controller: _tc,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: [for (var i = 0; i < _tabs.length; i++) Tab(text: _tabLabel(i))],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: tr('new_job'),
        onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const JobForm()));
          _load();
        },
        child: const Icon(Icons.car_repair_rounded),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _q,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_job')),
            onChanged: (_) => _load(),
          ),
        ),
        if (_tc.index == 0)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: [
              for (final s in [null, ..._tabs[0]])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    avatar: s == null ? null : Icon(statusIcons[s], size: 16, color: statusColors[s]),
                    label: Text(s == null ? tr('all') : tr('js_$s')),
                    selected: _status == s,
                    onSelected: (_) {
                      setState(() => _status = s);
                      _load();
                    },
                  ),
                ),
            ]),
          ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.car_repair_rounded, message: tr('no_jobs'))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 88),
                        itemCount: items.length,
                        itemBuilder: (context, i) {
                          final j = items[i];
                          final late = j.isLate(now);
                          final waiting = j.readyAt == null ? 0 : now.difference(j.readyAt!).inDays;
                          return Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(22),
                              onTap: () => _open(j),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                                child: Row(children: [
                                  Column(children: [
                                    PlateChip(j.plate ?? ''),
                                    const SizedBox(height: 6),
                                    Text('#${j.ticket}',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: late ? cs.error : cs.outline)),
                                  ]),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Row(children: [
                                        Flexible(
                                          child: Text(
                                              [j.vehicleTitle ?? '', j.partyName ?? ''].where((x) => x.isNotEmpty).join('  ·  '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontWeight: FontWeight.w600)),
                                        ),
                                        if (j.urgent) ...[
                                          const SizedBox(width: 6),
                                          Icon(Icons.bolt_rounded, size: 18, color: Colors.orange.shade800),
                                        ],
                                        if (j.warranty) ...[
                                          const SizedBox(width: 4),
                                          const Icon(Icons.verified_user_rounded, size: 16, color: Color(0xFF2E7D32)),
                                        ],
                                      ]),
                                      if ((j.complaint ?? '').isNotEmpty)
                                        Text(j.complaint!,
                                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                                      Text(
                                        [
                                          if (j.promisedAt != null && j.inWork) '${tr('promised_at')}: ${app.dateTime(j.promisedAt!)}',
                                          if (j.deliveredAt != null) app.dateTime(j.deliveredAt!),
                                          if ((j.bay ?? '').isNotEmpty) j.bay!,
                                          if (j.mechanicName != null && app.multiStaff) j.mechanicName!,
                                          if (j.status == 'ready' && waiting > 0) tr('waiting_days').replaceAll('{n}', '$waiting'),
                                        ].join('  ·  '),
                                        style: TextStyle(fontSize: 12, color: cs.outline),
                                      ),
                                      const SizedBox(height: 4),
                                      StatusPill(j.status, late: late),
                                    ]),
                                  ),
                                ]),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ]),
    );
  }
}

/// One job card: the car's progress through the workshop, the estimate and
/// the work, and the invoice.
class JobScreen extends StatefulWidget {
  const JobScreen({super.key, required this.id, this.justOpened = false});
  final int id;
  final bool justOpened;

  @override
  State<JobScreen> createState() => _JobScreenState();
}

class _JobScreenState extends State<JobScreen> {
  Job? _j;
  Party? _customer;
  Sale? _sale;
  List<Appointment> _trips = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final j = await Db.job(widget.id);
    final c = j?.partyId == null ? null : await Db.party(j!.partyId!);
    final s = j?.saleId == null ? null : await Db.sale(j!.saleId!);
    final trips = await Db.jobAppointments(widget.id);
    if (mounted) {
      setState(() {
        _j = j;
        _customer = c;
        _sale = s;
        _trips = trips;
      });
    }
  }

  Job get j => _j!;

  /// The lines can change until the job card is invoiced.
  bool get _editable => j.open && !j.invoiced;

  Future<void> _saveLines() async {
    await Db.saveJob(j);
    await _load();
  }

  Future<void> _addLine() async {
    final p = await pickProduct(context);
    if (p == null || !mounted) return;
    final mech = _j?.mechanicId == null ? null : await Db.staffMember(j.mechanicId);
    final line = lineFrom(p, staff: mech);
    // On an approved job, added lines wait for the customer's yes again.
    line.approved = !(j.approvedAt != null && j.status != 'approval');
    if (j.warranty) line.price = 0;
    final edited = await _editLine(line, isNew: true);
    if (edited == null) return;
    j.items.add(edited);
    await _saveLines();
  }

  Future<void> _addTyped() async {
    final edited = await _editLine(JobItem(name: '', kind: 'labour', approved: j.approvedAt == null), isNew: true);
    if (edited == null || edited.name.isEmpty) return;
    j.items.add(edited);
    await _saveLines();
  }

  /// Edits a line's description, quantity, price, mechanic, warranty and approval.
  Future<JobItem?> _editLine(JobItem it, {bool isNew = false}) async {
    final l = it.copy();
    final name = TextEditingController(text: l.name);
    final qty = TextEditingController(text: app.number(l.qty));
    final price = TextEditingController(text: numText(l.price));
    final note = TextEditingController(text: l.note ?? '');
    final wm = TextEditingController(text: numText(l.warrantyMonths));
    final wk = TextEditingController(text: numText(l.warrantyKm));
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(isNew ? tr('add_line') : tr('edit_line')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<String>(
                segments: [for (final k in itemKinds) ButtonSegment(value: k, label: Text(kindName(k)))],
                selected: {l.kind},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setD(() => l.kind = v.first),
              ),
              const SizedBox(height: 12),
              TextField(controller: name, autofocus: l.name.isEmpty, decoration: InputDecoration(labelText: tr('description'))),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: NumField(controller: qty, label: tr(l.kind == 'labour' ? 'hours_or_qty' : 'qty'))),
                const SizedBox(width: 8),
                Expanded(child: NumField(controller: price, label: tr('unit_price'))),
              ]),
              const SizedBox(height: 12),
              TextField(
                  controller: note,
                  decoration: InputDecoration(labelText: tr(l.kind == 'part' ? 'part_no_or_note' : 'note'))),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: NumField(controller: wm, label: tr('warranty_months'))),
                const SizedBox(width: 8),
                Expanded(child: NumField(controller: wk, label: tr('warranty_km'))),
              ]),
              if (app.multiStaff)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.engineering_rounded),
                  title: Text(tr('done_by')),
                  subtitle: Text(l.staffName ?? tr('no_staff')),
                  onTap: () async {
                    final s = await pickStaff(ctx, technicians: true);
                    if (s != null) {
                      setD(() {
                        l.staffId = s.id;
                        l.staffName = s.id == null ? null : s.name;
                        l.commissionPct = s.commission;
                      });
                    }
                  },
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('approved_by_customer')),
                value: l.approved,
                onChanged: (v) => setD(() => l.approved = v),
              ),
            ]),
          ),
          actions: [
            if (!isNew) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: Text(tr('delete'))),
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: Text(tr('ok'))),
          ],
        ),
      ),
    );
    if (res == null) return null;
    if (res == 'delete') {
      j.items.remove(it);
      await _saveLines();
      return null;
    }
    l
      ..name = name.text.trim()
      ..qty = (parseNum(qty.text) ?? 1).clamp(0.01, 1e9).toDouble()
      ..price = (parseNum(price.text) ?? 0).clamp(0, 1e12).toDouble()
      ..note = note.text.trim().isEmpty ? null : note.text.trim()
      ..warrantyMonths = (parseNum(wm.text) ?? 0).round()
      ..warrantyKm = (parseNum(wk.text) ?? 0).round();
    if (l.name.isEmpty) return null;
    return l;
  }

  Future<void> _tapLine(JobItem it) async {
    if (!_editable) return;
    final edited = await _editLine(it);
    if (edited == null) return;
    final i = j.items.indexOf(it);
    if (i < 0) return;
    j.items[i] = edited;
    await _saveLines();
  }

  Future<void> _diagnosis() async {
    final c = TextEditingController(text: j.diagnosis ?? '');
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('diagnosis')),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLines: 5,
          minLines: 3,
          decoration: InputDecoration(hintText: tr('diagnosis_hint')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('save'))),
        ],
      ),
    );
    if (v == null) return;
    j.diagnosis = v.trim();
    await Db.setJob(j.id!, {'diagnosis': j.diagnosis!.isEmpty ? null : j.diagnosis});
    if (j.status == 'received' && j.diagnosis!.isNotEmpty) await Db.setJobStatus(j.id!, 'diagnosis');
    await _load();
  }

  /// Moves the job card on; asks what each step needs.
  Future<void> _advance([String? to]) async {
    final next = to ?? j.nextStatus;
    if (next == null) return;
    if (next == 'approval' && j.items.isEmpty) {
      toast(context, tr('add_lines_first'));
      return;
    }
    if (next == 'repair' && j.status == 'approval') {
      // Approving: the lines the customer said yes to.
      if (!await _approve()) return;
    }
    if (next == 'delivered') {
      await _handOver();
      return;
    }
    await Db.setJobStatus(j.id!, next);
    await _load();
    if (!mounted) return;
    toast(context, tr('status_changed').replaceAll('{status}', tr('js_$next')));
    if (next == 'approval' && (j.partyPhone ?? '').isNotEmpty && await confirm(context, tr('send_estimate_now'))) {
      await whatsapp(j.partyPhone!, estimateText(j));
    }
    if (next == 'ready' && (j.partyPhone ?? '').isNotEmpty && mounted && await confirm(context, tr('notify_ready'))) {
      await whatsapp(j.partyPhone!, jobMessage(j, due: _sale?.due));
    }
  }

  /// The customer's approval of the estimate, line by line. Returns false when cancelled.
  Future<bool> _approve() async {
    final lines = [for (final i in j.items) i.copy()];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final total = lines.where((l) => l.approved).fold(0.0, (a, l) => a + l.total);
          return AlertDialog(
            title: Text(tr('customer_approval')),
            content: SizedBox(
              width: 420,
              child: ListView(shrinkWrap: true, children: [
                for (final l in lines)
                  CheckboxListTile(
                    dense: true,
                    value: l.approved,
                    title: Text(l.name),
                    subtitle: Text(app.money(l.total)),
                    onChanged: (v) => setD(() => l.approved = v ?? false),
                  ),
                const Divider(),
                KV(tr('approved_total'), app.money(app.applyTax(total).$2), bold: true),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('approve'))),
            ],
          );
        },
      ),
    );
    if (ok != true) return false;
    j.items
      ..clear()
      ..addAll(lines);
    await Db.saveJob(j);
    return true;
  }

  /// Hands the car back: the invoice first (if not made), the payment, and
  /// the next service.
  Future<void> _handOver() async {
    var s = _sale;
    if (s == null && j.approvedItems.isNotEmpty) {
      final made = await _invoice();
      if (!made || !mounted) return;
      await _load();
      s = _sale;
      if (s == null) return;
    }
    if (s != null && s.due > 0.004 && mounted) {
      final go = await confirm(context, tr('hand_over_with_due').replaceAll('{due}', app.money(s.due)));
      if (!go) return;
    }
    if (!mounted) return;
    // The next service: in so many km and months, from Settings.
    final km = TextEditingController(text: app.serviceKm > 0 ? numText(j.mileage + app.serviceKm) : '');
    var date = app.serviceMonths > 0 ? DateTime(DateTime.now().year, DateTime.now().month + app.serviceMonths, DateTime.now().day) : null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(tr('hand_over')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('next_service'), style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            NumField(controller: km, label: '${tr('at_km')} (${tr('km')})'),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.event_rounded),
              label: Text(date == null ? tr('no_date') : app.date(date!)),
              onPressed: () async {
                final d = await showDatePicker(
                  context: ctx,
                  initialDate: date ?? DateTime.now().add(const Duration(days: 180)),
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 3 * 365)),
                );
                setD(() => date = d);
              },
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('hand_over'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final nk = (parseNum(km.text) ?? 0).round();
    await Db.setJob(j.id!, {'next_km': nk > 0 ? nk : null, 'next_date': date?.toIso8601String()});
    await Db.setJobStatus(j.id!, 'delivered');
    await _load();
    if (mounted) toast(context, tr('handed_over'));
  }

  /// Makes the invoice from the approved lines. Returns true when it was saved.
  Future<bool> _invoice() async {
    if (j.approvedItems.isEmpty) {
      toast(context, tr('nothing_to_invoice'));
      return false;
    }
    final cart = Cart()
      ..setCustomer(_customer)
      ..fromJob(j)
      ..staff = await Db.staffMember(j.staffId) ?? await defaultStaff();
    if (!mounted) return false;
    final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CheckoutScreen(cart: cart)));
    await _load();
    return done == true || _sale != null;
  }

  Future<void> _void() async {
    if (!await confirm(context, tr('void_job_confirm'))) return;
    final ok = await Db.voidJob(j.id!);
    if (!mounted) return;
    if (!ok) {
      toast(context, tr('void_invoice_first'));
      return;
    }
    await _load();
  }

  Future<void> _setStatus() async {
    final s = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (final st in Job.statuses)
            if (st != j.status && st != 'delivered')
              ListTile(
                leading: Icon(statusIcons[st], color: statusColors[st]),
                title: Text(tr('js_$st')),
                onTap: () => Navigator.pop(ctx, st),
              ),
        ]),
      ),
    );
    if (s == null) return;
    await Db.setJobStatus(j.id!, s);
    _load();
  }

  Future<void> _book(String kind) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AppointmentForm(
          day: DateTime.now(),
          client: _customer,
          kind: kind,
          jobId: j.id,
          vehicleId: j.vehicleId,
          address: _customer?.address,
        ),
      ),
    );
    _load();
  }

  Widget _progress() {
    final cs = Theme.of(context).colorScheme;
    final at = Job.steps.indexOf(j.status == 'parts' ? 'repair' : j.status);
    return Row(children: [
      for (var i = 0; i < Job.steps.length; i++)
        Expanded(
          child: Column(children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: i <= at ? statusColors[Job.steps[i]] : cs.surfaceContainerHighest,
              child: Icon(statusIcons[Job.steps[i]], size: 16, color: i <= at ? Colors.white : cs.outline),
            ),
            const SizedBox(height: 4),
            Text(tr('js_${Job.steps[i]}'),
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(fontSize: 10, fontWeight: i == at ? FontWeight.bold : null)),
          ]),
        ),
    ]);
  }

  Widget _lines() {
    final cs = Theme.of(context).colorScheme;
    final (tax, total) = app.applyTax(j.warranty ? 0 : j.approvedTotal);
    final (_, estimate) = app.applyTax(j.estimate);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.build_rounded, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('work_and_parts'), style: const TextStyle(fontWeight: FontWeight.bold))),
            if (_editable) ...[
              IconButton(tooltip: tr('add_line'), icon: const Icon(Icons.playlist_add_rounded), onPressed: _addTyped),
              FilledButton.tonalIcon(
                onPressed: _addLine,
                icon: const Icon(Icons.add_rounded),
                label: Text(tr('add_item')),
              ),
            ],
          ]),
          if (j.items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(tr('no_lines'), textAlign: TextAlign.center, style: TextStyle(color: cs.outline)),
            ),
          for (final it in j.items)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              onTap: () => _tapLine(it),
              leading: Icon(kindIcons[it.kind], color: it.approved ? cs.primary : cs.outline),
              title: Text(it.name,
                  style: TextStyle(
                      decoration: it.approved ? null : TextDecoration.lineThrough, color: it.approved ? null : cs.outline)),
              subtitle: Text([
                '${app.number(it.qty)} × ${app.money(it.price)}',
                if ((it.note ?? '').isNotEmpty) it.note!,
                if (it.warrantyMonths > 0 || it.warrantyKm > 0) '${tr('warranty')} ${warrantyText(it.warrantyMonths, it.warrantyKm)}',
                if (it.staffName != null && app.multiStaff) it.staffName!,
                if (!it.approved) tr('not_approved'),
              ].join('  ·  ')),
              trailing: Text(app.money(it.total), style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          if (j.items.isNotEmpty) ...[
            const Divider(),
            KV(tr('parts'), app.money(j.partsTotal)),
            KV(tr('labour'), app.money(j.labourTotal)),
            if (j.approvedTotal - j.partsTotal - j.labourTotal > 0.004)
              KV(tr('kind_other'), app.money(j.approvedTotal - j.partsTotal - j.labourTotal)),
            if (j.hasDeclined) KV(tr('estimate_total'), app.money(estimate), color: cs.outline),
            if (tax > 0) KV(tr('tax'), app.money(tax)),
            KV(j.warranty ? tr('warranty_no_charge') : tr('total'), app.money(total), bold: true),
          ],
        ]),
      ),
    );
  }

  Future<void> _guard(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (mounted) toast(context, '${tr('print_failed')}: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final jj = _j;
    final cs = Theme.of(context).colorScheme;
    if (jj == null) return Scaffold(appBar: BlueBar(), body: const Center(child: CircularProgressIndicator()));
    final next = jj.nextStatus;
    final s = _sale;
    return Scaffold(
      appBar: BlueBar(
        title: Text('${tr('job_card')} #${jj.ticket}'),
        actions: [
          if (!jj.voided)
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'edit':
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => JobForm(job: jj)));
                    _load();
                  case 'status':
                    await _setStatus();
                  case 'key':
                    await _guard(() => printKeyTag(jj));
                  case 'card':
                    await _guard(() => printJobCard(jj));
                  case 'estimate':
                    await _guard(() => printJobCard(jj, estimate: true));
                  case 'pickup':
                    await _book('pickup');
                  case 'delivery':
                    await _book('delivery');
                  case 'vehicle':
                    if (jj.vehicleId != null) {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => VehicleScreen(id: jj.vehicleId!)));
                      _load();
                    }
                  case 'customer':
                    if (jj.partyId != null) {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => ClientScreen(id: jj.partyId!)));
                      _load();
                    }
                  case 'void':
                    await _void();
                }
              },
              itemBuilder: (_) => [
                if (jj.open) PopupMenuItem(value: 'edit', child: Text(tr('edit_check_in'))),
                if (jj.open) PopupMenuItem(value: 'status', child: Text(tr('set_status'))),
                PopupMenuItem(value: 'card', child: Text(tr('print_job_card'))),
                PopupMenuItem(value: 'estimate', child: Text(tr('print_estimate'))),
                PopupMenuItem(value: 'key', child: Text(tr('print_key_tag'))),
                if (jj.open) PopupMenuItem(value: 'pickup', child: Text(tr('book_pickup'))),
                if (jj.open) PopupMenuItem(value: 'delivery', child: Text(tr('book_delivery'))),
                PopupMenuItem(value: 'vehicle', child: Text(tr('vehicle_file'))),
                if (jj.partyId != null) PopupMenuItem(value: 'customer', child: Text(tr('client_file'))),
                if (!jj.invoiced) PopupMenuItem(value: 'void', child: Text(tr('void_job'))),
              ],
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
        if (widget.justOpened) ...[
          Icon(Icons.check_circle_rounded, size: 56, color: Colors.green.shade700),
          Text(tr('job_opened'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
        ],
        if (jj.voided)
          Card(
            color: cs.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(tr('voided'), textAlign: TextAlign.center, style: TextStyle(color: cs.onErrorContainer)),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                PlateChip(jj.plate ?? '', big: true),
                if (jj.urgent)
                  Chip(
                    avatar: Icon(Icons.bolt_rounded, color: Colors.orange.shade800, size: 18),
                    label: Text(tr('urgent')),
                    visualDensity: VisualDensity.compact,
                  ),
                if (jj.warranty)
                  Chip(
                    avatar: const Icon(Icons.verified_user_rounded, color: Color(0xFF2E7D32), size: 18),
                    label: Text(tr('warranty_job')),
                    visualDensity: VisualDensity.compact,
                  ),
                StatusPill(jj.status, late: jj.isLate()),
              ]),
              if ((jj.vehicleTitle ?? '').isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(jj.vehicleTitle!, style: Theme.of(context).textTheme.titleMedium),
              ],
              const SizedBox(height: 12),
              if (!jj.voided) _progress(),
              if (next != null && !jj.voided) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _advance,
                  style: FilledButton.styleFrom(padding: const EdgeInsets.all(14), backgroundColor: statusColors[next]),
                  icon: Icon(statusIcons[next]),
                  label: Text(tr(jj.status == 'approval' ? 'js_next_approve' : 'js_next_$next')),
                ),
              ],
              if (jj.status == 'repair' && !jj.voided)
                TextButton.icon(
                  onPressed: () => _advance('parts'),
                  icon: Icon(statusIcons['parts']),
                  label: Text(tr('js_next_parts')),
                ),
            ]),
          ),
        ),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text(jj.partyName ?? tr('walk_in')),
              subtitle: Text([
                if ((jj.partyPhone ?? '').isNotEmpty) jj.partyPhone!,
                if ((_customer?.note ?? '').isNotEmpty) _customer!.note!,
              ].join('\n')),
              trailing: (jj.partyPhone ?? '').isEmpty
                  ? null
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: tr('call_customer'),
                        icon: const Icon(Icons.call_rounded),
                        onPressed: () => launchUrl(Uri(scheme: 'tel', path: jj.partyPhone)),
                      ),
                      IconButton(
                        tooltip: tr('whatsapp_chat'),
                        icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                        onPressed: () => whatsapp(
                            jj.partyPhone!,
                            switch (jj.status) {
                              'approval' => estimateText(jj),
                              'ready' => jobMessage(jj, due: _sale?.due),
                              'delivered' => jobMessage(jj, key: 'thanks_msg'),
                              _ => jobMessage(jj, key: 'received_msg'),
                            }),
                      ),
                    ]),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.speed_rounded),
              title: Text(tr('mileage')),
              trailing: Text('${app.number(jj.mileage)}\u00A0${tr('km')}  ·  ${tr('fuel_level')} ${jj.fuel}/8'),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.event_available_rounded),
              title: Text(tr('promised_at')),
              trailing: Text(jj.promisedAt == null ? '-' : app.dateTime(jj.promisedAt!),
                  style: TextStyle(color: jj.isLate() ? cs.error : null)),
            ),
            if ((jj.bay ?? '').isNotEmpty)
              ListTile(dense: true, leading: const Icon(Icons.garage_rounded), title: Text(tr('bay')), trailing: Text(jj.bay!)),
            if (app.multiStaff && jj.staffName != null)
              ListTile(
                  dense: true,
                  leading: const Icon(Icons.support_agent_rounded),
                  title: Text(tr('advisor')),
                  trailing: Text(jj.staffName!)),
            if (app.multiStaff && jj.mechanicName != null)
              ListTile(
                  dense: true,
                  leading: const Icon(Icons.engineering_rounded),
                  title: Text(tr('mechanic')),
                  trailing: Text(jj.mechanicName!)),
            for (final t in _trips)
              ListTile(
                dense: true,
                leading: Icon(appointmentIcons[t.kind]),
                title: Text('${tr('kind_${t.kind}')}  ·  ${app.dateTime(t.start)}'),
                subtitle: Text([tr('st_${t.status}'), if (t.staffName != null) t.staffName!].join('  ·  ')),
              ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.login_rounded),
              title: Text(tr('checked_in')),
              trailing: Text(app.dateTime(jj.date)),
            ),
            if (jj.approvedAt != null)
              ListTile(
                  dense: true,
                  leading: Icon(statusIcons['approval']),
                  title: Text(tr('approved_at')),
                  trailing: Text(app.dateTime(jj.approvedAt!))),
            if (jj.readyAt != null)
              ListTile(
                  dense: true,
                  leading: Icon(statusIcons['ready']),
                  title: Text(tr('js_ready')),
                  trailing: Text(app.dateTime(jj.readyAt!))),
            if (jj.deliveredAt != null)
              ListTile(
                  dense: true,
                  leading: Icon(statusIcons['delivered']),
                  title: Text(tr('js_delivered')),
                  trailing: Text(app.dateTime(jj.deliveredAt!))),
          ]),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('complaint'), style: TextStyle(color: cs.outline, fontSize: 12)),
              Text((jj.complaint ?? '').isEmpty ? '-' : jj.complaint!),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: Text(tr('diagnosis'), style: TextStyle(color: cs.outline, fontSize: 12))),
                if (jj.open)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_note_rounded),
                    onPressed: _diagnosis,
                  ),
              ]),
              Text((jj.diagnosis ?? '').isEmpty ? tr('no_diagnosis') : jj.diagnosis!),
              if (jj.findings.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(tr('inspection'), style: TextStyle(color: cs.outline, fontSize: 12)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  for (final p in jj.findings)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(Icons.circle,
                          size: 12, color: jj.inspection[p] == 'now' ? const Color(0xFFC62828) : const Color(0xFFEF6C00)),
                      label: Text('${tr('insp_$p')}: ${tr('insp_${jj.inspection[p]}')}', style: const TextStyle(fontSize: 12)),
                    ),
                ]),
              ],
              if ((jj.bodyNotes ?? '').isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(tr('body_notes'), style: TextStyle(color: cs.outline, fontSize: 12)),
                Text(jj.bodyNotes!),
              ],
              if ((jj.note ?? '').isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(tr('note'), style: TextStyle(color: cs.outline, fontSize: 12)),
                Text(jj.note!),
              ],
            ]),
          ),
        ),
        _lines(),
        if (jj.status == 'approval' && jj.items.isNotEmpty)
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            if ((jj.partyPhone ?? '').isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => whatsapp(jj.partyPhone!, estimateText(jj)),
                icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                label: Text(tr('send_estimate')),
              ),
            OutlinedButton.icon(
              onPressed: () => _guard(() => printJobCard(jj, estimate: true)),
              icon: const Icon(Icons.request_quote_rounded),
              label: Text(tr('print_estimate')),
            ),
          ]),
        if (s != null)
          Card(
            color: s.due > 0.004 ? cs.errorContainer.withValues(alpha: 0.4) : Colors.green.withValues(alpha: 0.08),
            child: ListTile(
              leading: const Icon(Icons.receipt_long_rounded),
              title: Text('${tr('invoice')} #${s.ticket}  ·  ${app.money(s.total)}'),
              subtitle: Text(s.due > 0.004 ? '${tr('due')}: ${app.money(s.due)}' : tr('paid_in_full')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceScreen(id: s.id!)));
                _load();
              },
            ),
          )
        else if (jj.open && jj.approvedItems.isNotEmpty && (jj.status == 'repair' || jj.status == 'ready' || jj.status == 'parts'))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton.icon(
              onPressed: _invoice,
              icon: const Icon(Icons.receipt_long_rounded),
              label: Text(tr('make_invoice')),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
          OutlinedButton.icon(
              onPressed: () => _guard(() => printJobCard(jj)),
              icon: const Icon(Icons.description_rounded),
              label: Text(tr('print_job_card'))),
          OutlinedButton.icon(
              onPressed: () => _guard(() => printKeyTag(jj)),
              icon: const Icon(Icons.key_rounded),
              label: Text(tr('print_key_tag'))),
        ]),
        if (widget.justOpened) ...[
          const SizedBox(height: 12),
          if ((jj.partyPhone ?? '').isNotEmpty)
            OutlinedButton.icon(
              onPressed: () => whatsapp(jj.partyPhone!, jobMessage(jj, key: 'received_msg')),
              icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
              label: Text(tr('notify_received')),
            ),
        ],
      ]),
    );
  }
}
