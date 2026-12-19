import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../repair.dart';
import '../widgets.dart';
import 'scanner.dart';

/// An icon for an item on the price list, from its kind and name.
IconData productIcon(Product p) {
  final n = '${p.name} ${p.category ?? ''}'.toLowerCase();
  bool has(List<String> w) => w.any(n.contains);
  if (p.kind == 'other') {
    if (has(['tow', 'سطحة', 'ونش'])) return Icons.rv_hookup_rounded;
    if (has(['wash', 'غسيل'])) return Icons.local_car_wash_rounded;
    return Icons.receipt_rounded;
  }
  if (p.isLabour) {
    if (has(['diagnos', 'فحص', 'computer', 'كمبيوتر'])) return Icons.troubleshoot_rounded;
    if (has(['tyre', 'tire', 'wheel', 'إطار', 'كفر', 'زوايا', 'ترصيص'])) return Icons.tire_repair_rounded;
    if (has(['a/c', 'air con', 'مكيف', 'تكييف', 'فريون'])) return Icons.ac_unit_rounded;
    if (has(['battery', 'alternator', 'electric', 'بطارية', 'دينمو', 'كهرباء'])) return Icons.electric_bolt_rounded;
    if (has(['oil', 'زيت'])) return Icons.oil_barrel_rounded;
    return Icons.build_rounded;
  }
  if (has(['oil', 'زيت', 'fluid', 'coolant', 'سائل', 'رديتر'])) return Icons.water_drop_rounded;
  if (has(['tyre', 'tire', 'إطار', 'كفر'])) return Icons.tire_repair_rounded;
  if (has(['battery', 'بطارية'])) return Icons.battery_charging_full_rounded;
  if (has(['filter', 'فلتر'])) return Icons.filter_alt_rounded;
  if (has(['brake', 'فرامل', 'فحمات'])) return Icons.disc_full_rounded;
  return Icons.settings_rounded;
}

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key, this.lowOnly = false});
  final bool lowOnly;

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _q = TextEditingController();
  List<Product> _items = [];
  List<String> _cats = [];
  String? _cat;
  String? _kind;
  late bool _low = widget.lowOnly;

  @override
  void initState() {
    super.initState();
    Db.productsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Db.productsChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final items = await Db.products(q: _q.text.trim(), category: _cat, lowOnly: _low, kind: _kind);
    final cats = await Db.categories();
    if (mounted) {
      setState(() {
        _items = items;
        _cats = cats;
      });
    }
  }

  Future<void> _edit([Product? p]) async {
    final saved = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => ProductForm(product: p ?? Product(name: '', kind: _kind ?? 'part'))));
    if (saved == true) _load();
  }

  Future<void> _scan() async {
    final code = await scanBarcode(context);
    if (code == null || !mounted) return;
    final p = await Db.productByBarcode(code);
    if (!mounted) return;
    if (p != null) {
      _edit(p);
    } else {
      final saved = await Navigator.push<bool>(
          context, MaterialPageRoute(builder: (_) => ProductForm(product: Product(name: '', barcode: code))));
      if (saved == true) _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr(_low ? 'low_stock' : 'products')),
        actions: [
          IconButton(
            tooltip: tr('low_stock'),
            icon: Icon(_low ? Icons.warning_rounded : Icons.warning_amber_rounded),
            onPressed: () {
              setState(() => _low = !_low);
              _load();
            },
          ),
          if (hasCameraScan)
            IconButton(tooltip: tr('scan'), icon: const Icon(Icons.qr_code_scanner_rounded), onPressed: _scan),
        ],
      ),
      floatingActionButton: FloatingActionButton(onPressed: () => _edit(), child: const Icon(Icons.add_rounded)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: TextField(
            controller: _q,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_part')),
            onChanged: (_) => _load(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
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
        if (_cats.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(children: [
              for (final c in [null, ..._cats])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(c ?? tr('all')),
                    selected: _cat == c,
                    onSelected: (_) {
                      setState(() => _cat = c);
                      _load();
                    },
                  ),
                ),
            ]),
          ),
        Expanded(
          child: _items.isEmpty
              ? const Empty(icon: Icons.build_circle_rounded)
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final p = _items[i];
                    return ListTile(
                      onTap: () => _edit(p),
                      leading: CircleAvatar(child: Icon(productIcon(p), size: 20)),
                      title: Text(p.name),
                      subtitle: Text([
                        kindName(p.kind),
                        if ((p.category ?? '').isNotEmpty) p.category!,
                        if ((p.barcode ?? '').isNotEmpty) p.barcode!,
                        if ((p.brand ?? '').isNotEmpty) p.brand!,
                        if (p.isLabour && p.hours > 0) '${app.number(p.hours)} ${tr('hours')}',
                        if (p.warrantyMonths > 0 || p.warrantyKm > 0) '${tr('warranty')} ${warrantyText(p.warrantyMonths, p.warrantyKm)}',
                      ].join(' • ')),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(app.money(p.isLabour ? labourPrice(p) : p.price), style: const TextStyle(fontWeight: FontWeight.bold)),
                          if (p.trackStock)
                            Text('${tr('stock')}: ${app.number(p.stock)} ${p.unit ?? ''}',
                                style: TextStyle(color: p.isLow ? Colors.orange.shade800 : cs.outline, fontSize: 12)),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

const kindIcons = {
  'part': Icons.settings_rounded,
  'labour': Icons.build_rounded,
  'other': Icons.receipt_rounded,
};

class ProductForm extends StatefulWidget {
  const ProductForm({super.key, this.product});
  final Product? product;

  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final _form = GlobalKey<FormState>();
  late final Product p = widget.product ?? Product(name: '');
  late final _name = TextEditingController(text: p.name);
  late final _barcode = TextEditingController(text: p.barcode ?? '');
  late final _brand = TextEditingController(text: p.brand ?? '');
  late final _cat = TextEditingController(text: p.category ?? '');
  late final _price = TextEditingController(text: numText(p.price));
  late final _hours = TextEditingController(text: numText(p.hours));
  late final _cost = TextEditingController(text: numText(p.cost));
  late final _stock = TextEditingController(text: numText(p.stock));
  late final _unit = TextEditingController(text: p.unit ?? '');
  late final _low = TextEditingController(text: numText(p.lowStock));
  late final _wMonths = TextEditingController(text: numText(p.warrantyMonths));
  late final _wKm = TextEditingController(text: numText(p.warrantyKm));
  late String _kind = p.kind;
  late bool _track = p.id == null ? p.kind == 'part' : p.trackStock;
  List<String> _cats = [];

  @override
  void initState() {
    super.initState();
    Db.categories().then((c) => mounted ? setState(() => _cats = c) : null);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final part = _kind == 'part';
    p
      ..name = _name.text.trim()
      ..kind = _kind
      ..barcode = _barcode.text.trim()
      ..brand = part ? _brand.text.trim() : null
      ..category = _cat.text.trim()
      ..price = parseNum(_price.text) ?? 0
      ..hours = _kind == 'labour' ? parseNum(_hours.text) ?? 0 : 0
      ..cost = parseNum(_cost.text) ?? 0
      ..stock = part ? parseNum(_stock.text) ?? 0 : 0
      ..unit = _unit.text.trim()
      ..lowStock = part ? parseNum(_low.text) ?? 0 : 0
      ..trackStock = part && _track
      ..warrantyMonths = (parseNum(_wMonths.text) ?? 0).round()
      ..warrantyKm = (parseNum(_wKm.text) ?? 0).round();
    if (p.barcode!.isNotEmpty) {
      final other = await Db.productByBarcode(p.barcode!);
      if (other != null && other.id != p.id) {
        if (mounted) toast(context, '${tr('barcode')}: ${other.name}');
        return;
      }
    }
    await Db.saveProduct(p);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('confirm_delete'))) return;
    await Db.deleteProduct(p.id!);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12, width: 12);
    final part = _kind == 'part';
    final labour = _kind == 'labour';
    final hours = parseNum(_hours.text) ?? 0;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr(p.id == null ? 'add_product' : 'edit_product')),
        actions: [if (p.id != null) IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete)],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          SegmentedButton<String>(
            segments: [
              for (final k in itemKinds) ButtonSegment(value: k, icon: Icon(kindIcons[k], size: 18), label: Text(kindName(k))),
            ],
            selected: {_kind},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() {
              _kind = v.first;
              if (p.id == null) _track = _kind == 'part';
            }),
          ),
          gap,
          TextFormField(
            controller: _name,
            autofocus: p.id == null,
            decoration: InputDecoration(labelText: tr(labour ? 'labour_name' : 'name')),
            validator: (v) => (v ?? '').trim().isEmpty ? tr('required') : null,
          ),
          gap,
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _barcode,
                decoration: InputDecoration(
                  labelText: tr(part ? 'part_no' : 'barcode'),
                  suffixIcon: !hasCameraScan
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.qr_code_scanner_rounded),
                          onPressed: () async {
                            final c = await scanBarcode(context);
                            if (c != null) _barcode.text = c;
                          },
                        ),
                ),
              ),
            ),
            if (part) ...[
              gap,
              Expanded(child: TextFormField(controller: _brand, decoration: InputDecoration(labelText: tr('brand')))),
            ],
          ]),
          gap,
          Autocomplete<String>(
            initialValue: TextEditingValue(text: _cat.text),
            optionsBuilder: (v) => _cats.where((c) => c.contains(v.text)),
            onSelected: (v) => _cat.text = v,
            fieldViewBuilder: (context, ctl, focus, onSubmit) => TextFormField(
              controller: ctl,
              focusNode: focus,
              decoration: InputDecoration(labelText: tr('category')),
              onChanged: (v) => _cat.text = v,
            ),
          ),
          gap,
          if (labour) ...[
            Row(children: [
              Expanded(
                child: NumField(controller: _hours, label: tr('book_hours'), onChanged: (_) => setState(() {})),
              ),
              gap,
              Expanded(child: NumField(controller: _price, label: tr('fixed_price'))),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                tr('labour_price_hint')
                    .replaceAll('{rate}', app.money(app.labourRate))
                    .replaceAll('{amount}', app.money(r2(hours * app.labourRate))),
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
              ),
            ),
          ] else
            Row(children: [
              Expanded(child: NumField(controller: _price, label: tr('unit_price'), required: true)),
              gap,
              Expanded(child: NumField(controller: _cost, label: tr('cost'))),
            ]),
          gap,
          if (part) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.inventory_2_rounded),
              title: Text(tr('track_stock')),
              value: _track,
              onChanged: (v) => setState(() => _track = v),
            ),
            if (_track) ...[
              Row(children: [
                Expanded(child: NumField(controller: _stock, label: tr('stock'))),
                gap,
                Expanded(child: TextFormField(controller: _unit, decoration: InputDecoration(labelText: tr('unit')))),
              ]),
              gap,
              NumField(controller: _low, label: tr('low_stock_alert')),
              gap,
            ],
          ],
          Text(tr('warranty'), style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: NumField(controller: _wMonths, label: tr('warranty_months'))),
            gap,
            Expanded(child: NumField(controller: _wKm, label: tr('warranty_km'))),
          ]),
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: Text(tr('save'))),
        ]),
      ),
    );
  }
}

