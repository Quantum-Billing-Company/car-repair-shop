import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'app_state.dart';
import 'db.dart';
import 'models.dart';
import 'screens/pdf_preview.dart';
import 'escpos.dart';
import 'repair.dart';
import 'zatca.dart';

pw.Font? _font;

Future<pw.Font> cairoFont() async => _font ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo.ttf'));

pw.Font? _titleFont;

/// Lalezar for Arabic headings, Cairo otherwise.
Future<pw.Font> _title() async => app.lang == 'ar'
    ? _titleFont ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Lalezar-Regular.ttf'))
    : cairoFont();

PdfPageFormat _format() {
  switch (app.paperSize) {
    case '58':
      return PdfPageFormat.roll57;
    case 'a4':
      return PdfPageFormat.a4;
    default:
      return PdfPageFormat.roll80;
  }
}

pw.MemoryImage? logoImage() {
  if (app.logo.isEmpty) return null;
  try {
    return pw.MemoryImage(base64.decode(app.logo));
  } catch (_) {
    return null;
  }
}

/// A deduction: "- $ 1.00" left to right; "-1.00 ر.س" in Arabic, where a
/// separate minus sign ends up on the wrong side of the amount.
String _minus(double v) => app.rtl ? app.money(-v) : '- ${app.money(v)}';

/// A job card's number as a barcode: scanning it opens the job card.
String jobCode(int? id) => 'JOB${id ?? 0}';

/// An invoice's number as a barcode.
String invoiceCode(int? id) => 'INV${id ?? 0}';

/// A line's description: the item, its part number or note, and its warranty.
String itemText(SaleItem it, {String Function(String)? t}) {
  final tt = t ?? tr;
  return it.name +
      ((it.note ?? '').isEmpty ? '' : ' (${it.note})') +
      (it.hasWarranty ? ' - ${tt('warranty')} ${warrantyText(it.warrantyMonths, it.warrantyKm, t: tt)}' : '');
}

