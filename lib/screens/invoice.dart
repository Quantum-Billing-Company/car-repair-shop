import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../receipt.dart';
import '../repair.dart';
import '../send.dart';
import '../widgets.dart';
import '../zatca/service.dart';
import 'clients.dart';
import 'jobs.dart';
import 'vehicles.dart';

/// One invoice: its lines, the payment, ZATCA, and everything to print or send.
class InvoiceScreen extends StatefulWidget {
  const InvoiceScreen({super.key, required this.id, this.change = 0, this.justSold = false});
  final int id;
  final double change;
  final bool justSold;

  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  Sale? _s;
  Party? _customer;
  List<Map<String, Object?>> _docs = [];
  bool _sending = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    Zatca.changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Zatca.changes.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    // Reloads can overlap (a background ZATCA send), so print only once.
    final first = !_loaded;
    _loaded = true;
    final s = await Db.sale(widget.id);
    final docs = <Map<String, Object?>>[];
    for (final t in ['388', '381']) {
      final d = await Db.zatcaDoc(widget.id, t);
      if (d != null) docs.add(d);
    }
    final c = s?.partyId == null ? null : await Db.party(s!.partyId!);
    if (mounted) {
      setState(() {
        _s = s;
        _docs = docs;
        _customer = c;
      });
    }
    if (first && s != null && widget.justSold && app.autoPrint) {
      try {
        await printReceipt(s, direct: true);
      } catch (e) {
        if (mounted) toast(context, '${tr('print_failed')}: $e');
      }
    }
  }

  Future<void> _void() async {
    if (!await confirm(context, tr('void_confirm'))) return;
    await Db.voidSale(widget.id);
    // A signed invoice is cancelled with a credit note, never deleted.
    final s = await Db.sale(widget.id);
    if (s != null && _docs.any((d) => d['type'] == '388')) {
      try {
        await Zatca.sign(s, type: '381');
      } catch (e) {
        if (mounted) toast(context, 'ZATCA: $e');
      }
    }
    _load();
  }

  /// Takes what the customer still owes.
  Future<void> _collect() async {
    final s = _s!;
    final credit = _customer?.credit ?? 0;
    final amount = TextEditingController(text: app.number(s.due));
    var method = credit >= s.due - 0.004 ? 'wallet' : 'cash';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(tr('collect')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            KV(tr('due'), app.money(s.due), bold: true),
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              for (final m in ['cash', 'card', 'transfer', if (credit > 0.004) 'wallet'])
                ChoiceChip(label: Text(tr(m)), selected: method == m, onSelected: (_) => setD(() => method = m)),
            ]),
            if (method == 'wallet')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(tr('wallet_left').replaceAll('{amount}', app.money(credit))),
              ),
            const SizedBox(height: 12),
            NumField(controller: amount, label: tr('amount'), autofocus: true),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('collect'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    var v = parseNum(amount.text) ?? 0;
    if (method == 'wallet' && v > credit) v = credit;
    if (v <= 0) return;
    await Db.payInvoice(widget.id, v, method);
    if (mounted) toast(context, tr('payment_taken'));
    await _load();
  }

  Future<void> _send(Map<String, Object?> d) async {
    setState(() => _sending = true);
    final st = await Zatca.send(d['id'] as int);
    if (!mounted) return;
    setState(() => _sending = false);
    toast(context, tr('zatca_$st'));
    _load();
  }

  Widget _zatcaCard(Map<String, Object?> d) {
    final st = d['status'] as String;
    final color = switch (st) {
      'reported' => Colors.green.shade700,
      'rejected' => Theme.of(context).colorScheme.error,
      _ => Colors.orange.shade800,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(st == 'reported' ? Icons.verified_rounded : Icons.cloud_upload_rounded, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${tr(d['type'] == '381' ? 'credit_note' : 'zatca_invoice')} • ${tr('zatca_$st')}',
                  style: TextStyle(fontWeight: FontWeight.bold, color: color)),
            ),
          ]),
          if ((d['message'] as String? ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(d['message'] as String, style: const TextStyle(fontSize: 12)),
            ),
          if (st != 'reported') ...[
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: _sending ? null : () => _send(d),
              icon: _sending
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send_rounded),
              label: Text(tr('zatca_send')),
            ),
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
    final s = _s;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(
        title: Text('${tr('invoice')} #${s?.ticket ?? ticketOf(widget.id)}'),
        actions: [
          if (s != null && !s.voided)
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'void':
                    await _void();
                  case 'job':
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => JobScreen(id: s.jobId!)));
                    _load();
                  case 'vehicle':
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => VehicleScreen(id: s.vehicleId!)));
                    _load();
                  case 'customer':
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => ClientScreen(id: s.partyId!)));
                    _load();
                }
              },
              itemBuilder: (_) => [
                if (s.jobId != null) PopupMenuItem(value: 'job', child: Text(tr('job_card'))),
                if (s.vehicleId != null) PopupMenuItem(value: 'vehicle', child: Text(tr('vehicle_file'))),
                if (s.partyId != null) PopupMenuItem(value: 'customer', child: Text(tr('client_file'))),
                PopupMenuItem(value: 'void', child: Text(tr('void'))),
              ],
            ),
        ],
      ),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (widget.justSold) ...[
                Icon(Icons.check_circle_rounded, size: 64, color: Colors.green.shade700),
                Text(tr('invoice_saved'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
                if (widget.change > 0.004)
                  Text('${tr('change')}: ${app.money(widget.change)}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.green.shade800)),
                const SizedBox(height: 12),
              ],
              if (s.voided)
                Card(
                  color: cs.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(tr('voided'), textAlign: TextAlign.center, style: TextStyle(color: cs.onErrorContainer)),
                  ),
                ),
              Card(
                child: Column(children: [
                  ListTile(
                    leading: const Icon(Icons.person_rounded),
                    title: Text(s.partyName ?? tr('walk_in')),
                    subtitle: (s.partyPhone ?? '').isEmpty ? null : Text(s.partyPhone!),
                    trailing: (s.partyPhone ?? '').isEmpty
                        ? null
                        : IconButton(
                            tooltip: tr('call_customer'),
                            icon: const Icon(Icons.call_rounded),
                            onPressed: () => launchUrl(Uri(scheme: 'tel', path: s.partyPhone)),
                          ),
                  ),
                  if ((s.plate ?? '').isNotEmpty)
                    ListTile(
                      leading: PlateChip(s.plate!),
                      title: Text(s.vehicleTitle ?? ''),
                      subtitle: s.mileage > 0 ? Text('${app.number(s.mileage)}\u00A0${tr('km')}') : null,
                    ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.schedule_rounded),
                    title: Text(tr('date')),
                    trailing: Text(app.dateTime(s.date)),
                  ),
                  if (s.jobId != null)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.assignment_rounded),
                      title: Text(tr('job_card')),
                      trailing: Text('#${ticketOf(s.jobId)}'),
                    ),
                  if (s.staffName != null && app.multiStaff)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.badge_rounded),
                      title: Text(tr('advisor')),
                      trailing: Text(s.staffName!),
                    ),
                ]),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Column(children: [
                    for (final it in s.items)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                            switch (it.kind) {
                              'part' => Icons.settings_rounded,
                              'labour' => Icons.build_rounded,
                              _ => Icons.receipt_rounded,
                            },
                            color: cs.primary),
                        title: Text(it.name),
                        subtitle: Text([
                          '${app.number(it.qty)} × ${app.money(it.price)}',
                          if ((it.note ?? '').isNotEmpty) it.note!,
                          if (it.hasWarranty) '${tr('warranty')} ${warrantyText(it.warrantyMonths, it.warrantyKm)}',
                          if (it.staffName != null && app.multiStaff) it.staffName!,
                        ].join('  ·  ')),
                        trailing: Text(app.money(it.total)),
                      ),
                    const Divider(),
                    KV(tr('subtotal'), app.money(s.subtotal)),
                    if (s.discount > 0) KV(tr('discount'), '- ${app.money(s.discount)}'),
                    if (s.service > 0) KV(tr('service'), app.money(s.service)),
                    if (s.tax > 0) KV(tr('tax'), app.money(s.tax)),
                    KV(tr('total'), app.money(s.total), bold: true),
                    KV('${tr('paid')} (${tr(s.method)})', app.money(s.paid)),
                    if (s.due > 0.004) KV(tr('due'), app.money(s.due), bold: true, color: cs.error),
                    if ((s.note ?? '').isNotEmpty) KV(tr('note'), s.note!),
                  ]),
                ),
              ),
              if (!s.voided && s.due > 0.004)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: OutlinedButton.icon(
                    onPressed: _collect,
                    icon: const Icon(Icons.payments_rounded),
                    label: Text('${tr('collect')}  ${app.money(s.due)}'),
                  ),
                ),
              for (final d in _docs) ...[const SizedBox(height: 12), _zatcaCard(d)],
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                OutlinedButton.icon(
                    onPressed: () => _guard(() => printReceipt(s)),
                    icon: const Icon(Icons.receipt_long_rounded),
                    label: Text(tr('print_receipt'))),
                OutlinedButton.icon(
                    onPressed: () => _guard(() => printInvoiceA4(s)),
                    icon: const Icon(Icons.description_rounded),
                    label: Text(tr('print_a4'))),
                OutlinedButton.icon(
                    onPressed: () => showSendSheet(context, s),
                    icon: const Icon(Icons.send_rounded),
                    label: Text(tr('send'))),
              ]),
              if (widget.justSold) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(context),
                  style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
                  icon: const Icon(Icons.done_all_rounded),
                  label: Text(tr('done')),
                ),
              ],
            ]),
    );
  }
}
