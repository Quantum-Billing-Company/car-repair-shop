import 'dart:convert';

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;
int _i(Object? v) => (v as num?)?.toInt() ?? 0;
DateTime? _dt(Object? v) => v == null || (v as String).isEmpty ? null : DateTime.tryParse(v);
String? _s(String? v) => (v ?? '').trim().isEmpty ? null : v!.trim();

/// What a line on the price list or a job card is: a spare part (kept in
/// stock), labour (a job the workshop does, priced by the job or by the
/// hour) or another charge (towing, sublet work, a disposal fee).
const itemKinds = ['part', 'labour', 'other'];

/// An item on the price list: a part with its part number, brand and stock,
/// a labour operation with its standard hours, or another charge. Each can
/// carry a warranty in months and kilometres, printed on the invoice.
class Product {
  int? id;
  String name;

  /// The part number or the shop's own code; also the barcode.
  String? barcode;
  String? category;

  /// part, labour or other.
  String kind;
  String? brand;
  double price;
  double cost;
  double stock;
  String? unit;
  double lowStock;
  bool trackStock;

  /// Standard (book) time of a labour operation, in hours (0 = priced by the job).
  double hours;

  /// Warranty given on this part or job (0 = none).
  int warrantyMonths;
  int warrantyKm;

  Product({
    this.id,
    required this.name,
    this.barcode,
    this.category,
    this.kind = 'part',
    this.brand,
    this.price = 0,
    this.cost = 0,
    this.stock = 0,
    this.unit,
    this.lowStock = 0,
    this.trackStock = false,
    this.hours = 0,
    this.warrantyMonths = 0,
    this.warrantyKm = 0,
  });

  bool get isLow => trackStock && stock <= lowStock;
  bool get isPart => kind == 'part';
  bool get isLabour => kind == 'labour';

  factory Product.fromMap(Map<String, Object?> m) => Product(
        id: m['id'] as int?,
        name: m['name'] as String,
        barcode: m['barcode'] as String?,
        category: m['category'] as String?,
        kind: (m['kind'] as String?) ?? 'part',
        brand: m['brand'] as String?,
        price: _d(m['price']),
        cost: _d(m['cost']),
        stock: _d(m['stock']),
        unit: m['unit'] as String?,
        lowStock: _d(m['low_stock']),
        trackStock: (m['track_stock'] as int? ?? 0) == 1,
        hours: _d(m['hours']),
        warrantyMonths: _i(m['warranty_months']),
        warrantyKm: _i(m['warranty_km']),
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'barcode': (barcode ?? '').isEmpty ? null : barcode,
        'category': (category ?? '').isEmpty ? null : category,
        'kind': kind,
        'brand': _s(brand),
        'price': price,
        'cost': cost,
        'stock': stock,
        'unit': unit,
        'low_stock': lowStock,
        'track_stock': trackStock ? 1 : 0,
        'hours': hours,
        'warranty_months': warrantyMonths,
        'warranty_km': warrantyKm,
      };
}

/// A customer (kind 'C') or a supplier ('S').
class Party {
  int? id;
  String kind;
  String name;
  String? phone;
  String? email;

  /// Where to collect and return the car.
  String? address;

  /// Notes, e.g. "call before any extra work".
  String? note;

  /// Positive: the customer owes the shop (we owe a supplier). Negative:
  /// prepaid credit the customer can spend on invoices.
  double balance;

  /// Customer number, given automatically.
  String? code;

  /// Commercial registration and VAT numbers, for a business customer
  /// (a fleet, a rental company, a delivery firm).
  String? crNo;
  String? vatNo;

  /// Who to deal with at a business.
  String? contact;

  /// A standing discount on every invoice, in percent (0 = none).
  double discountPct;

  Party({
    this.id,
    required this.kind,
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.note,
    this.balance = 0,
    this.code,
    this.crNo,
    this.vatNo,
    this.contact,
    this.discountPct = 0,
  });

  bool get isClient => kind == 'C';
  bool get isBusiness => (crNo ?? '').isNotEmpty || (vatNo ?? '').isNotEmpty;

  /// Prepaid money the customer can spend on invoices.
  double get credit => balance < 0 ? -balance : 0;

