import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../receipt.dart';
import '../repair.dart';
import '../sound.dart';
import '../widgets.dart';
import '../zatca/service.dart';
import 'clients.dart';
import 'invoice.dart';
import 'products.dart';
import 'scanner.dart';
import 'staff.dart';
import 'vehicles.dart';

/// A line of the invoice being made: a part, labour or another charge.
class CartLine {
  final int? productId;
  String name;
  String? kind;
  double qty;
  double price;
  double cost;
  String? note;
  int warrantyMonths;
  int warrantyKm;

  /// Stock of the part when it was added (null: not tracked).
  final double? stock;

  /// Who did this line (optional): their commission is counted on it.
  Staff? staff;

  CartLine({
    this.productId,
    required this.name,
    this.kind,
    this.qty = 1,
    this.price = 0,
    this.cost = 0,
    this.note,
    this.warrantyMonths = 0,
    this.warrantyKm = 0,
    this.stock,
    this.staff,
  });

  factory CartLine.fromProduct(Product p, {double qty = 1, Staff? staff}) {
    final it = lineFrom(p, qty: qty, staff: staff);
    return CartLine(
      productId: p.id,
      name: it.name,
      kind: p.kind,
      qty: it.qty,
      price: it.price,
      cost: it.cost,
      note: it.note,
      warrantyMonths: it.warrantyMonths,
      warrantyKm: it.warrantyKm,
      stock: p.trackStock ? p.stock : null,
      staff: p.isLabour ? staff : null,
    );
  }

  factory CartLine.fromJob(JobItem it, {bool free = false}) => CartLine(
        productId: it.productId,
        name: it.name,
        kind: it.kind,
        qty: it.qty,
        price: free ? 0 : it.price,
        cost: it.cost,
        note: it.note,
        warrantyMonths: it.warrantyMonths,
        warrantyKm: it.warrantyKm,
        staff: it.staffId == null ? null : Staff(id: it.staffId, name: it.staffName ?? '', commission: it.commissionPct),
      );

  double get total => qty * price;

  SaleItem toItem() => SaleItem(
        productId: productId,
        name: name,
        qty: qty,
        price: price,
        cost: cost,
        kind: kind,
        note: note,
        staffId: staff?.id,
        commissionPct: staff?.commission ?? 0,
        warrantyMonths: warrantyMonths,
        warrantyKm: warrantyKm,
      );
}

class Cart extends ChangeNotifier {
  final lines = <CartLine>[];
  double discountValue = 0;
  bool discountPct = false;
  double servicePct = app.servicePct;
  Party? customer;
  Vehicle? vehicle;

  /// The job card being invoiced, and the odometer to print.
  Job? job;
  int mileage = 0;

  /// Who makes the invoice.
  Staff? staff;

  /// Starts from a job card's approved lines (free on a warranty comeback).
  void fromJob(Job j) {
    job = j;
    mileage = j.mileage;
    lines
      ..clear()
      ..addAll([for (final it in j.approvedItems) CartLine.fromJob(it, free: j.warranty)]);
    notifyListeners();
  }

  /// Sets the customer and their standing discount.
  void setCustomer(Party? p) {
    customer = p;
    if ((p?.discountPct ?? 0) > 0) {
      discountPct = true;
      discountValue = p!.discountPct;
    }
    if (vehicle != null && vehicle!.partyId != p?.id) vehicle = null;
    notifyListeners();
  }

  void setVehicle(Vehicle? v) {
    vehicle = v;
    mileage = v?.mileage ?? 0;
    notifyListeners();
  }

  double get itemsTotal => r2(lines.fold(0.0, (a, l) => a + l.total));

  /// The discount as an amount, capped by the max-discount setting.
  double get discount {
    final a = discountPct ? itemsTotal * discountValue / 100 : discountValue;
    return r2(a.clamp(0, itemsTotal * app.maxDiscountPct / 100).toDouble());
  }

  /// Service charge: a percent of the invoice after discount.
  double get service => r2((subtotal - discount).clamp(0, double.infinity) * servicePct / 100);