/// Builds the invoice receipt as a PDF sized for the chosen paper. [copies] prints it again for the shop, marked as such.
Future<Uint8List> receiptPdf(Sale s, {int copies = 1}) async {
  if (app.paperSize == 'a4') return invoiceA4Pdf(s);
  final font = await cairoFont();
  final title = await _title();
  final fmt = _format();
  final dir = app.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
  const small = pw.TextStyle(fontSize: 8);
  final bold = pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold);
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font));
  final logo = logoImage();
  // Phase 2: the QR signed when the order was saved; otherwise Phase 1.
  final signed = s.id == null || !app.zatcaEnabled ? null : await Db.zatcaDoc(s.id!, '388');
  final qr = signed?['qr'] as String? ??
      (app.zatcaEnabled ? zatcaQr(seller: app.storeName, vatNumber: app.taxNumber, sale: s) : null);

  pw.Widget row(String k, String v, {pw.TextStyle? st}) => pw.Row(children: [
        pw.Expanded(child: pw.Text(k, style: st ?? small)),
        pw.Text(v, style: st ?? small),
      ]);

  for (var copy = 0; copy < copies; copy++) {
    doc.addPage(pw.Page(
      pageFormat: fmt.copyWith(marginLeft: 6, marginRight: 6, marginTop: 8, marginBottom: 8),
      textDirection: dir,
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        if (logo != null)
          pw.Center(
            child: pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Image(logo, height: 48, fit: pw.BoxFit.contain),
            ),
          ),
        pw.Text(app.storeName.isEmpty ? tr('app') : app.storeName,
            textAlign: pw.TextAlign.center, style: pw.TextStyle(font: title, fontSize: 14)),
        if (app.storeAddress.isNotEmpty) pw.Text(app.storeAddress, textAlign: pw.TextAlign.center, style: small),
        if (app.storePhone.isNotEmpty) pw.Text(app.storePhone, textAlign: pw.TextAlign.center, style: small),
        if (app.taxNumber.isNotEmpty)
          pw.Text('${tr('tax_number')}: ${app.taxNumber}', textAlign: pw.TextAlign.center, style: small),
        if (app.zatcaEnabled) pw.Text(tr('simplified_tax_invoice'), textAlign: pw.TextAlign.center, style: bold),
        if (copies > 1)
          pw.Text(tr(copy == 0 ? 'customer_copy' : 'shop_copy'), textAlign: pw.TextAlign.center, style: small),
        pw.SizedBox(height: 4),
        row('${tr('invoice')} #${s.ticket}', app.dateTime(s.date), st: bold),
        if (s.jobId != null) row(tr('job_card'), '#${ticketOf(s.jobId)}'),
        if (s.partyName != null) row(tr('customer'), s.partyName!, st: bold),
        if ((s.partyPhone ?? '').isNotEmpty) row(tr('phone'), s.partyPhone!),
        // The car, big: the plate is how the workshop knows it.
        if ((s.plate ?? '').isNotEmpty)
          pw.Container(
            margin: const pw.EdgeInsets.only(top: 3),
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            decoration: pw.BoxDecoration(border: pw.Border.all(width: 1.2), borderRadius: pw.BorderRadius.circular(4)),
            child: pw.Column(children: [
              pw.Text(s.plate!, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
              if ((s.vehicleTitle ?? '').isNotEmpty) pw.Text(s.vehicleTitle!, style: small),
              if (s.mileage > 0) pw.Text('${tr('mileage')}: ${app.number(s.mileage)} ${tr('km')}', style: small),
            ]),
          ),
        if (s.voided) pw.Text(tr('voided'), textAlign: pw.TextAlign.center, style: bold),
        pw.Divider(thickness: 0.5),
        for (final it in s.items) ...[
          pw.Text(itemText(it), style: bold),
          row('${app.number(it.qty)} × ${app.money(it.price)}', app.money(it.total)),
        ],
        pw.Divider(thickness: 0.5),
        row(tr('subtotal'), app.money(s.subtotal)),
        if (s.discount > 0) row(tr('discount'), _minus(s.discount)),
        if (s.service > 0) row(tr('service'), app.money(s.service)),
        if (s.tax > 0) row(tr('tax'), app.money(s.tax)),
        row(tr('total'), app.money(s.total), st: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        row('${tr('paid')} (${tr(s.method)})', app.money(s.paid)),
        if (s.due > 0.004) row(tr('due'), app.money(s.due), st: bold),
        if ((s.note ?? '').isNotEmpty) ...[pw.SizedBox(height: 4), pw.Text(s.note!, style: small)],
        if (app.receiptFooter.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          pw.Text(app.receiptFooter, textAlign: pw.TextAlign.center, style: small),
        ],
        pw.SizedBox(height: 6),
        pw.BarcodeWidget(barcode: pw.Barcode.code128(), data: invoiceCode(s.id), height: 30, drawText: false),
        if (qr != null) ...[
          pw.SizedBox(height: 6),
          pw.Center(
            child: pw.BarcodeWidget(
              barcode: pw.Barcode.qrCode(),
              data: qr,
              // The signed Phase 2 code holds much more data: print it larger.
              width: signed != null ? 130 : 90,
              height: signed != null ? 130 : 90,
            ),
          ),
        ],
      ]),
    ));
  }
  return doc.save();
}

/// The key tag hung on the car's key: the job card number, the plate and
/// the car, the customer, the bay and a barcode that opens the job card.
/// On the receipt roll or on a 50 x 30 mm label.
Future<Uint8List> keyTagPdf(Job j) async {
  final font = await cairoFont();
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font));
  final dir = app.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
  final label = app.tagPaper == 'label';
  final fmt = label
      ? const PdfPageFormat(50 * PdfPageFormat.mm, 30 * PdfPageFormat.mm, marginAll: 2 * PdfPageFormat.mm)
      : _format().copyWith(marginLeft: 6, marginRight: 6, marginTop: 4, marginBottom: 4, height: 42 * PdfPageFormat.mm);
  doc.addPage(pw.Page(
    pageFormat: fmt,
    textDirection: dir,
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Row(children: [
        pw.Text('#${j.ticket}', style: pw.TextStyle(fontSize: label ? 12 : 15, fontWeight: pw.FontWeight.bold)),
        pw.Spacer(),
        if (j.urgent) pw.Text('${tr('urgent')}  ', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
        if ((j.bay ?? '').isNotEmpty) pw.Text(j.bay!, style: pw.TextStyle(fontSize: label ? 9 : 11, fontWeight: pw.FontWeight.bold)),
      ]),
      pw.Text(j.plate ?? '', maxLines: 1, style: pw.TextStyle(fontSize: label ? 11 : 14, fontWeight: pw.FontWeight.bold)),
      pw.Text([j.vehicleTitle ?? '', j.partyName ?? ''].where((x) => x.isNotEmpty).join(' · '),
          maxLines: 1, style: const pw.TextStyle(fontSize: 7.5)),
      if (j.promisedAt != null && !label) pw.Text(app.dateTime(j.promisedAt!), style: const pw.TextStyle(fontSize: 7)),
      pw.Spacer(),
      pw.BarcodeWidget(barcode: pw.Barcode.code128(), data: jobCode(j.id), height: label ? 14 : 18, drawText: false),
    ]),
  ));
  return doc.save();
}

