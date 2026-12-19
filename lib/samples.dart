import 'app_state.dart';
import 'db.dart';
import 'models.dart';

/// A workshop's usual price list, in the app's language: labour operations
/// with their book time, common parts and fluids in stock, and other
/// charges. Prices are a starting point for a workshop in Saudi riyals.
Future<void> addSamplePriceList() async {
  final ar = app.rtl;
  String s(String en, String a) => ar ? a : en;
  final service = s('Service', 'صيانة دورية');
  final brakes = s('Brakes', 'الفرامل');
  final engine = s('Engine', 'المحرك');
  final electrical = s('Electrical', 'الكهرباء');
  final suspension = s('Suspension & steering', 'العفشة والتوجيه');
  final ac = s('Air conditioning', 'التكييف');
  final tyres = s('Tyres', 'الإطارات');
  final fluids = s('Oils & fluids', 'الزيوت والسوائل');
  final other = s('Other charges', 'رسوم أخرى');

  // Labour: (name, category, price by the job (0 = book hours × rate), book hours, warranty months, km)
  final labour = [
    (s('Oil and filter change', 'تغيير زيت وفلتر'), service, 40.0, 0.5, 0, 0),
    (s('Periodic service (inspection)', 'صيانة دورية (فحص شامل)'), service, 0.0, 1.5, 1, 1000),
    (s('Computer diagnosis', 'فحص كمبيوتر'), engine, 100.0, 0.5, 0, 0),
    (s('Front brake pads replacement', 'تغيير فحمات أمامية'), brakes, 0.0, 1.0, 6, 10000),
    (s('Brake discs skimming (pair)', 'خراطة هوبات (زوج)'), brakes, 120.0, 0.0, 3, 5000),
    (s('Brake fluid flush', 'تغيير زيت الفرامل'), brakes, 0.0, 0.8, 0, 0),
    (s('Spark plugs replacement', 'تغيير بواجي'), engine, 0.0, 1.0, 6, 10000),
    (s('Timing belt replacement', 'تغيير سير التايمن'), engine, 0.0, 4.0, 12, 40000),
    (s('Engine tune-up', 'توضيب محرك (تيون أب)'), engine, 0.0, 2.0, 3, 5000),
    (s('Battery test and replacement', 'فحص وتغيير البطارية'), electrical, 30.0, 0.0, 0, 0),
    (s('Alternator repair', 'إصلاح الدينمو'), electrical, 0.0, 2.0, 6, 10000),
    (s('Shock absorbers replacement (pair)', 'تغيير مساعدات (زوج)'), suspension, 0.0, 2.0, 12, 20000),
    (s('Wheel alignment', 'ضبط زوايا (ميزان)'), suspension, 120.0, 0.0, 1, 1000),
    (s('A/C gas recharge', 'تعبئة فريون المكيف'), ac, 150.0, 0.0, 3, 0),
    (s('A/C compressor replacement', 'تغيير كمبروسر المكيف'), ac, 0.0, 3.0, 12, 20000),
    (s('Wheel balancing (4 wheels)', 'ترصيص الكفرات (4)'), tyres, 60.0, 0.0, 0, 0),
    (s('Tyre fitting (each)', 'تركيب إطار (للواحد)'), tyres, 15.0, 0.0, 0, 0),
  ];
  for (final l in labour) {
    await Db.saveProduct(Product(
        name: l.$1, category: l.$2, kind: 'labour', price: l.$3, hours: l.$4, warrantyMonths: l.$5, warrantyKm: l.$6));
  }

  // Parts: (name, category, part no., brand, price, cost, stock, warranty months, km, unit)
  final parts = [
    (s('Engine oil 5W-30 (litre)', 'زيت محرك 5W-30 (لتر)'), fluids, 'OIL-5W30', 'Mobil', 35.0, 24.0, 60.0, 0, 0, s('L', 'لتر')),
    (s('Engine oil 10W-40 (litre)', 'زيت محرك 10W-40 (لتر)'), fluids, 'OIL-10W40', 'Shell', 28.0, 18.0, 40.0, 0, 0, s('L', 'لتر')),
    (s('Oil filter', 'فلتر زيت'), service, '90915-YZZD4', 'Toyota', 35.0, 20.0, 25.0, 0, 0, null),
    (s('Air filter', 'فلتر هواء'), service, '17801-0H050', 'Toyota', 60.0, 35.0, 15.0, 0, 0, null),
    (s('Cabin A/C filter', 'فلتر مكيف'), ac, '87139-0N010', 'Denso', 55.0, 30.0, 15.0, 0, 0, null),
    (s('Front brake pads (set)', 'فحمات أمامية (طقم)'), brakes, '04465-33471', 'Brembo', 260.0, 170.0, 8.0, 6, 10000, s('set', 'طقم')),
    (s('Brake fluid DOT 4', 'زيت فرامل DOT 4'), fluids, 'DOT4-1L', 'Bosch', 45.0, 25.0, 12.0, 0, 0, null),
    (s('Spark plug (iridium)', 'بوجي إيريديوم'), engine, 'SK20R11', 'Denso', 65.0, 40.0, 24.0, 12, 20000, null),
    (s('Battery 70 Ah', 'بطارية 70 أمبير'), electrical, 'BAT-70', 'Varta', 420.0, 310.0, 5.0, 12, 0, null),
    (s('Coolant (4 L)', 'ماء رديتر (4 لتر)'), fluids, 'COOL-4L', 'Prestone', 70.0, 45.0, 10.0, 0, 0, s('can', 'جالون')),
    (s('Wiper blades (pair)', 'مساحات (زوج)'), service, 'WB-2224', 'Bosch', 80.0, 45.0, 10.0, 0, 0, s('pair', 'زوج')),
    (s('Shock absorber', 'مساعد'), suspension, 'KYB-339', 'KYB', 380.0, 260.0, 4.0, 12, 20000, null),
    (s('Tyre 215/55 R17', 'إطار 215/55 R17'), tyres, 'TYR-2155517', 'Bridgestone', 450.0, 340.0, 8.0, 24, 0, null),
  ];
  for (final p in parts) {
    await Db.saveProduct(Product(
      name: p.$1,
      category: p.$2,
      kind: 'part',
      barcode: p.$3,
      brand: p.$4,
      price: p.$5,
      cost: p.$6,
      stock: p.$7,
      lowStock: 3,
      trackStock: true,
      warrantyMonths: p.$8,
      warrantyKm: p.$9,
      unit: p.$10,
    ));
  }
  for (final o in [
    (s('Towing (in town)', 'سطحة (داخل المدينة)'), 150.0),
    (s('Car wash', 'غسيل السيارة'), 30.0),
    (s('Disposal of old oil and parts', 'التخلص من الزيت والقطع القديمة'), 10.0),
  ]) {
    await Db.saveProduct(Product(name: o.$1, category: other, kind: 'other', price: o.$2));
  }
  await Db.saveParty(Party(kind: 'S', name: s('Auto parts trading co. (sample)', 'شركة قطع الغيار (مثال)')));
}
