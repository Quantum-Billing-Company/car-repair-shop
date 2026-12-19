import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:car_repair_manager/app_state.dart';
import 'package:car_repair_manager/db.dart';
import 'package:car_repair_manager/device.dart';
import 'package:car_repair_manager/models.dart';
import 'package:car_repair_manager/samples.dart';
import 'package:car_repair_manager/screens/appointments.dart';
import 'package:car_repair_manager/screens/clients.dart';
import 'package:car_repair_manager/screens/expenses.dart';
import 'package:car_repair_manager/screens/home.dart';
import 'package:car_repair_manager/screens/invoice.dart';
import 'package:car_repair_manager/screens/invoices.dart';
import 'package:car_repair_manager/screens/job_form.dart';
import 'package:car_repair_manager/screens/jobs.dart';
import 'package:car_repair_manager/screens/onboarding.dart';
import 'package:car_repair_manager/screens/parties.dart';
import 'package:car_repair_manager/screens/products.dart';
import 'package:car_repair_manager/screens/purchases.dart';
import 'package:car_repair_manager/screens/reports.dart';
import 'package:car_repair_manager/screens/sell.dart';
import 'package:car_repair_manager/screens/server.dart';
import 'package:car_repair_manager/screens/settings.dart';
import 'package:car_repair_manager/screens/staff.dart';
import 'package:car_repair_manager/screens/vehicles.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens every main screen, in English and Arabic, on a phone and a wide
/// screen, with data in the database: a layout overflow or an exception
/// while building fails the test.
void main() {
  late Party client;
  late Staff driver;
  late Vehicle car;
  late int jobId, readyId, invoiceId;
  late Cart cart;

  setUpAll(() async {
    await initializeDateFormatting();
    PackageInfo.setMockInitialValues(
        appName: 'Quantum Car Repair', packageName: 'car_repair_manager', version: '1.0.0', buildNumber: '1', buildSignature: '');
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('screens');
    Db.overridePath = '${dir.path}/screens.db';
    Device.overrideDir = dir.path;
    await Device.load();
    await app.load();
    await app.set('lang', 'en');
    await app.set('store_name', 'Fast Lane Auto Service Center');
    await app.set('onboarded', '1');
    await app.set('sound', '0');
    await app.set('country', 'SA');
    await app.set('multi_staff', '1');
    await addSamplePriceList();
    final me = Staff(name: 'Huda Alharbi', role: 'advisor', commission: 5);
    await Db.saveStaff(me);
    final mech = Staff(name: 'Khalid the mechanic', role: 'mechanic', commission: 10);
    await Db.saveStaff(mech);
    driver = Staff(name: 'Sami the driver', role: 'driver');
    await Db.saveStaff(driver);
    await app.set('main_staff_id', '${me.id}');
    client = Party(
      kind: 'C',
      name: 'Al Noor Car Rental and Fleet Services Company',
      phone: '0500000001',
      crNo: '1010101010',
      vatNo: '300000000000003',
      contact: 'Omar Abdullah Alqahtani',
      address: 'King Fahd Road, Riyadh',
      note: 'Call before any extra work',
      discountPct: 10,
    );
    await Db.saveParty(client);
    await Db.topUp(client.id!, 200, 20);
    await Db.saveParty(Party(kind: 'S', name: 'Gulf Auto Parts'));
    car = Vehicle(
        partyId: client.id,
        plate: 'ABC 1234',
        vin: '4T1BF1FK5CU123456',
        make: 'Toyota',
        model: 'Land Cruiser Prado',
        year: 2021,
        color: 'Pearl white',
        fuel: 'petrol',
        mileage: 84500,
        nextServiceKm: 85000);
    await Db.saveVehicle(car);
    final now = DateTime.now();
    Job j({String status = 'received', bool urgent = false}) => Job(
          date: now,
          partyId: client.id,
          vehicleId: car.id,
          mileage: 84500,
          fuel: 3,
          status: status,
          urgent: urgent,
          bay: 'Lift 2',
          staffId: me.id,
          mechanicId: mech.id,
          promisedAt: now.subtract(const Duration(hours: 1)),
          complaint: 'Brake noise from the front and the A/C is not cooling well on long drives',
          diagnosis: 'Front pads worn to 2 mm, A/C gas low',
          inspection: {'brakes_front': 'now', 'tyres': 'soon', 'battery': 'ok', 'ac': 'now'},
          bodyNotes: 'Scratch on the rear bumper',
          items: [
            JobItem(productId: 1, name: 'Front brake pads replacement', kind: 'labour', qty: 1, price: 150, staffId: mech.id, staffName: mech.name),
            JobItem(name: 'Front brake pads (set)', kind: 'part', qty: 1, price: 260, note: '04465-33471', warrantyMonths: 6, warrantyKm: 10000),
            JobItem(name: 'Wheel alignment', kind: 'labour', qty: 1, price: 120, approved: false),
          ],
        );
    jobId = await Db.saveJob(j(urgent: true));
    readyId = await Db.saveJob(j(status: 'ready'));
    await Db.saveJob(j(status: 'approval'));
    final ready = (await Db.job(readyId))!;
    invoiceId = await Db.saveSale(Sale(
      date: now,
      partyId: client.id,
      staffId: me.id,
      subtotal: 410,
      tax: 61.5,
      total: 471.5,
      paid: 200,
      method: 'cash',
      jobId: readyId,
      vehicleId: car.id,
      mileage: 84510,
      items: [for (final i in ready.approvedItems) i.toSaleItem()],
    ));
    await Db.saveAppointment(Appointment(
        start: now, name: client.name, partyId: client.id, staffId: driver.id, kind: 'delivery', jobId: readyId, vehicleId: car.id, address: 'Olaya'));
    await Db.saveAppointment(
        Appointment(start: now.add(const Duration(hours: 2)), name: 'Mona', kind: 'service', note: 'Oil change and brakes'));
    await Db.savePurchase(
        Purchase(date: now, total: 300, paid: 300, items: [PurchaseItem(name: 'Engine oil 5W-30', qty: 12, cost: 25)]),
        updateCost: false);
    await Db.saveExpense(Expense(date: now, category: 'Electricity', amount: 900));
    await app.set('tax_mode', 'exclusive');
    await app.set('tax_rate', '15');
    cart = Cart();
    cart.setCustomer(client);
    cart.setVehicle(car);
    cart.add(Product(id: 1, name: 'Engine oil 5W-30 (litre)', price: 35, kind: 'part'), qty: 4);
  });

  final screens = <String, Widget Function()>{
    'home': () => const HomeScreen(),
    'onboarding': () => const OnboardingScreen(),
    'check-in': () => JobForm(customer: client, vehicle: car),
    'edit check-in': () => JobForm(job: Job(id: jobId, date: DateTime.now(), partyId: client.id, vehicleId: car.id)),
    'jobs': () => const JobsScreen(),
    'ready jobs': () => const JobsScreen(tab: 1),
    'job': () => JobScreen(id: jobId),
    'ready job': () => JobScreen(id: readyId),
    'just opened': () => JobScreen(id: jobId, justOpened: true),
    'vehicles': () => const VehiclesScreen(),
    'service due': () => const VehiclesScreen(dueOnly: true),
    'vehicle': () => VehicleScreen(id: car.id!),
    'vehicle form': () => VehicleForm(vehicle: car),
    'counter sale': () => SellScreen(customer: client, vehicle: car),
    'checkout': () => CheckoutScreen(cart: cart),
    'invoice': () => InvoiceScreen(id: invoiceId),
    'just invoiced': () => InvoiceScreen(id: invoiceId, justSold: true, change: 5),
    'invoices': () => const InvoicesScreen(),
    'clients': () => const ClientsScreen(),
    'client': () => ClientScreen(id: client.id!),
    'client form': () => ClientForm(client: client),
    'price list': () => const ProductsScreen(),
    'labour form': () => ProductForm(product: Product(name: 'Timing belt replacement', kind: 'labour', hours: 4, warrantyMonths: 12)),
    'part form': () => ProductForm(product: Product(name: 'Battery 70 Ah', kind: 'part', price: 420, trackStock: true, stock: 5)),
    'schedule': () => const AppointmentsScreen(),
    'booking form': () => AppointmentForm(day: DateTime.now(), client: client, kind: 'delivery', jobId: readyId, vehicleId: car.id),
    'purchase form': () => const PurchaseForm(),
    'expenses': () => const ExpensesScreen(),
    'staff': () => const StaffScreen(),
    'staff form': () => StaffForm(staff: driver),
    'suppliers': () => const PartiesScreen(kind: 'S'),
    'reports': () => const ReportsScreen(),
    'settings': () => const SettingsScreen(),
    'shop server': () => const ServerScreen(),
  };

  for (final lang in ['en', 'ar']) {
    for (final size in [const Size(400, 860), const Size(1280, 860)]) {
      for (final e in screens.entries) {
        testWidgets('${e.key} • $lang • ${size.width.toInt()}', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.runAsync(() async {
            await app.set('lang', lang);
            await tester.pumpWidget(MaterialApp(
              locale: Locale(lang),
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: e.value(),
            ));
            // Let the screen's database reads finish.
            for (var i = 0; i < 6; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 60));
              await tester.pump();
            }
          });
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.byType(Scaffold), findsWidgets);
        });
      }
    }
  }

  Future<void> openTabs(WidgetTester tester, Widget screen, int tabs) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await app.set('lang', 'en');
      await tester.pumpWidget(MaterialApp(home: screen));
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await tester.pump();
      }
    });
    expect(find.byType(Tab), findsNWidgets(tabs));
    for (var tab = 1; tab < tabs; tab++) {
      await tester.ensureVisible(find.byType(Tab).at(tab));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byType(Tab).at(tab));
        for (var i = 0; i < 8; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 60));
          await tester.pump();
        }
      });
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'tab $tab');
    }
  }

  testWidgets('the customer opens each tab', (tester) => openTabs(tester, ClientScreen(id: client.id!), 5));
  testWidgets('the job board opens each tab', (tester) => openTabs(tester, const JobsScreen(), 3));

  test('every string has English and Arabic', () {
    for (final k in ['js_received', 'insp_brakes_front', 'server', 'top_up', 'ready_msg', 'kind_labour', 'vin']) {
      expect(app.tIn('en', k), isNot(k));
      expect(app.tIn('ar', k), isNot(app.tIn('en', k)));
    }
  });
}
