// Store and website screenshots: fills a demo workshop and opens the main
// screens. Run by .github/workflows/screenshots.yml with
// --dart-define=SHOT_LANG=en or ar.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:car_repair_manager/app_state.dart';
import 'package:car_repair_manager/db.dart';
import 'package:car_repair_manager/device.dart';
import 'package:car_repair_manager/main.dart';
import 'package:car_repair_manager/models.dart';
import 'package:car_repair_manager/repair.dart';
import 'package:car_repair_manager/samples.dart';
import 'package:car_repair_manager/screens/job_form.dart';
import 'package:car_repair_manager/screens/jobs.dart';
import 'package:car_repair_manager/screens/vehicles.dart';
import 'package:car_repair_manager/update_check.dart';
import 'package:path_provider/path_provider.dart';

const lang = String.fromEnvironment('SHOT_LANG', defaultValue: 'en');
final ar = lang == 'ar';
String s(String en, String a) => ar ? a : en;

late int jobShown;
late int carShown;

Future<void> seed() async {
  await app.set('lang', lang);
  await app.set('store_name', s('Fast Lane Auto Service', 'مركز المسار السريع لصيانة السيارات'));
  await app.set('country', 'SA');
  await app.set('currency', s('SAR', 'ر.س'));
  await app.set('tax_mode', 'exclusive');
  await app.set('tax_rate', '15');
  await app.set('sound', '0');
  await app.set('multi_staff', '1');
  await app.set('labour_rate', '150');
  await addSamplePriceList();
  final products = await Db.products();
  Product p(String en, String a) => products.firstWhere((x) => x.name == s(en, a));

  final me = Staff(name: s('Huda Al-Harbi', 'هدى الحربي'), role: 'advisor');
  final driver = Staff(name: s('Sami Ahmed', 'سامي أحمد'), role: 'driver');
  final khalid = Staff(name: s('Khalid Saeed', 'خالد سعيد'), role: 'mechanic', commission: 10);
  final rafiq = Staff(name: s('Rafiq Islam', 'رفيق إسلام'), role: 'electrician', commission: 10);
  for (final st in [me, driver, khalid, rafiq]) {
    await Db.saveStaff(st);
  }
  await app.set('main_staff_id', '${me.id}');

  final clients = <Party>[];
  for (final (name, phone) in [
    (s('Omar Al-Qahtani', 'عمر القحطاني'), '0551234567'),
    (s('Fatimah Al-Zahrani', 'فاطمة الزهراني'), '0559876543'),
    (s('Al Noor Car Rental', 'النور لتأجير السيارات'), '0503344556'),
    (s('Khalid Al-Shehri', 'خالد الشهري'), '0541122334'),
    (s('Noura Al-Otaibi', 'نورة العتيبي'), '0567788990'),
  ]) {
    final c = Party(kind: 'C', name: name, phone: phone);
    await Db.saveParty(c);
    clients.add(c);
  }
  await Db.topUp(clients[2].id!, 2000, 200);
  await Db.saveParty(Party(kind: 'S', name: s('Gulf Auto Parts', 'الخليج لقطع الغيار')));

  final cars = <Vehicle>[];
  for (final (c, plate, make, model, year, km, color) in [
    (0, s('ABC 1234', 'أ ب ح 1234'), 'Toyota', 'Camry', 2019, 84500, s('White', 'أبيض')),
    (1, s('KSA 5521', 'ر س ع 5521'), 'Hyundai', 'Elantra', 2021, 41200, s('Silver', 'فضي')),
    (2, s('RNT 8803', 'ن ط ك 8803'), 'Nissan', 'Patrol', 2022, 63000, s('Black', 'أسود')),
    (3, s('LXS 7070', 'ل س ص 7070'), 'Lexus', 'ES 350', 2020, 97800, s('Grey', 'رمادي')),
    (4, s('KIA 3390', 'ك ي ا 3390'), 'Kia', 'Sportage', 2023, 18400, s('Red', 'أحمر')),
    (2, s('RNT 8810', 'ن ط ك 8810'), 'Toyota', 'Hilux', 2021, 152000, s('White', 'أبيض')),
  ]) {
    final v = Vehicle(
        partyId: clients[c].id, plate: plate, make: make, model: model, year: year, mileage: km, color: color, fuel: 'petrol');
    await Db.saveVehicle(v);
    cars.add(v);
  }
  // A car due for service, for the reminder list.
  cars[5]
    ..nextServiceKm = 150000
    ..nextServiceDate = DateTime.now().subtract(const Duration(days: 3));
  await Db.saveVehicle(cars[5]);

  final now = DateTime.now();
  JobItem line(Product pr, {Staff? by, bool ok = true}) => lineFrom(pr, staff: by)..approved = ok;
  final jobs = [
    (0, 'approval', true, s('Brake noise from the front, A/C not cooling', 'صوت في الفرامل الأمامية والمكيف لا يبرد'),
        s('Front pads worn to 2 mm, A/C gas low', 'الفحمات الأمامية متآكلة إلى 2 مم، فريون المكيف ناقص'), [
      line(p('Front brake pads (set)', 'فحمات أمامية (طقم)')),
      line(p('Front brake pads replacement', 'تغيير فحمات أمامية'), by: khalid),
      line(p('A/C gas recharge', 'تعبئة فريون المكيف'), by: rafiq),
      line(p('Cabin A/C filter', 'فلتر مكيف')),
    ]),
    (1, 'diagnosis', false, s('Check engine light', 'لمبة المكينة'), null, <JobItem>[]),
    (2, 'repair', false, s('Periodic service', 'صيانة دورية'), s('60,000 km service', 'صيانة 60,000 كم'), [
      line(p('Engine oil 5W-30 (litre)', 'زيت محرك 5W-30 (لتر)'))..qty = 7,
      line(p('Oil filter', 'فلتر زيت')),
      line(p('Air filter', 'فلتر هواء')),
      line(p('Periodic service (inspection)', 'صيانة دورية (فحص شامل)'), by: khalid),
    ]),
    (3, 'parts', false, s('Vibration at high speed', 'اهتزاز على السرعات العالية'), s('Rear shocks leaking', 'المساعدات الخلفية تهرب'), [
      line(p('Shock absorber', 'مساعد'))..qty = 2,
      line(p('Shock absorbers replacement (pair)', 'تغيير مساعدات (زوج)'), by: khalid),
      line(p('Wheel alignment', 'ضبط زوايا (ميزان)'), ok: false),
    ]),
    (4, 'ready', false, s('Oil change', 'تغيير زيت'), null, [
      line(p('Engine oil 5W-30 (litre)', 'زيت محرك 5W-30 (لتر)'))..qty = 4,
      line(p('Oil filter', 'فلتر زيت')),
      line(p('Oil and filter change', 'تغيير زيت وفلتر'), by: khalid),
    ]),
    (5, 'received', true, s('Will not start', 'لا تشتغل'), null, <JobItem>[]),
  ];
  for (final (i, (car, status, urgent, complaint, diagnosis, items)) in jobs.indexed) {
    final v = cars[car];
    final j = Job(
      date: now.subtract(Duration(hours: 26 - i * 4)),
      partyId: v.partyId,
      vehicleId: v.id,
      mileage: v.mileage + 30,
      fuel: 2 + i % 5,
      status: status,
      urgent: urgent,
      bay: s('Lift ${i % 3 + 1}', 'رافعة ${i % 3 + 1}'),
      staffId: me.id,
      mechanicId: i.isEven ? khalid.id : rafiq.id,
      promisedAt: now.add(Duration(hours: urgent ? 3 : 6 + i * 4)),
      complaint: complaint,
      diagnosis: diagnosis,
      inspection: {
        for (final pt in inspectionPoints.take(10)) pt: 'ok',
        'brakes_front': i == 0 ? 'now' : 'ok',
        'tyres': 'soon',
        if (i == 0) 'ac': 'now',
      },
      items: items,
    );
    await Db.saveJob(j);
    if (status == 'repair' || status == 'parts' || status == 'ready') {
      await Db.setJob(j.id!, {'approved_at': now.subtract(const Duration(hours: 3)).toIso8601String()});
    }
    if (i == 0) jobShown = j.id!;
    if (status == 'ready') {
      final (tax, total) = app.applyTax(j.approvedTotal);
      await Db.saveSale(Sale(
        date: now.subtract(const Duration(hours: 1)),
        partyId: v.partyId,
        staffId: me.id,
        subtotal: j.approvedTotal,
        tax: tax,
        total: total,
        paid: total,
        method: 'card',
        jobId: j.id,
        vehicleId: v.id,
        mileage: j.mileage,
        items: [for (final it in j.approvedItems) it.toSaleItem()],
      ));
    }
  }
  carShown = cars[0].id!;
  final day = DateTime(now.year, now.month, now.day);
  await Db.saveAppointment(Appointment(
      start: day.add(const Duration(hours: 9)), name: clients[1].name, partyId: clients[1].id, vehicleId: cars[1].id,
      staffId: me.id, kind: 'service', note: s('Oil change and brakes check', 'تغيير زيت وفحص فرامل')));
  await Db.saveAppointment(Appointment(
      start: day.add(const Duration(hours: 11, minutes: 30)), name: clients[2].name, partyId: clients[2].id,
      vehicleId: cars[5].id, staffId: driver.id, kind: 'pickup', address: s('Olaya, Riyadh', 'العليا، الرياض')));
  await Db.saveAppointment(Appointment(
      start: day.add(const Duration(hours: 16)), name: clients[4].name, partyId: clients[4].id, vehicleId: cars[4].id,
      staffId: driver.id, kind: 'delivery', address: s('Hittin, Riyadh', 'حطين، الرياض')));
  await Db.saveAppointment(Appointment(
      start: day.add(const Duration(hours: 18)), name: clients[3].name, partyId: clients[3].id, vehicleId: cars[3].id,
      staffId: me.id, kind: 'service', note: s('A/C service', 'صيانة المكيف')));
  await Db.saveExpense(Expense(date: now.subtract(const Duration(days: 1)), category: s('Rent', 'إيجار'), amount: 6000));
  await app.set('onboarded', '1');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store screens $lang', (t) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/store_shots_$lang.db');
    if (f.existsSync()) f.deleteSync();
    Db.overridePath = f.path;
    Device.overrideDir = dir.path;
    await Device.load();
    await app.load();
    await seed();

    await t.pumpWidget(const CarRepairApp());
    await binding.convertFlutterSurfaceToImage();

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 150));
      }
    }

    var n = 0;
    Future<void> shot(String name) async {
      await settle();
      n++;
      await binding.takeScreenshot('${lang}_${n.toString().padLeft(2, '0')}_$name');
    }

    Future<void> home() async {
      navKey.currentState?.popUntil((r) => r.isFirst);
      await settle();
    }

    Future<void> push(Widget w) async {
      navKey.currentState?.push(MaterialPageRoute(builder: (_) => w));
      await settle();
    }

    Future<bool> open(String label) async {
      final f = find.text(label);
      if (f.evaluate().isEmpty) return false;
      await t.tap(f.last);
      await settle();
      return true;
    }

    await shot('home');
    await push(const JobsScreen());
    await shot('jobs');
    await home();
    await push(JobScreen(id: jobShown));
    await shot('job');
    await home();
    final car = await Db.vehicle(carShown);
    final owner = await Db.party(car!.partyId!);
    await push(JobForm(customer: owner, vehicle: car));
    await shot('check_in');
    await home();
    await push(VehicleScreen(id: carShown));
    await shot('vehicle');
    await home();
    for (final (k, name) in [
      ('schedule', 'schedule'),
      ('products', 'price_list'),
      ('reports', 'reports'),
    ]) {
      if (await open(tr(k))) await shot(name);
      await home();
    }
  });
}
