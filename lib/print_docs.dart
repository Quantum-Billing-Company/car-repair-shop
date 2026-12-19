import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'app_state.dart';
import 'db.dart';
import 'models.dart';
import 'receipt.dart';
import 'repair.dart';
import 'screens/pdf_preview.dart';

/// A4 papers for customers: the job card, the estimate and the statement.
/// They use the print language from Settings, which can differ from the app's.

pw.Font? _lalezar;
Future<pw.Font> _titleFont(String lang) async => lang == 'ar'
    ? _lalezar ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Lalezar-Regular.ttf'))
    : cairoFont();

const _accent = PdfColor.fromInt(0xFFB71C1C);
const _line = PdfColor.fromInt(0xFFE6D2D2);
const _shade = PdfColor.fromInt(0xFFFBF3F3);
const _small = pw.TextStyle(fontSize: 9, color: PdfColors.grey700);
const _normal = pw.TextStyle(fontSize: 10.5);
const _bold = pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold);
const _head = pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white, wordSpacing: 1.8);

/// Everything a printout needs about who and when.
class PrintContext {
  final Party? client;
  final DateTime date;
  final String lang;
  PrintContext(this.client, this.date, {String? lang}) : lang = lang ?? app.printLang;

  String t(String key) => app.tIn(lang, key);
  bool get rtl => lang == 'ar';
}

pw.Widget _letterhead(PrintContext c, pw.Font title) {
  final logo = logoImage();
  final store = app.storeName.isEmpty ? c.t('app') : app.storeName;
  return pw.Column(children: [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(store, style: pw.TextStyle(font: title, fontSize: 18, color: _accent)),
          if (app.storeNameAlt.isNotEmpty) pw.Text(app.storeNameAlt, style: _bold.copyWith(color: _accent)),
          if (app.storeAddress.isNotEmpty) pw.Text(app.storeAddress, style: _small),
          if (app.storePhone.isNotEmpty) pw.Text(app.storePhone, style: _small),
          if (app.taxNumber.isNotEmpty) pw.Text('${c.t('vat_number')}: ${app.taxNumber}', style: _small),
        ]),
      ),
      if (logo != null) pw.Image(logo, height: 70, width: 120, fit: pw.BoxFit.contain),
    ]),
    pw.SizedBox(height: 10),
    pw.Container(height: 2, color: _accent),
  ]);
}

pw.Widget _titleBand(String text, pw.Font title) => pw.Container(
      margin: const pw.EdgeInsets.symmetric(vertical: 10),
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(color: _shade, borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Text(text, style: pw.TextStyle(font: title, fontSize: 17, color: _accent)),
    );

pw.Widget _kv(String k, String v) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
        pw.Text('$k: ', style: _small),
        pw.Flexible(child: pw.Text(v, style: _bold)),
      ]),
    );

/// The customer: who the paper is for.
pw.Widget _clientBox(PrintContext c, {String? number, List<(String, String)> extra = const []}) {
  final p = c.client;
  return pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
    child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(
        flex: 3,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          if (p != null) _kv(c.t('customer'), p.name),
          if ((p?.code ?? '').isNotEmpty) _kv(c.t('client_no'), p!.code!),
          if ((p?.contact ?? '').isNotEmpty) _kv(c.t('contact_person'), p!.contact!),
          if ((p?.vatNo ?? '').isNotEmpty) _kv(c.t('vat_number'), p!.vatNo!),
          if ((p?.phone ?? '').isNotEmpty) _kv(c.t('phone'), p!.phone!),
          if ((p?.address ?? '').isNotEmpty) _kv(c.t('address'), p!.address!),
        ]),
      ),
      pw.Expanded(
        flex: 2,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          if (number != null) _kv(c.t('number'), number),
          _kv(c.t('date'), app.date(c.date)),
          for (final e in extra) _kv(e.$1, e.$2),
        ]),
      ),
    ]),
  );
}

pw.Widget _signatures(PrintContext c) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 36),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
        pw.Container(
          width: 110,
          height: 70,
          alignment: pw.Alignment.center,
          decoration:
              pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(40)),
          child: pw.Text(c.t('stamp'), style: _small),
        ),
      ]),
    );