  factory Party.fromMap(Map<String, Object?> m) => Party(
        id: m['id'] as int?,
        kind: m['kind'] as String,
        name: m['name'] as String,
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        address: m['address'] as String?,
        note: m['note'] as String?,
        balance: _d(m['balance']),
        code: m['code'] as String?,
        crNo: m['cr_no'] as String?,
        vatNo: m['vat_no'] as String?,
        contact: m['contact'] as String?,
        discountPct: _d(m['discount_pct']),
      );

  Map<String, Object?> toMap() => {
        'kind': kind,
        'name': name,
        'phone': phone,
        'email': email,
        'address': address,
        'note': note,
        'balance': balance,
        'code': _s(code),
        'cr_no': _s(crNo),
        'vat_no': _s(vatNo),
        'contact': _s(contact),
        'discount_pct': discountPct,
      };
}

/// A customer's car: its plate, VIN, make and model, and the mileage last
/// seen, with when its next service is due.
class Vehicle {
  int? id;
  int? partyId;
  String? partyName;
  String? partyPhone;

  /// The number plate as written on the car, e.g. "ABC 1234" or "أ ب ج 1234".
  String plate;
  String? vin;
  String? make;
  String? model;
  int? year;
  String? color;
  String? engine;

  /// petrol, diesel, hybrid, electric or gas.
  String? fuel;

  /// The odometer when the car was last in, in km.
  int mileage;

  /// When the next service is due, by km and by date.
  int? nextServiceKm;
  DateTime? nextServiceDate;
  String? note;

  Vehicle({
    this.id,
    this.partyId,
    this.partyName,
    this.partyPhone,
    required this.plate,
    this.vin,
    this.make,
    this.model,
    this.year,
    this.color,
    this.engine,
    this.fuel,
    this.mileage = 0,
    this.nextServiceKm,
    this.nextServiceDate,
    this.note,
  });

  static const fuels = ['petrol', 'diesel', 'hybrid', 'electric', 'gas'];

  /// "Toyota Camry 2019".
  String get title => [make, model, if (year != null && year! > 0) '$year'].where((x) => (x ?? '').isNotEmpty).join(' ');

  /// "ABC 1234 · Toyota Camry 2019".
  String get label => [plate, title].where((x) => x.isNotEmpty).join(' · ');

  /// The next service is due now, by date or by [km] on the odometer.
  bool serviceDue([DateTime? now, int? km]) =>
      (nextServiceDate != null && !nextServiceDate!.isAfter(now ?? DateTime.now())) ||
      (nextServiceKm != null && nextServiceKm! > 0 && (km ?? mileage) >= nextServiceKm!);

  /// Plates are compared without spaces, dashes or case.
  static String plateKey(String p) => p.toUpperCase().replaceAll(RegExp(r'[\s\-_.]'), '');

  factory Vehicle.fromMap(Map<String, Object?> m) => Vehicle(
        id: m['id'] as int?,
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        partyPhone: m['party_phone'] as String?,
        plate: (m['plate'] as String?) ?? '',
        vin: m['vin'] as String?,
        make: m['make'] as String?,
        model: m['model'] as String?,
        year: m['year'] as int?,
        color: m['color'] as String?,
        engine: m['engine'] as String?,
        fuel: m['fuel'] as String?,
        mileage: _i(m['mileage']),
        nextServiceKm: m['next_km'] as int?,
        nextServiceDate: _dt(m['next_date']),
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'party_id': partyId,
        'plate': plate.trim(),
        'plate_key': plateKey(plate),
        'vin': _s(vin)?.toUpperCase(),
        'make': _s(make),
        'model': _s(model),
        'year': year,
        'color': _s(color),
        'engine': _s(engine),
        'fuel': _s(fuel),
        'mileage': mileage,
        'next_km': nextServiceKm,
        'next_date': nextServiceDate?.toIso8601String(),
        'note': _s(note),
      };
}

/// One line of an invoice: a part, labour or another charge.
class SaleItem {
  int? productId;
  String name;
  double qty;
  double price;
  double cost;

  /// part, labour or other; null for a line typed in.
  String? kind;

  /// The part number, or a note such as "front left".
  String? note;

  /// Who did the work (optional), the staff member's commission rate at the
  /// time of the sale, and their name for display.
  int? staffId;
  double commissionPct;
  String? staffName;

  /// Warranty on this line (0 = none).
  int warrantyMonths;
  int warrantyKm;

