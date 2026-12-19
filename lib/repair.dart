import 'app_state.dart';
import 'db.dart';
import 'models.dart';

/// A Saudi VAT registration number: 15 digits that start and end with 3.
bool validSaudiVat(String? v) => RegExp(r'^3\d{13}3$').hasMatch((v ?? '').trim());

DateTime _at(DateTime day, String hhmm) {
  final parts = hhmm.split(':');
  final h = int.tryParse(parts.first) ?? 0;
  final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return DateTime(day.year, day.month, day.day, h, m);
}

/// Whether [start]..[start]+[minutes] falls on the staff member's working day and hours.
bool withinHours(Staff s, DateTime start, int minutes) {
  if (!s.days.contains(start.weekday)) return false;
  final from = _at(start, s.from);
  var to = _at(start, s.to);
  if (!to.isAfter(from)) to = to.add(const Duration(days: 1)); // hours past midnight
  final end = start.add(Duration(minutes: minutes));
  return !start.isBefore(from) && !end.isAfter(to);
}

/// When a car checked in at [from] is promised: the turnaround in Settings
/// (urgent or normal), rounded up to the next full hour.
DateTime promisedAt(DateTime from, {bool urgent = false}) {
  final t = from.add(Duration(hours: urgent ? app.urgentHours : app.readyHours));
  final hour = DateTime(t.year, t.month, t.day, t.hour);
  return hour == t ? t : hour.add(const Duration(hours: 1));
}

/// The staff member who opens a job card when nobody chooses: the main one.
Future<Staff?> defaultStaff() async {
  final list = await Db.staff();
  if (list.isEmpty) return null;
  return list.where((d) => d.id == app.mainStaffId).firstOrNull ?? list.first;
}

/// "Part", "Labour" or "Other" in the app's language.
String kindName(String? k) => k == null ? '' : tr('kind_$k');

/// A labour line's price: by the job, or the book hours at the shop's hourly rate.
double labourPrice(Product p) => p.price > 0 ? p.price : r2(p.hours * app.labourRate);

/// A new job card line from the price list.
JobItem lineFrom(Product p, {double qty = 1, Staff? staff}) => JobItem(
      productId: p.id,
      name: p.name,
      kind: p.kind,
      qty: p.isLabour && p.hours > 0 && p.price <= 0 ? p.hours : qty,
      price: p.isLabour && p.price <= 0 ? app.labourRate : p.price,
      cost: p.cost,
      note: p.isPart && (p.barcode ?? '').isNotEmpty ? p.barcode : null,
      staffId: p.isLabour ? staff?.id : null,
      staffName: p.isLabour ? staff?.name : null,
      commissionPct: p.isLabour ? staff?.commission ?? 0 : 0,
      warrantyMonths: p.warrantyMonths,
      warrantyKm: p.warrantyKm,
    );

/// The warranty of a line as text: "12 months / 20,000 km".
String warrantyText(int months, int km, {String Function(String)? t}) {
  final tt = t ?? tr;
  return [
    if (months > 0) '$months ${tt('months')}',
    if (km > 0) '${app.number(km)} ${tt('km')}',
  ].join(' / ');
}

/// A job card message from the shop's own wording in Settings or the
/// built-in one. Fields: {name} {job} {plate} {car} {store} {total} {due}
/// {estimate} {bay} {date} {km}.
String jobMessage(Job j, {String key = 'ready_msg', double? due}) {
  final template = app.get(key).isEmpty ? tr(key) : app.get(key);
  final (_, total) = app.applyTax(j.approvedTotal);
  final (_, estimate) = app.applyTax(j.estimate);
  return template
      .replaceAll('{name}', j.partyName ?? '')
      .replaceAll('{job}', j.ticket)
      .replaceAll('{plate}', j.plate ?? '')
      .replaceAll('{car}', j.vehicleTitle ?? '')
      .replaceAll('{store}', app.storeName.isEmpty ? tr('app') : app.storeName)
      .replaceAll('{total}', app.money(j.warranty ? 0 : total))
      .replaceAll('{estimate}', app.money(estimate))
      .replaceAll('{due}', app.money(due ?? (j.warranty ? 0 : total)))
      .replaceAll('{bay}', j.bay ?? '')
      .replaceAll('{km}', app.number(j.mileage))
      .replaceAll('{date}', j.promisedAt == null ? '' : app.dateTime(j.promisedAt!))
      .replaceAll(RegExp(r' {2,}'), ' ')
      .trim();
}

/// The estimate as plain text, line by line, for WhatsApp: the customer
/// answers with the lines they approve.
String estimateText(Job j) {
  final b = StringBuffer(jobMessage(j, key: 'estimate_msg'));
  b.writeln();
  for (var i = 0; i < j.items.length; i++) {
    final it = j.items[i];
    b.writeln('${i + 1}. ${it.name}: ${app.number(it.qty)} × ${app.money(it.price)} = ${app.money(it.total)}');
  }
  final (tax, total) = app.applyTax(j.estimate);
  if (tax > 0) b.writeln('${tr('tax')}: ${app.money(tax)}');
  b.writeln('${tr('total')}: ${app.money(total)}');
  return b.toString().trim();
}

/// The next-service reminder for a car.
String serviceDueMessage(Vehicle v) {
  final template = app.get('service_due_msg').isEmpty ? tr('service_due_msg') : app.get('service_due_msg');
  return template
      .replaceAll('{name}', v.partyName ?? '')
      .replaceAll('{plate}', v.plate)
      .replaceAll('{car}', v.title)
      .replaceAll('{store}', app.storeName.isEmpty ? tr('app') : app.storeName)
      .replaceAll('{km}', v.nextServiceKm == null ? '' : app.number(v.nextServiceKm!))
      .replaceAll('{date}', v.nextServiceDate == null ? '' : app.date(v.nextServiceDate!))
      .replaceAll(RegExp(r' {2,}'), ' ')
      .trim();
}