Future<Uint8List> _page(PrintContext c, String heading, List<pw.Widget> Function(pw.Font title) body,
    {String? number, List<(String, String)> extra = const [], pw.Widget? signatures}) async {
  final font = await cairoFont();
  final title = await _titleFont(c.lang);
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font), title: heading);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 28),
    textDirection: c.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    header: (ctx) => ctx.pageNumber == 1
        ? pw.SizedBox()
        : pw.Text('${c.client?.name ?? ''}  •  $heading', style: _small),
    footer: (ctx) => pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line, width: 0.5))),
      child: pw.Row(children: [
        pw.Expanded(child: pw.Text(app.receiptFooter, style: _small)),
        pw.Text(c.t('page'), style: _small),
        pw.SizedBox(width: 4),
        pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: _small, textDirection: pw.TextDirection.ltr),
      ]),
    ),
    build: (_) => [
      _letterhead(c, title),
      _titleBand(heading, title),
      _clientBox(c, number: number, extra: extra),
      pw.SizedBox(height: 12),
      ...body(title),
      signatures ?? _signatures(c),
    ],
  ));
  return doc.save();
}

pw.Widget _cell(String text, {int flex = 2, pw.TextStyle? style, bool num = false}) => pw.Expanded(
      flex: flex,
      child: pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: pw.Text(text, style: style ?? _normal, textAlign: num ? pw.TextAlign.end : pw.TextAlign.start),
      ),
    );

pw.Widget _total(String k, String v, {bool strong = false}) => pw.Container(
      padding: pw.EdgeInsets.symmetric(horizontal: 8, vertical: strong ? 6 : 3),
      color: strong ? _accent : null,
      child: pw.Row(children: [
        pw.Expanded(child: pw.Text(k, style: strong ? _head.copyWith(fontSize: 11) : _normal)),
        pw.Text(v, style: strong ? _head.copyWith(fontSize: 11) : _normal),
      ]),
    );

/// A customer's statement: their invoices, what was paid, and payments and
/// prepaid credit on account, with the balance.
Future<Uint8List> statementPdf(Party p) async {
  final c = PrintContext(p, DateTime.now());
  final rows = (await Db.partyLedger(p)).reversed.toList();
  final head = _head;
  return _page(
    c,
    c.t('customer_statement'),
    extra: [(c.t('balance'), app.money(p.balance))],
    signatures: _signatures(c),
    (title) => [
      pw.Container(
        color: _accent,
        child: pw.Row(children: [
          _cell(c.t('date'), flex: 3, style: head),
          _cell(c.t('description'), flex: 5, style: head),
          _cell(c.t('total'), flex: 3, style: head, num: true),
          _cell(c.t('paid'), flex: 3, style: head, num: true),
        ]),
      ),
      for (var i = 0; i < rows.length; i++)
        pw.Container(
          decoration: pw.BoxDecoration(
            color: i.isOdd ? _shade : null,
            border: const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
          ),
          child: pw.Row(children: [
            _cell(app.date(DateTime.parse(rows[i]['date'] as String)), flex: 3),
            _cell(
                switch (rows[i]['type']) {
                  'sale' => '${c.t('invoice')} #${ticketOf(rows[i]['id'] as int)}',
                  'topup' => c.t('top_up'),
                  'bonus' => c.t('top_up_bonus'),
                  _ => c.t('payment'),
                },
                flex: 5),
            _cell(rows[i]['type'] == 'sale' ? app.money((rows[i]['amount'] as num).toDouble()) : '', flex: 3, num: true),
            _cell(
                app.money(((rows[i]['type'] == 'sale' ? rows[i]['paid'] : rows[i]['amount']) as num?)?.toDouble() ?? 0),
                flex: 3,
                num: true),
          ]),
        ),
      pw.SizedBox(height: 14),
      pw.Row(children: [
        pw.Expanded(child: pw.SizedBox()),
        pw.SizedBox(
          width: 230,
          child: _total(p.balance >= 0 ? c.t('client_owes') : c.t('credit_balance'), app.money(p.balance.abs()), strong: true),
        ),
      ]),
    ],
  );
}

/// Opens a customer's statement in the preview, to print or share.
Future<void> printStatement(Party p) async =>
    previewPdf(await statementPdf(p), 'statement-${p.code ?? p.id}', title: tr('customer_statement'));

/// Every paper opens in the preview first; print or share from there.
Future<void> printPdf(Uint8List bytes, String name, {String? title}) => previewPdf(bytes, name, title: title);

Future<void> sharePdf(Uint8List bytes, String name) => Printing.sharePdf(bytes: bytes, filename: '$name.pdf');