  SaleItem({
    this.productId,
    required this.name,
    required this.qty,
    required this.price,
    required this.cost,
    this.kind,
    this.note,
    this.staffId,
    this.commissionPct = 0,
    this.staffName,
    this.warrantyMonths = 0,
    this.warrantyKm = 0,
  });

  double get total => qty * price;
  bool get hasWarranty => warrantyMonths > 0 || warrantyKm > 0;

  factory SaleItem.fromMap(Map<String, Object?> m) => SaleItem(
        productId: m['product_id'] as int?,
        name: m['name'] as String,
        qty: _d(m['qty']),
        price: _d(m['price']),
        cost: _d(m['cost']),
        kind: m['kind'] as String?,
        note: m['note'] as String?,
        staffId: m['staff_id'] as int?,
        commissionPct: _d(m['commission_pct']),
        staffName: m['staff_name'] as String?,
        warrantyMonths: _i(m['warranty_months']),
        warrantyKm: _i(m['warranty_km']),
      );

  Map<String, Object?> toMap() => {
        'product_id': productId,
        'name': name,
        'qty': qty,
        'price': price,
        'cost': cost,
        'kind': kind,
        'note': _s(note),
        'staff_id': staffId,
        'commission_pct': commissionPct,
        'warranty_months': warrantyMonths,
        'warranty_km': warrantyKm,
      };
}

/// An invoice: the bill for a job card, or a counter sale of parts. Once
/// saved it is not changed (a Saudi Phase 2 invoice is signed); it is
/// cancelled with a credit note instead.
class Sale {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  String? partyPhone;
  double subtotal;
  double discount;
  double service;
  double tax;
  double total;
  double paid;

  /// cash, card, transfer, credit (pay later) or wallet (prepaid credit).
  String method;
  String? note;
  bool voided;
  List<SaleItem> items;

  /// The staff member who made the invoice.
  int? staffId;
  String? staffName;

  /// The job card it bills and the car, with its plate and the odometer.
  int? jobId;
  int? vehicleId;
  String? plate;
  String? vehicleTitle;
  int mileage;

  Sale({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    this.partyPhone,
    required this.subtotal,
    this.discount = 0,
    this.service = 0,
    this.tax = 0,
    required this.total,
    required this.paid,
    this.method = 'cash',
    this.note,
    this.voided = false,
    this.items = const [],
    this.staffId,
    this.staffName,
    this.jobId,
    this.vehicleId,
    this.plate,
    this.vehicleTitle,
    this.mileage = 0,
  });

  /// What the customer still owes on this invoice.
  double get due => total - paid;

  /// The invoice number as printed.
  String get ticket => ticketOf(id);

  factory Sale.fromMap(Map<String, Object?> m, List<SaleItem> items) => Sale(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        partyPhone: m['party_phone'] as String?,
        subtotal: _d(m['subtotal']),
        discount: _d(m['discount']),
        service: _d(m['service']),
        tax: _d(m['tax']),
        total: _d(m['total']),
        paid: _d(m['paid']),
        method: (m['method'] as String?) ?? 'cash',
        note: m['note'] as String?,
        voided: (m['voided'] as int? ?? 0) == 1,
        items: items,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        jobId: m['job_id'] as int?,
        vehicleId: m['vehicle_id'] as int?,
        plate: m['plate'] as String?,
        vehicleTitle: _vehicleTitle(m),
        mileage: _i(m['mileage']),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'party_id': partyId,
        'subtotal': subtotal,
        'discount': discount,
        'service': service,
        'tax': tax,
        'total': total,
        'paid': paid,
        'method': method,
        'note': note,
        'staff_id': staffId,
        'job_id': jobId,
        'vehicle_id': vehicleId,
        'mileage': mileage,
      };
}

String? _vehicleTitle(Map<String, Object?> m) {
  final t = [m['make'], m['model'], if (_i(m['year']) > 0) '${m['year']}']
      .whereType<String>()
      .where((x) => x.isNotEmpty)
      .join(' ');
  return t.isEmpty ? null : t;
}

/// A job card or invoice number as printed: five digits, e.g. 00042.
String ticketOf(int? id) => '${id ?? 0}'.padLeft(5, '0');