  void add(Product p, {double qty = 1, bool scanned = false}) {
    if (scanned) {
      Sounds.scan();
    } else {
      Sounds.add();
    }
    final i = p.id == null ? -1 : lines.indexWhere((l) => l.productId == p.id && l.staff?.id == staff?.id);
    if (i >= 0 && !p.isLabour) {
      lines[i].qty += qty;
    } else {
      lines.add(CartLine.fromProduct(p, qty: qty, staff: staff));
    }
    notifyListeners();
  }

  void addLine(CartLine l) {
    lines.add(l);
    notifyListeners();
  }

  void setQty(CartLine l, double q) {
    if (q <= 0) {
      lines.remove(l);
    } else {
      l.qty = q;
    }
    notifyListeners();
  }

  void clear() {
    lines.clear();
    discountValue = 0;
    discountPct = false;
    servicePct = app.servicePct;
    customer = null;
    vehicle = null;
    job = null;
    mileage = 0;
    notifyListeners();
  }

  void changed() => notifyListeners();

  double get count => lines.fold(0.0, (a, l) => a + l.qty);

  double get subtotal => itemsTotal;
  (double, double) get taxTotal => app.applyTax((subtotal - discount).clamp(0, double.infinity).toDouble() + service);
  double get tax => taxTotal.$1;
  double get total => taxTotal.$2;

  List<SaleItem> items() => [for (final l in lines) l.toItem()];
}

/// A counter sale: parts, labour or charges billed without a job card,
/// e.g. a part sold over the counter or a quick fix done at the door.
class SellScreen extends StatefulWidget {
  const SellScreen({super.key, this.customer, this.vehicle});
  final Party? customer;
  final Vehicle? vehicle;

  @override
  State<SellScreen> createState() => _SellScreenState();
}

class _SellScreenState extends State<SellScreen> {
  final cart = Cart();
  final _q = TextEditingController();
  List<Product> _items = [];
  String? _kind;

  @override
  void initState() {
    super.initState();
    _start();
    _load();
  }

  Future<void> _start() async {
    if (widget.customer?.id != null) cart.setCustomer(widget.customer);
    if (widget.vehicle != null) cart.setVehicle(widget.vehicle);
    cart.staff = await defaultStaff();
  }