/// The job card on A4, signed by the customer at check-in: the car, the
/// complaint, the inspection, the diagnosis and the work. With [estimate],
/// the paper is the estimate the customer approves, line by line.
Future<Uint8List> jobCardPdf(Job j, {bool estimate = false}) async {
  final client = j.partyId == null ? null : await Db.party(j.partyId!);
  final v = await Db.vehicle(j.vehicleId);
  final c = PrintContext(client, j.date);
  String t(String k) => c.t(k);
  final lines = j.items;
  final billed = estimate ? j.estimate : j.approvedTotal;
  final (tax, total) = app.applyTax(j.warranty && !estimate ? 0 : billed);
  pw.Widget section(String title, String text) => pw.Container(
        width: double.infinity,
        margin: const pw.EdgeInsets.only(bottom: 8),
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(title, style: _small),
          pw.Text(text.isEmpty ? '-' : text, style: _normal),
        ]),
      );
  final stateText = {'ok': t('insp_ok'), 'soon': t('insp_soon'), 'now': t('insp_now')};
  final stateColor = {
    'ok': const PdfColor.fromInt(0xFF2E7D32),
    'soon': const PdfColor.fromInt(0xFFEF6C00),
    'now': const PdfColor.fromInt(0xFFC62828),
  };
  final checked = [for (final p in inspectionPoints) if (j.inspection.containsKey(p)) p];
  return _page(
    c,
    t(estimate ? 'estimate' : 'job_card'),
    number: j.ticket,
    extra: [
      (t('plate'), v?.plate ?? j.plate ?? '-'),
      if ((v?.title ?? j.vehicleTitle ?? '').isNotEmpty) (t('vehicle'), v?.title ?? j.vehicleTitle!),
      if ((v?.vin ?? '').isNotEmpty) (t('vin'), v!.vin!),
      (t('mileage'), '${app.number(j.mileage)} ${t('km')}'),
      if (!estimate) (t('fuel_level'), '${j.fuel}/8'),
      if (j.promisedAt != null) (t('promised_at'), app.dateTime(j.promisedAt!)),
    ],
    signatures: pw.Padding(
      padding: const pw.EdgeInsets.only(top: 28),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(t(estimate ? 'estimate_approval' : 'authorise_work'), style: _small),
            pw.SizedBox(height: 26),
            pw.Container(width: 200, height: 0.8, color: PdfColors.grey600),
            pw.Text(t('customer_signature'), style: _small),
          ]),
        ),
        pw.Container(
          width: 110,
          height: 70,
          alignment: pw.Alignment.center,
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(40)),
          child: pw.Text(t('stamp'), style: _small),
        ),
      ]),
    ),
    (title) => [
      section(t('complaint'), j.complaint ?? ''),
      if (!estimate && checked.isNotEmpty) ...[
        pw.Text(t('inspection'), style: _bold),
        pw.SizedBox(height: 4),
        pw.Wrap(spacing: 6, runSpacing: 4, children: [
          for (final p in checked)
            pw.Container(
              width: 120,
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(3)),
              child: pw.Row(children: [
                pw.Container(width: 7, height: 7, decoration: pw.BoxDecoration(color: stateColor[j.inspection[p]], shape: pw.BoxShape.circle)),
                pw.SizedBox(width: 4),
                pw.Expanded(child: pw.Text(t('insp_$p'), style: const pw.TextStyle(fontSize: 8.5))),
                pw.Text(stateText[j.inspection[p]] ?? '', style: pw.TextStyle(fontSize: 7.5, color: stateColor[j.inspection[p]])),
              ]),
            ),
        ]),
        pw.SizedBox(height: 8),
      ],
      if (!estimate && (j.bodyNotes ?? '').isNotEmpty) section(t('body_notes'), j.bodyNotes!),
      if ((j.diagnosis ?? '').isNotEmpty) section(t('diagnosis'), j.diagnosis!),
      if (lines.isNotEmpty) ...[
        pw.Container(
          color: _accent,
          child: pw.Row(children: [
            _cell('#', flex: 1, style: _head),
            _cell(t('description'), flex: 7, style: _head),
            _cell(t('qty'), flex: 2, style: _head, num: true),
            _cell(t('unit_price'), flex: 3, style: _head, num: true),
            _cell(t('total'), flex: 3, style: _head, num: true),
            if (estimate) _cell(t('approve_short'), flex: 2, style: _head),
          ]),
        ),
        for (var i = 0; i < lines.length; i++)
          pw.Container(
            decoration: pw.BoxDecoration(
              color: i.isOdd ? _shade : null,
              border: const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
            ),
            child: pw.Row(children: [
              _cell('${i + 1}', flex: 1),
              _cell(
                  [
                    '${lines[i].name}${(lines[i].note ?? '').isEmpty ? '' : ' (${lines[i].note})'}',
                    '${c.t('kind_${lines[i].kind}')}'
                        '${lines[i].warrantyMonths > 0 || lines[i].warrantyKm > 0 ? ' · ${t('warranty')} ${warrantyText(lines[i].warrantyMonths, lines[i].warrantyKm, t: t)}' : ''}'
                        '${!estimate && !lines[i].approved ? ' · ${t('declined')}' : ''}',
                  ].join('\n'),
                  flex: 7),
              _cell(app.number(lines[i].qty), flex: 2, num: true),
              _cell(app.money(lines[i].price), flex: 3, num: true),
              _cell(app.money(lines[i].total), flex: 3, num: true),
              if (estimate) _cell('[   ]', flex: 2),
            ]),
          ),
        pw.SizedBox(height: 10),
        pw.Row(children: [
          pw.Expanded(
            child: j.warranty && !estimate ? pw.Text(t('warranty_job_note'), style: _bold) : pw.SizedBox(),
          ),
          pw.SizedBox(
            width: 230,
            child: pw.Column(children: [
              _total(t('parts'), app.money(lines.where((l) => l.kind == 'part' && (estimate || l.approved)).fold(0.0, (a, l) => a + l.total))),
              _total(t('labour'), app.money(lines.where((l) => l.kind == 'labour' && (estimate || l.approved)).fold(0.0, (a, l) => a + l.total))),
              if (tax > 0) _total(t('tax'), app.money(tax)),
              pw.SizedBox(height: 4),
              _total(t(estimate ? 'estimate_total' : 'total'), app.money(total), strong: true),
            ]),
          ),
        ]),
      ],
      if (estimate)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10),
          child: pw.Text(t('estimate_terms'), style: _small),
        ),
    ],
  );
}