/// The points checked when a car comes in, in the usual order.
const inspectionPoints = [
  'engine_oil',
  'coolant',
  'brake_fluid',
  'battery',
  'brakes_front',
  'brakes_rear',
  'tyres',
  'suspension',
  'steering',
  'lights',
  'wipers',
  'ac',
  'belts',
  'leaks',
  'exhaust',
  'body',
];

/// How an inspection point was found: ok, soon (needs attention soon) or now (urgent).
const inspectionStates = ['ok', 'soon', 'now'];

/// One line of a job card: a part, labour or another charge, with the
/// mechanic who did it and whether the customer approved it.
class JobItem {
  int? id;
  int? productId;
  String name;

  /// part, labour or other.
  String kind;
  double qty;
  double price;
  double cost;

  /// Part number, or "front left" and the like.
  String? note;
  int? staffId;
  String? staffName;
  double commissionPct;
  int warrantyMonths;
  int warrantyKm;

  /// Approved by the customer: only approved lines are done and invoiced.
  bool approved;

  JobItem({
    this.id,
    this.productId,
    required this.name,
    this.kind = 'part',
    this.qty = 1,
    this.price = 0,
    this.cost = 0,
    this.note,
    this.staffId,
    this.staffName,
    this.commissionPct = 0,
    this.warrantyMonths = 0,
    this.warrantyKm = 0,
    this.approved = true,
  });

  double get total => qty * price;

  /// A copy, e.g. to edit without changing the original until saved.
  JobItem copy() => JobItem.fromMap({...toMap(), 'id': id, 'staff_name': staffName});

  SaleItem toSaleItem() => SaleItem(
        productId: productId,
        name: name,
        qty: qty,
        price: price,
        cost: cost,
        kind: kind,
        note: note,
        staffId: staffId,
        commissionPct: commissionPct,
        staffName: staffName,
        warrantyMonths: warrantyMonths,
        warrantyKm: warrantyKm,
      );

  factory JobItem.fromMap(Map<String, Object?> m) => JobItem(
        id: m['id'] as int?,
        productId: m['product_id'] as int?,
        name: m['name'] as String,
        kind: (m['kind'] as String?) ?? 'part',
        qty: _d(m['qty']),
        price: _d(m['price']),
        cost: _d(m['cost']),
        note: m['note'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        commissionPct: _d(m['commission_pct']),
        warrantyMonths: _i(m['warranty_months']),
        warrantyKm: _i(m['warranty_km']),
        approved: (m['approved'] as int? ?? 1) == 1,
      );

  Map<String, Object?> toMap() => {
        'product_id': productId,
        'name': name,
        'kind': kind,
        'qty': qty,
        'price': price,
        'cost': cost,
        'note': _s(note),
        'staff_id': staffId,
        'commission_pct': commissionPct,
        'warranty_months': warrantyMonths,
        'warranty_km': warrantyKm,
        'approved': approved ? 1 : 0,
      };
}

/// A job card (work order): a car in the workshop, from check-in through
/// inspection, diagnosis, the customer's approval of the estimate, the
/// repair and the road test, to the invoice and the hand-over.
class Job {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  String? partyPhone;
  int? vehicleId;
  String? plate;
  String? vehicleTitle;

  /// The odometer at check-in, in km.
  int mileage;

  /// Fuel in the tank at check-in, in eighths (0..8).
  int fuel;

  /// What the customer says is wrong, and what the workshop found.
  String? complaint;
  String? diagnosis;

  /// Inspection at check-in: point -> ok / soon / now.
  Map<String, String> inspection;

  /// Dents, scratches and things left in the car, noted at check-in.
  String? bodyNotes;

  /// received, diagnosis, approval, repair, parts, ready or delivered.
  String status;

  /// The bay or lift the car is on, e.g. "Lift 2".
  String? bay;

  /// The service advisor who opened the card, and the lead mechanic.
  int? staffId;
  String? staffName;
  int? mechanicId;
  String? mechanicName;

  DateTime? promisedAt;
  DateTime? approvedAt;
  DateTime? readyAt;
  DateTime? deliveredAt;

  /// Done first.
  bool urgent;

  /// A comeback under warranty of an earlier job card: billed at no charge.
  int? warrantyOf;

  /// The invoice made from it.
  int? saleId;
  bool voided;
  String? note;