/// Chooses an item from the price list: search by name, part number or
/// brand, filter by kind, or scan a part's barcode. Returns null when dismissed.
Future<Product?> pickProduct(BuildContext context, {String? kind}) => showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FractionallySizedBox(heightFactor: 0.9, child: _ProductPicker(kind: kind)),
    );

class _ProductPicker extends StatefulWidget {
  const _ProductPicker({this.kind});
  final String? kind;

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  final _q = TextEditingController();
  late String? _kind = widget.kind;
  List<Product> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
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
      Navigator.pop(context, p);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _q,
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: tr('search_part'),
                suffixIcon: hasCameraScan
                    ? IconButton(
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        onPressed: () async {
                          final c = await scanBarcode(context);
                          if (c != null) _byCode(c);
                        },
                      )
                    : null,
              ),
              onChanged: (_) => _load(),
              // A USB scanner types the part number and presses Enter.
              onSubmitted: _byCode,
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: tr('add_product'),
            icon: const Icon(Icons.add_rounded),
            onPressed: () async {
              final p = Product(name: _q.text.trim(), kind: _kind ?? 'part');
              final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ProductForm(product: p)));
              if (saved == true && p.id != null && context.mounted) Navigator.pop(context, p);
            },
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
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
      Expanded(
        child: _items.isEmpty
            ? const Empty(icon: Icons.build_circle_rounded)
            : ListView.separated(
                itemCount: _items.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final p = _items[i];
                  final out = p.trackStock && p.stock <= 0;
                  return ListTile(
                    leading: CircleAvatar(child: Icon(productIcon(p), size: 20)),
                    title: Text(p.name),
                    subtitle: Text([
                      if ((p.barcode ?? '').isNotEmpty) p.barcode!,
                      if ((p.brand ?? '').isNotEmpty) p.brand!,
                      if (p.isLabour && p.hours > 0) '${app.number(p.hours)} ${tr('hours')}',
                      if (p.trackStock) '${tr('stock')}: ${app.number(p.stock)}',
                    ].join(' • '), style: TextStyle(color: out ? cs.error : null)),
                    trailing: Text(app.money(p.isLabour ? labourPrice(p) : p.price),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () => Navigator.pop(context, p),
                  );
                },
              ),
      ),
    ]);
  }
}