  /// A line typed in: anything not on the price list.
  Future<void> _addLine() async {
    final name = TextEditingController();
    final price = TextEditingController();
    final qty = TextEditingController(text: '1');
    var kind = 'part';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(tr('add_line')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            SegmentedButton<String>(
              segments: [for (final k in itemKinds) ButtonSegment(value: k, label: Text(kindName(k)))],
              selected: {kind},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setD(() => kind = v.first),
            ),
            const SizedBox(height: 12),
            TextField(controller: name, autofocus: true, decoration: InputDecoration(labelText: tr('description'))),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: NumField(controller: qty, label: tr('qty'))),
              const SizedBox(width: 8),
              Expanded(child: NumField(controller: price, label: tr('unit_price'))),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('ok'))),
          ],
        ),
      ),
    );
    final q = parseNum(qty.text) ?? 1;
    if (ok != true || name.text.trim().isEmpty || q <= 0) return;
    cart.addLine(CartLine(name: name.text.trim(), kind: kind, qty: q, price: parseNum(price.text) ?? 0));
  }

  Future<void> _load() async {
    final items = await Db.products(q: _q.text.trim(), kind: _kind);
    if (mounted) setState(() => _items = items);
  }

  Future<void> _byCode(String code) async {
    final p = await Db.productByBarcode(code.trim());
    if (!mounted) return;
    if (p == null) {
      toast(context, tr('not_found'));
    } else {
      cart.add(p, scanned: true);
      _q.clear();
      _load();
    }
  }

  Future<void> _scan() async {
    final code = await scanBarcode(context);
    if (code != null) _byCode(code);
  }

  Future<void> _checkout() async {
    final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CheckoutScreen(cart: cart)));
    if (done == true) {
      cart.clear();
      cart.staff = await defaultStaff();
      _load();
    }
  }

  Future<void> _askQty(Product p) async {
    final c = TextEditingController(text: '1');
    final q = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(p.name),
        content: NumField(controller: c, label: '${tr('qty')}${p.unit == null ? '' : ' (${p.unit})'}', autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, parseNum(c.text)), child: Text(tr('ok'))),
        ],
      ),
    );
    if (q == null || q <= 0) return;
    cart.add(p, qty: q);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width > 800;
    final grid = Column(children: [
      _CustomerBar(cart: cart),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
        child: SegmentedButton<String?>(
          segments: [
            ButtonSegment(value: null, label: Text(tr('all'))),
            for (final k in itemKinds) ButtonSegment(value: k, icon: Icon(kindIcons[k], size: 18), label: Text(kindName(k))),
          ],
          selected: {_kind},
          showSelectedIcon: false,
          onSelectionChanged: (v) {
            setState(() => _kind = v.first);
            _load();
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: TextField(
          controller: _q,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: tr('search_part'),
            suffixIcon:
                hasCameraScan ? IconButton(icon: const Icon(Icons.qr_code_scanner_rounded), onPressed: _scan) : null,
          ),
          onChanged: (_) => _load(),
          // Hardware (USB/Bluetooth) scanners type the code and press Enter.
          onSubmitted: _byCode,
        ),
      ),
      Expanded(
        child: _items.isEmpty
            ? Center(
                child: TextButton.icon(
                  icon: const Icon(Icons.add_rounded),
                  label: Text(tr('add_product')),
                  onPressed: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => const ProductForm()));
                    _load();
                  },
                ),
              )
            : GridView.builder(
                padding: const EdgeInsets.all(8),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 160, childAspectRatio: 0.92, mainAxisSpacing: 6, crossAxisSpacing: 6),
                itemCount: _items.length,
                itemBuilder: (_, i) {
                  final p = _items[i];
                  final out = p.trackStock && p.stock <= 0;
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    color: out ? cs.errorContainer : null,
                    child: InkWell(
                      onTap: () => cart.add(p),
                      onLongPress: () => _askQty(p),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Icon(productIcon(p), color: cs.primary, size: 28),
                          const SizedBox(height: 4),
                          Expanded(
                            child: Center(
                              child: Text(p.name,
                                  textAlign: TextAlign.center,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                            ),
                          ),
                          Text(app.money(p.isLabour ? labourPrice(p) : p.price),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: cs.primary, fontWeight: FontWeight.bold)),
                          if (p.trackStock)
                            Text(app.number(p.stock),
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 11, color: p.isLow ? Colors.orange.shade800 : cs.outline)),
                        ]),
                      ),
                    ),
                  );
                },
              ),
      ),
    ]);

    return Scaffold(
      appBar: BlueBar(
        title: Text(tr('counter_sale')),
        actions: [
          IconButton(tooltip: tr('add_line'), icon: const Icon(Icons.playlist_add_rounded), onPressed: _addLine),
        ],
      ),
      body: wide
          ? Row(children: [
              Expanded(flex: 3, child: grid),
              const VerticalDivider(width: 1),
              Expanded(flex: 2, child: CartPanel(cart: cart, onCheckout: _checkout)),
            ])
          : grid,
      bottomNavigationBar: wide
          ? null
          : ListenableBuilder(
              listenable: cart,
              builder: (context, _) => SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: FilledButton(
                    onPressed: cart.lines.isEmpty ? null : _checkout,
                    style: FilledButton.styleFrom(padding: const EdgeInsets.all(14)),
                    child: Row(children: [
                      Badge(
                        label: Text(app.number(cart.count)),
                        isLabelVisible: cart.lines.isNotEmpty,
                        child: const Icon(Icons.point_of_sale_rounded),
                      ),
                      const SizedBox(width: 16),
                      Expanded(child: Text(tr('checkout'))),
                      Text(app.money(cart.total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ]),
                  ),
                ),
              ),
            ),
    );
  }
}