  /// When the next service is due, set at hand-over.
  int? nextServiceKm;
  DateTime? nextServiceDate;

  List<JobItem> items;

  Job({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    this.partyPhone,
    this.vehicleId,
    this.plate,
    this.vehicleTitle,
    this.mileage = 0,
    this.fuel = 4,
    this.complaint,
    this.diagnosis,
    Map<String, String>? inspection,
    this.bodyNotes,
    this.status = 'received',
    this.bay,
    this.staffId,
    this.staffName,
    this.mechanicId,
    this.mechanicName,
    this.promisedAt,
    this.approvedAt,
    this.readyAt,
    this.deliveredAt,
    this.urgent = false,
    this.warrantyOf,
    this.saleId,
    this.voided = false,
    this.note,
    this.nextServiceKm,
    this.nextServiceDate,
    List<JobItem>? items,
  })  : inspection = inspection ?? {},
        items = items ?? [];

  /// The steps of a job card, in order. "parts" (waiting for parts) sits
  /// beside "repair" and is not a step of its own on the progress bar.
  static const statuses = ['received', 'diagnosis', 'approval', 'repair', 'parts', 'ready', 'delivered'];

  /// The steps shown on the progress bar.
  static const steps = ['received', 'diagnosis', 'approval', 'repair', 'ready', 'delivered'];

  /// In the workshop.
  bool get open => !voided && status != 'delivered';

  /// Still being worked on (not ready yet).
  bool get inWork => open && status != 'ready';

  bool isLate([DateTime? now]) => inWork && promisedAt != null && promisedAt!.isBefore(now ?? DateTime.now());

  bool get invoiced => saleId != null;
  bool get warranty => warrantyOf != null;

  /// Lines the customer approved: done and billed.
  List<JobItem> get approvedItems => [for (final i in items) if (i.approved) i];

  /// The estimate: every line, approved or not.
  double get estimate => items.fold(0.0, (a, i) => a + i.total);

  /// What is billed: approved lines only.
  double get approvedTotal => approvedItems.fold(0.0, (a, i) => a + i.total);

  double get partsTotal => approvedItems.where((i) => i.kind == 'part').fold(0.0, (a, i) => a + i.total);
  double get labourTotal => approvedItems.where((i) => i.kind == 'labour').fold(0.0, (a, i) => a + i.total);

  /// Lines still waiting for the customer's yes.
  bool get hasDeclined => items.any((i) => !i.approved);

  /// Points found needing work now or soon.
  List<String> get findings => [for (final p in inspectionPoints) if ((inspection[p] ?? 'ok') != 'ok') p];

  /// The next step on the board, or null when there is none.
  String? get nextStatus => switch (open ? status : '') {
        'received' => 'diagnosis',
        'diagnosis' => 'approval',
        'approval' => 'repair',
        'parts' => 'repair',
        'repair' => 'ready',
        'ready' => 'delivered',
        _ => null,
      };

  String get ticket => ticketOf(id);

  static Map<String, String> decodeInspection(String? s) {
    if (s == null || s.isEmpty) return {};
    try {
      return (jsonDecode(s) as Map).map((k, v) => MapEntry('$k', '$v'));
    } catch (_) {
      return {};
    }
  }