/// The full invoice on an A4 page, whatever the receipt paper: store and
/// customer details, an items table, totals and the ZATCA QR code.
Future<Uint8List> invoiceA4Pdf(Sale s) async {
  final font = await cairoFont();
  final title = await _title();
  final logo = logoImage();
  final customer = s.partyId == null ? null : await Db.party(s.partyId!);
  final signed = s.id == null || !app.zatcaEnabled ? null : await Db.zatcaDoc(s.id!, '388');
  final qr = signed?['qr'] as String? ??
      (app.zatcaEnabled ? zatcaQr(seller: app.storeName, vatNumber: app.taxNumber, sale: s) : null);
  final heading = app.zatcaEnabled
      ? tr('simplified_tax_invoice')
      : (s.tax > 0 ? tr('tax_invoice') : tr('invoice'));

  const accent = PdfColor.fromInt(0xFF7F1D1D);
  const line = PdfColor.fromInt(0xFFE3D6D6);
  const shade = PdfColor.fromInt(0xFFF8F3F3);
  const small = pw.TextStyle(fontSize: 9, color: PdfColors.grey700);
  const normal = pw.TextStyle(fontSize: 10);
  const bold = pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold);
  // Wider word gaps: Arabic words such as "سعر الوحدة" otherwise run together.
  const head = pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white, wordSpacing: 1.8);

  pw.Widget cell(String text, {int flex = 2, pw.TextStyle? style, bool num = false}) => pw.Expanded(
        flex: flex,
        child: pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          child: pw.Text(text, style: style ?? normal, textAlign: num ? pw.TextAlign.end : pw.TextAlign.start),
        ),
      );

  pw.Widget itemRow(List<String> c, {pw.TextStyle? style, PdfColor? color}) => pw.Container(
        decoration: pw.BoxDecoration(
          color: color,
          border: const pw.Border(bottom: pw.BorderSide(color: line, width: 0.5)),
        ),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          cell(c[0], flex: 1, style: style),
          cell(c[1], flex: 8, style: style),
          cell(c[2], flex: 2, style: style, num: true),
          cell(c[3], flex: 3, style: style, num: true),
          cell(c[4], flex: 3, style: style, num: true),
        ]),
      );

  pw.Widget total(String k, String v, {bool strong = false}) => pw.Container(
        padding: pw.EdgeInsets.symmetric(horizontal: 8, vertical: strong ? 6 : 3),
        color: strong ? accent : null,
        child: pw.Row(children: [
          pw.Expanded(child: pw.Text(k, style: strong ? head.copyWith(fontSize: 11, wordSpacing: 1) : normal)),
          pw.Text(v, style: strong ? head.copyWith(fontSize: 11, wordSpacing: 1) : normal),
        ]),
      );

  pw.Widget info(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 2),
        child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
          pw.Text('$k: ', style: small),
          pw.Text(v, style: bold),
        ]),
      );

  final store = app.storeName.isEmpty ? tr('app') : app.storeName;
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font), title: '$heading ${s.id}');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 30),
    textDirection: app.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    footer: (ctx) => pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: line, width: 0.5))),
      child: pw.Row(children: [
        pw.Expanded(child: pw.Text(app.receiptFooter, style: small)),
        // Word and numbers apart: mixed in one Arabic text, the spaces collapse.
        pw.Text(tr('page'), style: small),
        pw.SizedBox(width: 4),
        pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: small, textDirection: pw.TextDirection.ltr),
      ]),
    ),
    build: (_) => [
      // Store on one side, the invoice title and number on the other, and
      // the logo centred between them.
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(store, style: pw.TextStyle(font: title, fontSize: 20, color: accent)),
            if (app.storeNameAlt.isNotEmpty) pw.Text(app.storeNameAlt, style: bold.copyWith(color: accent)),
            if (app.storeAddress.isNotEmpty) pw.Text(app.storeAddress, style: small),
            if (app.storePhone.isNotEmpty) pw.Text(app.storePhone, style: small),
            if (app.taxNumber.isNotEmpty) pw.Text('${tr('tax_number')}: ${app.taxNumber}', style: small),
          ]),
        ),
        if (logo != null)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12),
            child: pw.Image(logo, height: 80, width: 140, fit: pw.BoxFit.contain),
          )
        else
          pw.SizedBox(width: 20),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text(heading, style: pw.TextStyle(font: title, fontSize: 22, color: accent)),
            pw.SizedBox(height: 6),
            info(tr('invoice'), '#${s.id}'),
            info(tr('date'), app.dateTime(s.date)),
            info(tr('method'), tr(s.method)),
            if (s.jobId != null) info(tr('job_card'), '#${ticketOf(s.jobId)}'),
            if ((s.plate ?? '').isNotEmpty) info(tr('plate'), s.plate!),
            if ((s.vehicleTitle ?? '').isNotEmpty) info(tr('vehicle'), s.vehicleTitle!),
            if (s.mileage > 0) info(tr('mileage'), '${app.number(s.mileage)} ${tr('km')}'),
            if (s.staffName != null && app.multiStaff) info(tr('advisor'), s.staffName!),
            if (s.voided)
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 6),
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.red, width: 1.5)),
                child: pw.Text(tr('voided'), style: pw.TextStyle(fontSize: 14, color: PdfColors.red)),
              ),
          ]),
        ),
      ]),
      pw.SizedBox(height: 14),
      pw.Container(height: 2, color: accent),
      pw.SizedBox(height: 12),
      // Bill to.
      pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(color: shade, borderRadius: pw.BorderRadius.circular(4)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(tr('bill_to'), style: small),
          pw.Text(customer?.name ?? s.partyName ?? tr('walk_in'), style: bold.copyWith(fontSize: 12)),
          if ((customer?.vatNo ?? '').isNotEmpty) pw.Text('${tr('vat_number')}: ${customer!.vatNo}', style: normal),
          if ((customer?.crNo ?? '').isNotEmpty) pw.Text('${tr('cr_no')}: ${customer!.crNo}', style: normal),
          if ((customer?.contact ?? '').isNotEmpty)
            pw.Text('${tr('contact_person')}: ${customer!.contact}', style: normal),
          if ((customer?.phone ?? '').isNotEmpty) pw.Text('${tr('phone')}: ${customer!.phone}', style: normal),
          if ((customer?.email ?? '').isNotEmpty) pw.Text('${tr('email')}: ${customer!.email}', style: normal),
          if ((customer?.address ?? '').isNotEmpty) pw.Text('${tr('address')}: ${customer!.address}', style: normal),
        ]),
      ),
      pw.SizedBox(height: 14),
      // Items: rows of a Row, since pw.Table does not follow right-to-left.
      itemRow(['#', tr('description'), tr('qty'), tr('unit_price'), tr('total')], style: head, color: accent),
      for (var i = 0; i < s.items.length; i++)
        itemRow([
          '${i + 1}',
          itemText(s.items[i]),
          app.number(s.items[i].qty),
          app.money(s.items[i].price),
          app.money(s.items[i].total),
        ], color: i.isOdd ? shade : null),
      pw.SizedBox(height: 14),
      // Note and QR on one side, totals on the other.
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            if ((s.note ?? '').isNotEmpty) ...[
              pw.Text(tr('note'), style: small),
              pw.Text(s.note!, style: normal),
              pw.SizedBox(height: 10),
            ],
            if (qr != null)
              pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: qr, width: 120, height: 120)
            else
              pw.BarcodeWidget(
                  barcode: pw.Barcode.code128(), data: invoiceCode(s.id), width: 140, height: 32, drawText: false),
          ]),
        ),
        pw.SizedBox(width: 20),
        pw.SizedBox(
          width: 230,
          child: pw.Column(children: [
            total(tr('subtotal'), app.money(s.subtotal)),
            if (s.discount > 0) total(tr('discount'), _minus(s.discount)),
            if (s.service > 0) total(tr('service'), app.money(s.service)),
            if (s.tax > 0)
              total(app.taxRate > 0 ? '${tr('tax')} (${app.number(app.taxRate)}%)' : tr('tax'), app.money(s.tax)),
            pw.SizedBox(height: 4),
            total(tr('total'), app.money(s.total), strong: true),
            pw.SizedBox(height: 4),
            total('${tr('paid')} (${tr(s.method)})', app.money(s.paid)),
            if (s.due > 0.004) total(tr('due'), app.money(s.due)),
          ]),
        ),
      ]),
    ],
  ));
  return doc.save();
}