/// The customer and car of the counter sale, with search and quick add.
class _CustomerBar extends StatelessWidget {
  const _CustomerBar({required this.cart});
  final Cart cart;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) {
        final c = cart.customer;
        final v = cart.vehicle;
        return Card(
          margin: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(children: [
            Expanded(
              child: ListTile(
                dense: true,
                leading: Icon(c == null ? Icons.person_search_rounded : Icons.person_rounded),
                title: Text(c?.name ?? tr('walk_in'), maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: c == null
                    ? null
                    : Text([
                        if (c.balance > 0.004) '${tr('balance_due')}: ${app.money(c.balance)}',
                        if (c.credit > 0.004) tr('wallet_left').replaceAll('{amount}', app.money(c.credit)),
                      ].join('  ·  ')),
                onTap: () async {
                  final p = await pickClient(context, allowNone: true);
                  if (p != null) cart.setCustomer(p.id == null ? null : p);
                },
              ),
            ),
            Expanded(
              child: ListTile(
                dense: true,
                leading: v == null ? const Icon(Icons.directions_car_filled_rounded) : PlateChip(v.plate),
                title: Text(v == null ? tr('no_vehicle') : v.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () async {
                  final x = await pickVehicle(context, owner: cart.customer);
                  if (x == null) return;
                  cart.setVehicle(x);
                  if (cart.customer == null && x.partyId != null) cart.setCustomer(await Db.party(x.partyId!));
                },
              ),
            ),
          ]),
        );
      },
    );
  }
}

/// The invoice's lines with quantity steppers; used inline on tablets and in checkout.
class CartPanel extends StatelessWidget {
  const CartPanel({super.key, required this.cart, this.onCheckout});
  final Cart cart;
  final VoidCallback? onCheckout;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) {
        if (cart.lines.isEmpty) {
          return Center(
              child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.point_of_sale_outlined, size: 56, color: Theme.of(context).colorScheme.outline),
              const SizedBox(height: 8),
              Text(tr('cart_empty'),
                  textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.outline)),
            ]),
          ));
        }
        return Column(children: [
          Expanded(
            child: ListView.separated(
              itemCount: cart.lines.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) => _LineTile(cart: cart, line: cart.lines[i]),
            ),
          ),
          if (onCheckout != null)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: FilledButton(
                  onPressed: onCheckout,
                  style: FilledButton.styleFrom(padding: const EdgeInsets.all(14)),
                  child: Row(children: [
                    Expanded(child: Text(tr('checkout'))),
                    Text(app.money(cart.total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ]),
                ),
              ),
            ),
        ]);
      },
    );
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({required this.cart, required this.line});
  final Cart cart;
  final CartLine line;

  Future<void> _edit(BuildContext context) async {
    final price = TextEditingController(text: app.number(line.price));
    final note = TextEditingController(text: line.note ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(line.name),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          NumField(controller: price, label: tr('unit_price')),
          const SizedBox(height: 12),
          TextField(controller: note, autofocus: true, decoration: InputDecoration(labelText: tr('part_no_or_note'))),
          if (app.multiStaff)
            StatefulBuilder(
              builder: (ctx, setD) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.engineering_rounded),
                title: Text(tr('done_by')),
                subtitle: Text(line.staff?.name ?? tr('no_staff')),
                onTap: () async {
                  final s = await pickStaff(ctx, technicians: true);
                  if (s != null) setD(() => line.staff = s.id == null ? null : s);
                },
              ),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('ok'))),
        ],
      ),
    );
    if (ok != true) return;
    line
      ..price = (parseNum(price.text) ?? line.price).clamp(0, double.infinity).toDouble()
      ..note = note.text.trim().isEmpty ? null : note.text.trim();
    cart.changed();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      leading: Icon(kindIcons[line.kind] ?? Icons.add_box_outlined, color: cs.primary),
      title: Text(line.name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text([
        '${app.money(line.price)} × ${app.number(line.qty)} = ${app.money(line.total)}',
        if (line.note != null) line.note!,
        if (line.warrantyMonths > 0 || line.warrantyKm > 0) '${tr('warranty')} ${warrantyText(line.warrantyMonths, line.warrantyKm)}',
        if (app.multiStaff && line.staff != null) line.staff!.name,
      ].join('  ·  ')),
      onTap: () => _edit(context),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
            icon: Icon(Icons.remove_circle_outline_rounded, color: cs.primary),
            onPressed: () => cart.setQty(line, line.qty - 1)),
        Text(app.number(line.qty), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        IconButton(
            icon: Icon(Icons.add_circle_outline_rounded, color: cs.primary),
            onPressed: () => cart.setQty(line, line.qty + 1)),
      ]),
    );
  }
}

