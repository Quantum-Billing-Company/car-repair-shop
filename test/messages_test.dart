import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:car_repair_manager/booking.dart';
import 'package:car_repair_manager/models.dart';
import 'package:car_repair_manager/repair.dart';

void main() {
  setUpAll(() => initializeDateFormatting());

  // No settings loaded: Arabic is the default language and the built-in
  // message wording is used.
  test('booking confirmation and reminder fill every field', () {
    final a = Appointment(
      start: DateTime(2026, 12, 9, 16, 5),
      name: 'Ali',
      phone: '0500000000',
      plate: 'ABC 1234',
      note: 'oil change',
      staffName: 'Sami',
      jobId: 42,
      kind: 'service',
    );
    final confirm = bookingMessage(a);
    final remind = bookingMessage(a, reminder: true);
    for (final m in [confirm, remind]) {
      expect(m, contains('Ali'));
      expect(m, contains('2026/12/09'));
      expect(m, contains('16:05'));
      expect(m, contains('ABC 1234'));
      expect(m, isNot(contains('{')));
      expect(m, isNot(contains('kind_')));
    }
    expect(confirm, contains('oil change'));
    expect(confirm, isNot(remind));
  });

  test('a booking without a car or note leaves no gaps', () {
    final m = bookingMessage(Appointment(start: DateTime(2026, 1, 2, 9), name: 'Mona'));
    expect(m, isNot(contains('{')));
    expect(m, isNot(contains('  ')));
    expect(m, isNot(endsWith(' ')));
  });

  Job job() => Job(
        id: 42,
        date: DateTime(2026, 12, 9, 10),
        partyName: 'Huda',
        plate: 'ABC 1234',
        vehicleTitle: 'Toyota Camry 2019',
        mileage: 84500,
        promisedAt: DateTime(2026, 12, 9, 18),
        items: [
          JobItem(name: 'Front brake pads', kind: 'part', price: 260),
          JobItem(name: 'Alignment', kind: 'labour', price: 120, approved: false),
        ],
      );

  test('job card messages fill every field', () {
    final j = job();
    for (final key in ['received_msg', 'ready_msg', 'estimate_msg', 'thanks_msg']) {
      final m = jobMessage(j, key: key);
      expect(m, contains('Huda'), reason: key);
      expect(m, contains('ABC 1234'), reason: key);
      expect(m, isNot(contains('{')), reason: key);
    }
    expect(jobMessage(j, key: 'received_msg'), contains('00042'));
    expect(jobMessage(j, key: 'received_msg'), contains('84500'));
    expect(jobMessage(j, due: 100), contains('100'));
    final est = estimateText(j);
    expect(est, contains('Front brake pads'));
    expect(est, contains('Alignment'), reason: 'the estimate lists every line');
    expect(est, contains('380'));
  });

  test('the service reminder fills every field', () {
    final v = Vehicle(plate: 'ABC 1234', partyName: 'Huda', make: 'Toyota', nextServiceKm: 90000, nextServiceDate: DateTime(2027, 3, 1));
    final m = serviceDueMessage(v);
    expect(m, contains('ABC 1234'));
    expect(m, contains('90000'));
    expect(m, contains('2027/03/01'));
    expect(m, isNot(contains('{')));
  });

  test('a booking round trips through the database map', () {
    final a = Appointment(
        start: DateTime(2026, 12, 9, 23, 30),
        minutes: 45,
        name: 'X',
        staffId: 2,
        jobId: 4,
        vehicleId: 9,
        address: 'Olaya',
        reminded: true,
        kind: 'delivery');
    expect(a.end, DateTime(2026, 12, 10, 0, 15));
    expect(a.trip, isTrue);
    final b = Appointment.fromMap({...a.toMap(), 'id': 5, 'staff_name': 'Sami', 'plate': 'ABC 1'});
    expect(b.id, 5);
    expect(b.minutes, 45);
    expect(b.staffName, 'Sami');
    expect(b.jobId, 4);
    expect(b.vehicleId, 9);
    expect(b.plate, 'ABC 1');
    expect(b.reminded, isTrue);
    expect(b.kind, 'delivery');
    expect(b.open, isTrue);
    expect(Appointment.fromMap({'start': '2026-01-01T08:00:00.000'}).kind, 'service');
    expect(Appointment(start: DateTime(2026), name: '').trip, isFalse);
  });

  test('invoice and job card lines keep kind, note, staff, commission and warranty', () {
    final it = SaleItem(
        name: 'Battery', qty: 1, price: 420, cost: 310, kind: 'part', note: 'BAT-70', staffId: 3, commissionPct: 5, warrantyMonths: 12, warrantyKm: 20000);
    final back = SaleItem.fromMap({...it.toMap(), 'staff_name': 'Sara'});
    expect(back.kind, 'part');
    expect(back.note, 'BAT-70');
    expect(back.staffId, 3);
    expect(back.commissionPct, 5);
    expect(back.staffName, 'Sara');
    expect(back.warrantyMonths, 12);
    expect(back.warrantyKm, 20000);
    expect(back.hasWarranty, isTrue);
    final j = JobItem(name: 'Alignment', kind: 'labour', price: 120, approved: false, staffId: 2, staffName: 'Ali');
    final jb = JobItem.fromMap({...j.toMap(), 'staff_name': 'Ali'});
    expect(jb.approved, isFalse);
    expect(jb.kind, 'labour');
    expect(j.copy().staffName, 'Ali');
    expect(j.toSaleItem().kind, 'labour');
  });

  test('a price list item round trips', () {
    final p = Product(name: 'Brake pads', kind: 'part', barcode: '04465', brand: 'Brembo', price: 260, hours: 0, warrantyMonths: 6, warrantyKm: 10000);
    final back = Product.fromMap({...p.toMap(), 'id': 1});
    expect(back.kind, 'part');
    expect(back.brand, 'Brembo');
    expect(back.warrantyKm, 10000);
    expect(back.isPart, isTrue);
    expect(Product(name: 'Tune-up', kind: 'labour', hours: 2).isLabour, isTrue);
  });

  test('the job card moves through the workshop', () {
    Job j(String st) => Job(date: DateTime(2026), status: st);
    expect(j('received').nextStatus, 'diagnosis');
    expect(j('diagnosis').nextStatus, 'approval');
    expect(j('approval').nextStatus, 'repair');
    expect(j('parts').nextStatus, 'repair');
    expect(j('repair').nextStatus, 'ready');
    expect(j('ready').nextStatus, 'delivered');
    expect(j('delivered').nextStatus, isNull);
    expect(Job(date: DateTime(2026), voided: true).nextStatus, isNull);
    final late = Job(date: DateTime(2026), promisedAt: DateTime(2026, 1, 2));
    expect(late.isLate(DateTime(2026, 1, 3)), isTrue);
    expect(late.isLate(DateTime(2026, 1, 1)), isFalse);
    expect(Job(date: DateTime(2026), status: 'ready', promisedAt: DateTime(2026, 1, 2)).isLate(DateTime(2026, 2)), isFalse);
    expect(Job(id: 7, date: DateTime(2026)).ticket, '00007');
  });

  test('a job card round trips with its inspection', () {
    final j = Job(
        date: DateTime(2026, 12, 9),
        partyId: 1,
        vehicleId: 2,
        mileage: 1000,
        fuel: 3,
        inspection: {'tyres': 'soon', 'brakes_front': 'now'},
        urgent: true,
        warrantyOf: 5,
        nextServiceKm: 6000);
    final b = Job.fromMap({...j.toMap(), 'id': 9, 'plate': 'ABC 1', 'make': 'Kia', 'model': 'Rio', 'year': 2020});
    expect(b.inspection, {'tyres': 'soon', 'brakes_front': 'now'});
    expect(b.findings, ['brakes_front', 'tyres'], reason: 'in the checklist order');
    expect(b.fuel, 3);
    expect(b.urgent, isTrue);
    expect(b.warranty, isTrue);
    expect(b.vehicleTitle, 'Kia Rio 2020');
    expect(b.nextServiceKm, 6000);
    expect(Job.decodeInspection('not json'), isEmpty);
  });

  test('a car: title, plate key and service due', () {
    final v = Vehicle(plate: 'abc-1234', make: 'Toyota', model: 'Camry', year: 2019, mileage: 9000, nextServiceKm: 10000);
    expect(v.title, 'Toyota Camry 2019');
    expect(v.label, 'abc-1234 · Toyota Camry 2019');
    expect(Vehicle.plateKey(' abc 1234 '), 'ABC1234');
    expect(v.serviceDue(DateTime(2026)), isFalse);
    expect(v.serviceDue(DateTime(2026), 10000), isTrue);
    final back = Vehicle.fromMap({...v.toMap(), 'id': 3});
    expect(back.plate, 'abc-1234');
    expect(v.toMap()['plate_key'], 'ABC1234');
    expect(Vehicle(plate: 'X').title, '');
  });
}
