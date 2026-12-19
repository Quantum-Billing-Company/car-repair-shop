import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:car_repair_manager/app_state.dart';
import 'package:car_repair_manager/db.dart';
import 'package:car_repair_manager/models.dart';
import 'package:car_repair_manager/print_docs.dart';
import 'package:car_repair_manager/repair.dart';
import 'package:car_repair_manager/samples.dart';
import 'package:car_repair_manager/screens/sell.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A car's visit on a real SQLite file: check-in, the estimate and its
/// approval, the invoice from the job card, payment, hand-over, warranty,
/// prepaid credit, the board and cancelling.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Party huda;
  late Vehicle camry;

  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('repair');
    Db.overridePath = '${dir.path}/repair.db';
    await app.load();
    await app.set('lang', 'en');
    await app.set('sound', '0');
    await app.set('labour_rate', '150');
    await addSamplePriceList();
    huda = Party(kind: 'C', name: 'Huda', phone: '0551234567', address: 'Al Malqa');
    await Db.saveParty(huda);
    camry = Vehicle(partyId: huda.id, plate: 'ABC 1234', vin: '4T1BF1FK5CU123456', make: 'Toyota', model: 'Camry', year: 2019, mileage: 80000);
    await Db.saveVehicle(camry);
  });

  Future<Party> customer() async => (await Db.party(huda.id!))!;

  Future<Product> item(String name) async => (await Db.products(q: name)).first;

  /// A car checked in with a complaint and its inspection.
  Future<Job> checkIn({int km = 84500, DateTime? promised, Vehicle? car}) async {
    final v = car ?? camry;
    final j = Job(
      date: DateTime.now(),
      partyId: v.partyId,
      vehicleId: v.id,
      mileage: km,
      complaint: 'Brake noise',
      inspection: {'brakes_front': 'now', 'tyres': 'soon', 'battery': 'ok'},
      promisedAt: promised ?? promisedAt(DateTime.now()),
      bay: 'Lift 2',
    );
    await Db.saveJob(j);
    return (await Db.job(j.id))!;
  }

  test('the sample price list has labour, parts in stock and other charges', () async {
    final all = await Db.products();
    expect(all.where((p) => p.isLabour).length, greaterThan(10));
    final parts = await Db.products(kind: 'part');
    expect(parts.every((p) => p.trackStock && (p.barcode ?? '').isNotEmpty), isTrue);
    expect((await Db.products(kind: 'other')).length, 3);
    expect(await Db.categories(), contains('Brakes'));
    // Labour by book time is priced at the shop's hourly rate.
    final pads = await item('Front brake pads replacement');
    expect(pads.price, 0);
    expect(labourPrice(pads), 150);
    final line = lineFrom(pads);
    expect(line.qty, 1, reason: 'one book hour');
    expect(line.price, 150);
    expect(line.warrantyMonths, 6);
    // Found by part number and brand too.
    expect((await Db.products(q: '04465')).single.name, contains('brake pads'));
    expect((await Db.products(q: 'Bosch')).length, greaterThanOrEqualTo(2));
  });

  test('a car is found by its plate however it is typed', () async {
    expect((await Db.vehicleByPlate('abc-1234'))?.id, camry.id);
    expect((await Db.vehicleByPlate('ABC1234', except: camry.id)), isNull);
    expect((await Db.vehicles(q: 'abc 12')).single.id, camry.id);
    expect((await Db.vehicles(q: '4t1bf1')).single.id, camry.id);
    expect((await Db.vehicles(q: 'Huda')).single.id, camry.id);
    expect((await Db.vehicles(partyId: huda.id)).length, 1);
    final v = (await Db.vehicle(camry.id))!;
    expect(v.title, 'Toyota Camry 2019');
    expect(v.partyName, 'Huda');
  });

  test('a visit: check-in, estimate, approval, invoice, payment and hand-over', () async {
    final pads = await item('Front brake pads (set)');
    final stock = pads.stock;
    var j = await checkIn();
    expect(j.status, 'received');
    expect(j.plate, 'ABC 1234');
    expect(j.vehicleTitle, 'Toyota Camry 2019');
    expect(j.findings, ['brakes_front', 'tyres']);
    expect((await Db.vehicle(camry.id))!.mileage, 84500, reason: 'check-in brings the odometer up');

    // Diagnosis and the estimate.
    await Db.setJobStatus(j.id!, 'diagnosis');
    j = (await Db.job(j.id))!;
    j.diagnosis = 'Front pads worn to 2 mm';
    j.items.addAll([
      lineFrom(pads),
      lineFrom(await item('Front brake pads replacement')),
      lineFrom(await item('Wheel alignment')),
    ]);
    await Db.saveJob(j);
    await Db.setJobStatus(j.id!, 'approval');
    j = (await Db.job(j.id))!;
    expect(j.items.length, 3);
    expect(j.estimate, 260 + 150 + 120);
    expect(j.nextStatus, 'repair');

    // The customer says no to the alignment.
    j.items.last.approved = false;
    await Db.saveJob(j);
    await Db.setJobStatus(j.id!, 'repair');
    j = (await Db.job(j.id))!;
    expect(j.approvedAt, isNotNull);
    expect(j.approvedTotal, 410);
    expect(j.partsTotal, 260);
    expect(j.labourTotal, 150);
    expect(j.hasDeclined, isTrue);

    // Waiting for parts goes back to repair, then ready.
    await Db.setJobStatus(j.id!, 'parts');
    expect((await Db.job(j.id))!.nextStatus, 'repair');
    await Db.setJobStatus(j.id!, 'ready');
    j = (await Db.job(j.id))!;
    expect(j.readyAt, isNotNull);

    // The invoice: the approved lines only, half paid now.
    await app.set('tax_mode', 'exclusive');
    await app.set('tax_rate', '15');
    final cart = Cart()
      ..setCustomer(await customer())
      ..fromJob(j);
    expect(cart.lines.length, 2);
    expect(cart.total, r2(410 * 1.15));
    final id = await Db.saveSale(Sale(
      date: DateTime.now(),
      partyId: huda.id,
      subtotal: cart.subtotal,
      tax: cart.tax,
      total: cart.total,
      paid: 300,
      method: 'cash',
      items: cart.items(),
      jobId: j.id,
      vehicleId: j.vehicleId,
      mileage: 84520,
    ));
    j = (await Db.job(j.id))!;
    expect(j.saleId, id);
    expect(j.invoiced, isTrue);
    final s = (await Db.sale(id))!;
    expect(s.plate, 'ABC 1234');
    expect(s.vehicleTitle, 'Toyota Camry 2019');
    expect(s.mileage, 84520);
    expect(s.items.first.warrantyMonths, 6);
    expect(s.items.first.kind, 'part');
    expect((await customer()).balance, r2(s.total - 300));
    expect((await Db.products(q: 'Front brake pads (set)')).first.stock, stock - 1, reason: 'parts leave stock');
    expect((await Db.vehicle(camry.id))!.mileage, 84520);
    expect(await Db.voidJob(j.id!), isFalse, reason: 'an invoiced job card stays');

    // The rest is paid, and the car goes with its next service set.
    await Db.payInvoice(id, 1000, 'card');
    expect((await Db.sale(id))!.due, 0);
    expect((await customer()).balance, 0);
    await Db.setJob(j.id!, {'next_km': 89520, 'next_date': DateTime(2027, 6, 1).toIso8601String()});
    await Db.setJobStatus(j.id!, 'delivered');
    j = (await Db.job(j.id))!;
    expect(j.open, isFalse);
    expect(j.deliveredAt, isNotNull);
    final v = (await Db.vehicle(camry.id))!;
    expect(v.nextServiceKm, 89520);
    expect(v.nextServiceDate, DateTime(2027, 6, 1));
    expect(v.serviceDue(DateTime(2027, 1, 1)), isFalse);
    expect(v.serviceDue(DateTime(2027, 6, 2)), isTrue);
    expect(v.serviceDue(DateTime(2027, 1, 1), 90000), isTrue);
    await app.set('tax_mode', 'none');

    // The car's history and warranty.
    expect((await Db.jobs(vehicleId: camry.id)).map((x) => x.id), contains(j.id));
    final w = await Db.warrantyLines(camry.id!, km: 85000);
    expect(w.map((x) => x.$1.name), contains('Front brake pads (set)'));
    expect(await Db.warrantyLines(camry.id!, now: DateTime.now().add(const Duration(days: 400))), isEmpty);
    expect(await Db.warrantyLines(camry.id!, km: 84520 + 20001), isEmpty, reason: 'past the 10,000 km');
  });

  test('a comeback under warranty is billed at no charge', () async {
    final j = await checkIn(km: 86000);
    j.warrantyOf = 0;
    j.items.add(lineFrom(await item('Front brake pads replacement')));
    await Db.saveJob(j);
    final back = (await Db.job(j.id))!;
    expect(back.warranty, isTrue);
    final cart = Cart()..fromJob(back);
    expect(cart.total, 0);
    expect(jobMessage(back), contains(app.money(0)));
    await Db.voidJob(j.id!);
  });

  test('cancelling an invoice frees its job card', () async {
    final j = await checkIn();
    j.items.add(JobItem(name: 'Computer diagnosis', kind: 'labour', price: 100));
    await Db.saveJob(j);
    final id = await Db.saveSale(Sale(
        date: DateTime.now(), partyId: huda.id, subtotal: 100, total: 100, paid: 0, method: 'credit',
        items: [for (final i in j.items) i.toSaleItem()], jobId: j.id, vehicleId: j.vehicleId));
    expect((await customer()).balance, 100);
    await Db.voidSale(id);
    expect((await customer()).balance, 0);
    expect((await Db.job(j.id))!.saleId, isNull);
    expect(await Db.voidJob(j.id!), isTrue);
    expect((await Db.job(j.id))!.voided, isTrue);
  });

  test('prepaid credit pays invoices and the bonus is credit too', () async {
    await Db.topUp(huda.id!, 100, 20);
    expect((await customer()).credit, 120);
    Sale sale(double total, {double paid = 0, String method = 'credit'}) => Sale(
        date: DateTime.now(), partyId: huda.id, subtotal: total, total: total, paid: paid, method: method,
        items: [SaleItem(name: 'Oil and filter change', qty: 1, price: total, cost: 0, kind: 'labour')]);
    final a = await Db.saveSale(sale(30, paid: 30, method: 'wallet'));
    expect((await Db.sale(a))!.due, 0);
    expect((await customer()).credit, 90);
    final b = await Db.saveSale(sale(40));
    expect((await customer()).credit, 50, reason: 'the debt nets against the credit');
    await Db.payInvoice(b, 40, 'wallet');
    expect((await customer()).credit, 50, reason: 'already counted');
    await Db.voidSale(a);
    expect((await customer()).credit, 80);
    await Db.voidSale(b);
    expect((await customer()).credit, 120);
    final ledger = await Db.partyLedger(await customer());
    expect(ledger.where((r) => r['type'] == 'topup').length, 1);
    expect(ledger.where((r) => r['type'] == 'bonus').length, 1);
  });

  test('the board counts and finds job cards', () async {
    final hilux = Vehicle(partyId: huda.id, plate: 'XYZ 777', make: 'Toyota', model: 'Hilux', mileage: 120000);
    await Db.saveVehicle(hilux);
    final late = await checkIn(car: hilux, km: 120500, promised: DateTime.now().subtract(const Duration(hours: 2)));
    final ready = await checkIn(km: 87000);
    await Db.setJobStatus(ready.id!, 'ready');
    final waiting = await checkIn(km: 87100);
    await Db.setJobStatus(waiting.id!, 'approval');
    final b = await Db.board();
    expect(b.late, greaterThanOrEqualTo(1));
    expect(b.ready, greaterThanOrEqualTo(1));
    expect(b.approval, greaterThanOrEqualTo(1));
    expect(b.received, greaterThanOrEqualTo(1));
    expect(b.inShop, b.received + b.approval + b.repair + b.ready);
    final inShop = await Db.jobs(statuses: ['received', 'diagnosis', 'approval', 'repair', 'parts']);
    expect(inShop.first.id, late.id, reason: 'late job cards first');
    expect((await Db.jobs(q: 'xyz777')).single.id, late.id);
    expect((await Db.jobs(q: '0551234567')).length, greaterThanOrEqualTo(3));
    expect((await Db.jobByCode('JOB${ready.id}'))?.id, ready.id);
    expect((await Db.jobByCode(ticketOf(ready.id)))?.id, ready.id);
    expect((await Db.jobByCode('XYZ-777'))?.id, late.id, reason: 'a plate opens its car\'s job card');
    expect(await Db.jobByCode('nothing'), isNull);
  });

  test('a booking becomes a job card and is cancelled with it', () async {
    final j = await checkIn();
    await Db.saveAppointment(Appointment(start: DateTime.now(), name: 'Huda', kind: 'delivery', jobId: j.id, vehicleId: camry.id));
    final trips = await Db.jobAppointments(j.id!);
    expect(trips.single.plate, 'ABC 1234');
    await Db.voidJob(j.id!);
    expect((await Db.jobAppointments(j.id!)).single.status, 'cancelled');
  });

  test('a customer is found by phone, whatever its format', () async {
    expect((await Db.customerByPhone('+966 55 123 4567'))?.id, huda.id);
    expect(await Db.customerByPhone('+966 55 123 4567', except: huda.id), isNull);
    expect(await Db.deleteParty(huda.id!), isFalse, reason: 'she has cars and job cards');
  });

  test('the counter sale cart: lines, discount and tax', () async {
    await app.set('tax_mode', 'exclusive');
    await app.set('tax_rate', '15');
    final oil = Product(id: 901, name: 'Engine oil', price: 35, kind: 'part', trackStock: true, stock: 10);
    final wash = Product(id: 902, name: 'Car wash', price: 30, kind: 'other');
    final c = Cart();
    c.add(oil, qty: 4);
    c.add(oil);
    c.add(wash);
    expect(c.lines.length, 2, reason: 'the same part merges');
    expect(c.lines.first.qty, 5);
    expect(c.itemsTotal, 35 * 5 + 30);
    c.discountPct = true;
    c.discountValue = 10;
    expect(c.discount, 20.5);
    expect(c.total, r2((205 - 20.5) * 1.15));
    expect(c.items().fold(0.0, (a, i) => a + i.total), c.subtotal);
    await app.set('tax_mode', 'none');
  });

  test('promised time: rounded up to the hour, urgent sooner', () async {
    await app.set('ready_hours', '24');
    await app.set('urgent_hours', '4');
    final t = DateTime(2026, 12, 7, 10, 20);
    expect(promisedAt(t), DateTime(2026, 12, 8, 11));
    expect(promisedAt(t, urgent: true), DateTime(2026, 12, 7, 15));
    expect(promisedAt(DateTime(2026, 12, 7, 10)), DateTime(2026, 12, 8, 10));
  });

  test('the job card, the estimate, the history and the statement build', () async {
    final j = await checkIn();
    j.items.add(JobItem(name: 'Battery 70 Ah', kind: 'part', price: 420, warrantyMonths: 12));
    j.items.add(JobItem(name: 'Alignment', kind: 'labour', price: 120, approved: false));
    await Db.saveJob(j);
    final full = (await Db.job(j.id))!;
    for (final pdf in [
      await jobCardPdf(full),
      await jobCardPdf(full, estimate: true),
      await historyPdf((await Db.vehicle(camry.id))!),
      await statementPdf(await customer()),
    ]) {
      expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
    }
  });
}