Future<void> printInvoiceA4(Sale s) async {
  await previewPdf(await invoiceA4Pdf(s), 'invoice-${s.id}', title: '${tr('invoice')} #${s.id}');
}

/// Shares a generic A4 report.
/// Opens a generic A4 report in the preview, to print or share.
Future<void> sharePdfReport(String title, List<(String, List<(String, String)>)> sections) async {
  await previewPdf(await reportPdf(title, sections), 'report', title: title);
}

/// A generic A4 report: a title and sections of (label, value) rows.
Future<Uint8List> reportPdf(String title, List<(String, List<(String, String)>)> sections) async {
  final font = await cairoFont();
  final titleFont = await _title();
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font));
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    textDirection: app.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    header: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text(app.storeName.isEmpty ? tr('app') : app.storeName,
          style: pw.TextStyle(font: titleFont, fontSize: 18)),
      pw.Text(title, style: const pw.TextStyle(fontSize: 12)),
      pw.SizedBox(height: 8),
    ]),
    build: (_) => [
      for (final s in sections) ...[
        pw.Container(
          color: PdfColors.blue50,
          padding: const pw.EdgeInsets.all(4),
          child: pw.Text(s.$1, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        ),
        for (final r in s.$2)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 4),
            child: pw.Row(children: [pw.Expanded(child: pw.Text(r.$1)), pw.Text(r.$2)]),
          ),
        pw.SizedBox(height: 10),
      ],
    ],
  ));
  return doc.save();
}