/// Payment for the invoice: discount, how it is paid, and the totals.
/// From a job card ([Cart.job]), it returns to the job card once saved;
/// a counter sale opens the new invoice.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.cart});
  final Cart cart;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  Cart get cart => widget.cart;
  final _discount = TextEditingController();
  final _paid = TextEditingController();
  final _note = TextEditingController();
  late final _km = TextEditingController(text: numText(cart.mileage));

  /// cash, card or transfer: paid now; credit: pay later; wallet: prepaid credit.
  String _method = 'cash';
  bool _saving = false;
  bool _pct = false;

  bool get _fromJob => cart.job != null;

  void _applyDiscount() {
    final v = parseNum(_discount.text) ?? 0;
    final amount = _pct ? cart.itemsTotal * v / 100 : v;
    if (amount > cart.itemsTotal * app.maxDiscountPct / 100 + 0.004) {
      toast(context, '${tr('max_discount')}: ${app.number(app.maxDiscountPct)}%');
    }
    cart.discountValue = v;
    cart.discountPct = _pct;
    cart.changed();
  }

  @override
  void initState() {
    super.initState();
    _discount.text = numText(cart.discountValue);
    _pct = cart.discountPct;
    // A customer with prepaid credit pays from it by default.
    if ((cart.customer?.credit ?? 0) > 0.004) _method = 'wallet';
  }

  double get _paidValue {
    if (_method == 'credit') return parseNum(_paid.text) ?? 0;
    if (_method == 'wallet') {
      final credit = cart.customer?.credit ?? 0;
      return credit < cart.total ? credit : cart.total;
    }
    return parseNum(_paid.text) ?? cart.total;
  }

  Future<void> _pickCustomer() async {
    final p = await pickClient(context, allowNone: !_fromJob);
    if (p == null) return;
    cart.setCustomer(p.id == null ? null : p);
    _discount.text = numText(cart.discountValue);
    _pct = cart.discountPct;
    if (_method == 'wallet' && (cart.customer?.credit ?? 0) <= 0.004) _method = 'cash';
    setState(() {});
  }

  Future<void> _finish() async {
    if (cart.lines.isEmpty || _saving) return;
    if (_method == 'credit' && cart.customer == null && _paidValue < cart.total - 0.004) {
      toast(context, tr('credit_needs_customer'));
      return;
    }
    if (!app.allowNegativeStock) {
      for (final l in cart.lines) {
        if (l.stock != null && l.qty > l.stock!) {
          toast(context, '${tr('stock_short')} ${l.name}');
          return;
        }
      }
    }
    setState(() => _saving = true);
    final total = cart.total;
    final paid = _paidValue;
    final sale = Sale(
      date: DateTime.now(),
      partyId: cart.customer?.id,
      subtotal: cart.subtotal,
      discount: cart.discount,
      service: cart.service,
      tax: cart.tax,
      total: total,
      // Change given back is not money received.
      paid: paid > total ? total : r2(paid),
      method: _method,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      items: cart.items(),
      staffId: cart.staff?.id,
      jobId: cart.job?.id,
      vehicleId: cart.job?.vehicleId ?? cart.vehicle?.id,
      mileage: (parseNum(_km.text) ?? 0).round(),
    );
    final int id;
    try {
      id = await Db.saveSale(sale);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        toast(context, '$e');
      }
      return;
    }
    // Saudi Phase 2: sign now so the receipt carries the signed QR code.
    Sale? saved;
    if (app.zatcaPhase2) {
      try {
        saved = await Db.sale(id);
        if (saved != null) await Zatca.sign(saved);
      } catch (e) {
        if (mounted) toast(context, 'ZATCA: $e');
      }
    }
    if (!mounted) return;
    final change = paid > total && _method != 'credit' && _method != 'wallet' ? paid - total : 0.0;
    if (_fromJob) {
      // Back to the job card, which shows the invoice.
      saved ??= await Db.sale(id);
      if (saved != null && app.autoPrint) {
        try {
          await printReceipt(saved, direct: true);
        } catch (e) {
          if (mounted) toast(context, '${tr('print_failed')}: $e');
        }
      }
      if (!mounted) return;
      toast(context, change > 0.004 ? '${tr('invoice_saved')}  ·  ${tr('change')}: ${app.money(change)}' : tr('invoice_saved'));
      Navigator.pop(context, true);
      return;
    }
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => InvoiceScreen(id: id, change: change, justSold: true)),
      result: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: BlueBar(
        title: Text(_fromJob ? '${tr('make_invoice')} · #${cart.job!.ticket}' : tr('checkout')),
        actions: [
          if (!_fromJob)
            IconButton(
              tooltip: tr('clear_cart'),
              icon: const Icon(Icons.remove_shopping_cart_rounded),
              onPressed: () async {
                if (await confirm(context, tr('clear_cart'))) {
                  cart.clear();
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: cart,
        builder: (context, _) {
          final wallet = cart.customer?.credit ?? 0;
          final change = _paidValue - cart.total;
          return ListView(padding: const EdgeInsets.all(12), children: [
            Card(
              child: SizedBox(height: (cart.lines.length * 64.0 + 16).clamp(120, 340).toDouble(), child: CartPanel(cart: cart)),
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.person_rounded),
                  title: Text(cart.customer?.name ?? tr('walk_in')),
                  subtitle: cart.customer == null ? null : Text(clientLine(cart.customer!)),
                  trailing: _fromJob ? null : const Icon(Icons.chevron_right_rounded),
                  onTap: _fromJob ? null : _pickCustomer,
                ),
                if (cart.job != null || cart.vehicle != null)
                  ListTile(
                    leading: PlateChip(cart.job?.plate ?? cart.vehicle?.plate ?? ''),
                    title: Text(cart.job?.vehicleTitle ?? cart.vehicle?.title ?? ''),
                    trailing: SizedBox(
                      width: 140,
                      child: NumField(controller: _km, label: '${tr('mileage')} (${tr('km')})'),
                    ),
                  ),
              ]),
            ),
            gap,
            Row(children: [
              Expanded(
                child: NumField(
                  controller: _discount,
                  label: '${tr('discount')}${_pct ? ' %' : ''}',
                  onChanged: (_) => _applyDiscount(),
                ),
              ),
              const SizedBox(width: 8),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(app.currency)),
                  const ButtonSegment(value: true, label: Text('%')),
                ],
                selected: {_pct},
                showSelectedIcon: false,
                onSelectionChanged: (s) {
                  setState(() => _pct = s.first);
                  _applyDiscount();
                },
              ),
            ]),
            gap,
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<String>(
                segments: [
                  for (final m in ['cash', 'card', 'transfer']) ButtonSegment(value: m, label: Text(tr(m))),
                  ButtonSegment(value: 'credit', icon: const Icon(Icons.schedule_rounded), label: Text(tr('credit'))),
                  if (wallet > 0.004)
                    ButtonSegment(value: 'wallet', icon: const Icon(Icons.account_balance_wallet_rounded), label: Text(tr('wallet'))),
                ],
                selected: {_method},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() {
                  _method = s.first;
                  _paid.text = '';
                }),
              ),
            ),
            if (_method == 'wallet')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(tr('wallet_left').replaceAll('{amount}', app.money(wallet)), textAlign: TextAlign.center),
              ),
            if (_method != 'wallet') ...[
              gap,
              NumField(
                controller: _paid,
                label: '${tr('paid')}${_method == 'credit' ? '' : ' (${app.money(cart.total)})'}',
                onChanged: (_) => setState(() {}),
              ),
            ],
            gap,
            TextField(controller: _note, decoration: InputDecoration(labelText: tr('note'))),
            gap,
            Card(
              color: cs.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  KV(tr('subtotal'), app.money(cart.itemsTotal)),
                  if (cart.discount > 0) KV(tr('discount'), '- ${app.money(cart.discount)}'),
                  if (cart.service > 0) KV('${tr('service')} ${app.number(cart.servicePct)}%', app.money(cart.service)),
                  if (app.taxMode != TaxMode.none) KV('${tr('tax')} ${app.number(app.taxRate)}%', app.money(cart.tax)),
                  const Divider(),
                  KV(tr('total'), app.money(cart.total), bold: true),
                  if (change > 0.004 && _method != 'credit')
                    KV(tr('change'), app.money(change), bold: true, color: Colors.green.shade800),
                  if (change < -0.004) KV(tr('due'), app.money(-change), bold: true, color: cs.error),
                ]),
              ),
            ),
            gap,
            FilledButton.icon(
              onPressed: cart.lines.isEmpty || _saving ? null : _finish,
              style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: Text(tr('save_invoice'), style: const TextStyle(fontSize: 18)),
            ),
          ]);
        },
      ),
    );
  }
}