Future<void> printJobCard(Job j, {bool estimate = false}) async => previewPdf(
    await jobCardPdf(j, estimate: estimate), '${estimate ? 'estimate' : 'job'}-${j.ticket}',
    title: '${tr(estimate ? 'estimate' : 'job_card')} #${j.ticket}');

/// A car's service history on A4: every invoice with its date, mileage and lines.
Future<Uint8List> historyPdf(Vehicle v) async {
  final client = v.partyId == null ? null : await Db.party(v.partyId!);
  final c = PrintContext(client, DateTime.now());
  final sales = <Sale>[];
  for (final s in await Db.sales(DateTime(2000), DateTime.now().add(const Duration(days: 1)), vehicleId: v.id)) {
    if (s.voided) continue;
    final full = await Db.sale(s.id!);
    if (full != null) sales.add(full);
  }
  return _page(
    c,
    c.t('service_history'),
    extra: [
      (c.t('plate'), v.plate),
      if (v.title.isNotEmpty) (c.t('vehicle'), v.title),
      if ((v.vin ?? '').isNotEmpty) (c.t('vin'), v.vin!),
      (c.t('mileage'), '${app.number(v.mileage)} ${c.t('km')}'),
    ],
    signatures: pw.SizedBox(),
    (title) => [
      if (sales.isEmpty) pw.Text(c.t('nothing'), style: _normal),
      for (final s in sales)
        pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 8),
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Row(children: [
              pw.Text('${app.date(s.date)}  ·  ${c.t('invoice')} #${s.ticket}', style: _bold),
              pw.Spacer(),
              if (s.mileage > 0) pw.Text('${app.number(s.mileage)} ${c.t('km')}', style: _bold),
            ]),
            for (final it in s.items)
              pw.Text(
                  '• ${it.name}${it.qty != 1 ? ' × ${app.number(it.qty)}' : ''}'
                  '${it.hasWarranty ? '  (${c.t('warranty')} ${warrantyText(it.warrantyMonths, it.warrantyKm, t: c.t)})' : ''}',
                  style: _normal),
          ]),
        ),
    ],
  );
}

Future<void> printHistory(Vehicle v) async =>
    previewPdf(await historyPdf(v), 'history-${Vehicle.plateKey(v.plate)}', title: tr('service_history'));