/// Opens the receipt in the preview; [direct] sends it straight to the
/// printer (after a new invoice): the network receipt printer when one is set,
/// otherwise the system printer.
Future<void> printReceipt(Sale s, {bool direct = false}) async {
  final copies = direct ? app.printCopies : 1;
  final bytes = await receiptPdf(s, copies: copies);
  if (direct) {
    await printDirect(bytes, 'invoice-${s.id}', format: _format(), drawer: s.method == 'cash' && s.paid > 0);
    return;
  }
  await previewPdf(bytes, 'invoice-${s.id}', title: '${tr('invoice')} #${s.ticket}', format: _format());
}

/// The key tag of [j]: previewed, or sent straight to the printer.
Future<void> printKeyTag(Job j, {bool direct = false}) async {
  final bytes = await keyTagPdf(j);
  final label = app.tagPaper == 'label';
  final fmt = label ? const PdfPageFormat(50 * PdfPageFormat.mm, 30 * PdfPageFormat.mm) : _format();
  if (direct) {
    await printDirect(bytes, 'key-${j.id}', format: fmt, label: label);
    return;
  }
  await previewPdf(bytes, 'key-${j.id}', title: '${tr('key_tag')} #${j.ticket}', format: fmt);
}

/// Sends [bytes] to the network receipt printer when one is set (and the
/// paper is a roll), otherwise to the system printer.
Future<void> printDirect(Uint8List bytes, String name,
    {required PdfPageFormat format, bool drawer = false, bool label = false}) async {
  if (app.printerHost.isNotEmpty && app.paperSize != 'a4' && !label) {
    await EscPos.printPdf(bytes,
        host: app.printerHost, port: app.printerPort, dots: app.paperSize == '58' ? 384 : 576, openDrawer: drawer && app.get('cash_drawer') == '1');
    return;
  }
  await Printing.layoutPdf(onLayout: (_) async => bytes, name: name, format: format);
}

Future<void> shareReceipt(Sale s) async {
  await Printing.sharePdf(bytes: await receiptPdf(s), filename: 'invoice-${s.id}.pdf');
}