  factory Job.fromMap(Map<String, Object?> m, [List<JobItem>? items]) => Job(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        partyPhone: m['party_phone'] as String?,
        vehicleId: m['vehicle_id'] as int?,
        plate: m['plate'] as String?,
        vehicleTitle: _vehicleTitle(m),
        mileage: _i(m['mileage']),
        fuel: (m['fuel'] as int?) ?? 4,
        complaint: m['complaint'] as String?,
        diagnosis: m['diagnosis'] as String?,
        inspection: decodeInspection(m['inspection'] as String?),
        bodyNotes: m['body_notes'] as String?,
        status: (m['status'] as String?) ?? 'received',
        bay: m['bay'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        mechanicId: m['mechanic_id'] as int?,
        mechanicName: m['mechanic_name'] as String?,
        promisedAt: _dt(m['promised_at']),
        approvedAt: _dt(m['approved_at']),
        readyAt: _dt(m['ready_at']),
        deliveredAt: _dt(m['delivered_at']),
        urgent: (m['urgent'] as int? ?? 0) == 1,
        warrantyOf: m['warranty_of'] as int?,
        saleId: m['sale_id'] as int?,
        voided: (m['voided'] as int? ?? 0) == 1,
        note: m['note'] as String?,
        nextServiceKm: m['next_km'] as int?,
        nextServiceDate: _dt(m['next_date']),
        items: items,
      );

  Map<String, Object?> toMap() => {
        'date': date.toIso8601String(),
        'party_id': partyId,
        'vehicle_id': vehicleId,
        'mileage': mileage,
        'fuel': fuel,
        'complaint': _s(complaint),
        'diagnosis': _s(diagnosis),
        'inspection': inspection.isEmpty ? null : jsonEncode(inspection),
        'body_notes': _s(bodyNotes),
        'status': status,
        'bay': _s(bay),
        'staff_id': staffId,
        'mechanic_id': mechanicId,
        'promised_at': promisedAt?.toIso8601String(),
        'approved_at': approvedAt?.toIso8601String(),
        'ready_at': readyAt?.toIso8601String(),
        'delivered_at': deliveredAt?.toIso8601String(),
        'urgent': urgent ? 1 : 0,
        'warranty_of': warrantyOf,
        'sale_id': saleId,
        'voided': voided ? 1 : 0,
        'note': _s(note),
        'next_km': nextServiceKm,
        'next_date': nextServiceDate?.toIso8601String(),
      };
}

class PurchaseItem {
  int? productId;
  String name;
  double qty;
  double cost;

  PurchaseItem({this.productId, required this.name, required this.qty, required this.cost});

  double get total => qty * cost;

  factory PurchaseItem.fromMap(Map<String, Object?> m) => PurchaseItem(
      productId: m['product_id'] as int?, name: m['name'] as String, qty: _d(m['qty']), cost: _d(m['cost']));

  Map<String, Object?> toMap() => {'product_id': productId, 'name': name, 'qty': qty, 'cost': cost};
}

/// A bill from a supplier: spare parts, oils, filters, tyres.
class Purchase {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  double total;
  double paid;
  String? note;
  List<PurchaseItem> items;

  Purchase({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    required this.total,
    required this.paid,
    this.note,
    this.items = const [],
  });

  factory Purchase.fromMap(Map<String, Object?> m, List<PurchaseItem> items) => Purchase(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        total: _d(m['total']),
        paid: _d(m['paid']),
        note: m['note'] as String?,
        items: items,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'party_id': partyId,
        'total': total,
        'paid': paid,
        'note': note,
      };
}

/// A running cost: rent, electricity, salaries, tools, equipment repairs.
class Expense {
  int? id;
  DateTime date;
  String? category;
  double amount;
  String? note;

  Expense({this.id, required this.date, this.category, required this.amount, this.note});

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        category: m['category'] as String?,
        amount: _d(m['amount']),
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'category': category,
        'amount': amount,
        'note': note,
      };
}

class Report {
  final int count;
  final double sales, tax, discount, collected, cogs, gross, expenses, purchases;
  final double receivable, payable, stockCost, stockValue;
  final List<(String, double, double)> top;
  final List<(String, double)> expenseByCategory;

  const Report({
    required this.count,
    required this.sales,
    required this.tax,
    required this.discount,
    required this.collected,
    required this.cogs,
    required this.gross,
    required this.expenses,
    required this.purchases,
    required this.receivable,
    required this.payable,
    required this.stockCost,
    required this.stockValue,
    required this.top,
    required this.expenseByCategory,
  });

  double get net => gross - expenses;
}

/// A member of the workshop's staff: who opens job cards, repairs cars or
/// drives. Staff may earn a commission on the lines they do.
class Staff {
  int? id;
  String name;
  String? phone;
  double commission;
  bool active;

  /// manager, advisor, mechanic, electrician, body, cashier, driver or other.
  String role;

  /// Monthly salary, shown in the staff report.
  double salary;

  /// Working days (DateTime.monday..sunday) and hours ('HH:mm').
  List<int> days;
  String from;
  String to;

  Staff({
    this.id,
    required this.name,
    this.phone,
    this.commission = 0,
    this.active = true,
    this.role = 'mechanic',
    this.salary = 0,
    List<int>? days,
    this.from = '08:00',
    this.to = '20:00',
  }) : days = days ?? const [1, 2, 3, 4, 6, 7];

  bool get isDriver => role == 'driver';

  /// Repairs cars: a mechanic, an auto electrician or a body and paint technician.
  bool get isTechnician => role == 'mechanic' || role == 'electrician' || role == 'body';

  static const roles = ['manager', 'advisor', 'mechanic', 'electrician', 'body', 'cashier', 'driver', 'other'];

  factory Staff.fromMap(Map<String, Object?> m) => Staff(
        id: m['id'] as int?,
        name: m['name'] as String,
        phone: m['phone'] as String?,
        commission: _d(m['commission']),
        active: (m['active'] as int? ?? 1) == 1,
        role: m['role'] as String? ?? 'mechanic',
        salary: _d(m['salary']),
        days: [
          for (final p in ((m['days'] as String?) ?? '1,2,3,4,6,7').split(','))
            if (int.tryParse(p) != null) int.parse(p)
        ],
        from: m['hours_from'] as String? ?? '08:00',
        to: m['hours_to'] as String? ?? '20:00',
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'phone': phone,
        'commission': commission,
        'active': active ? 1 : 0,
        'role': role,
        'salary': salary,
        'days': days.join(','),
        'hours_from': from,
        'hours_to': to,
      };
}

/// A booking: a car booked in for service at a time, or a car collected
/// from or returned to the customer's address by a driver.
class Appointment {
  int? id;
  DateTime start;
  int minutes;
  int? partyId;
  String name;
  String? phone;
  String? email;

  /// Where to collect or return the car.
  String? address;
  int? staffId;
  String? staffName;

  /// The car, and the job card opened from it (or returned with it).
  int? vehicleId;
  String? plate;
  int? jobId;

  /// booked, confirmed, done, cancelled or no_show.
  String status;

  /// What the car is booked for, e.g. "oil change and brakes".
  String? note;
  bool reminded;

  /// service (the customer brings the car), pickup or delivery.
  String kind;

  Appointment({
    this.id,
    required this.start,
    this.minutes = 60,
    this.partyId,
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.staffId,
    this.staffName,
    this.vehicleId,
    this.plate,
    this.jobId,
    this.status = 'booked',
    this.note,
    this.reminded = false,
    this.kind = 'service',
  });

  DateTime get end => start.add(Duration(minutes: minutes));

  /// Still to happen.
  bool get open => status == 'booked' || status == 'confirmed';

  /// A driver goes out for it.
  bool get trip => kind != 'service';

  static const statuses = ['booked', 'confirmed', 'done', 'cancelled', 'no_show'];
  static const kinds = ['service', 'pickup', 'delivery'];

  factory Appointment.fromMap(Map<String, Object?> m) => Appointment(
        id: m['id'] as int?,
        start: DateTime.parse(m['start'] as String),
        minutes: m['minutes'] as int? ?? 60,
        partyId: m['party_id'] as int?,
        name: m['name'] as String? ?? '',
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        address: m['address'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        vehicleId: m['vehicle_id'] as int?,
        plate: m['plate'] as String?,
        jobId: m['job_id'] as int?,
        status: m['status'] as String? ?? 'booked',
        note: m['note'] as String?,
        reminded: (m['reminded'] as int? ?? 0) == 1,
        kind: m['kind'] as String? ?? 'service',
      );

  Map<String, Object?> toMap() => {
        'start': start.toIso8601String(),
        'minutes': minutes,
        'party_id': partyId,
        'name': name,
        'phone': phone,
        'email': email,
        'address': _s(address),
        'staff_id': staffId,
        'vehicle_id': vehicleId,
        'job_id': jobId,
        'status': status,
        'note': note,
        'reminded': reminded ? 1 : 0,
        'kind': kind,
      };
}

/// One staff member's work in a period: lines, net sales and commission.
class StaffCommission {
  final int staffId;
  final String name;
  final double services, net, commission;
  const StaffCommission(this.staffId, this.name, this.services, this.net, this.commission);
}

/// The counts on the job board and the home screen.
class BoardCounts {
  final int received, approval, repair, ready, late, bookingsToday;
  final double revenueToday;
  const BoardCounts(this.received, this.approval, this.repair, this.ready, this.late, this.bookingsToday, this.revenueToday);

  /// Cars in the workshop.
  int get inShop => received + approval + repair + ready;
}
