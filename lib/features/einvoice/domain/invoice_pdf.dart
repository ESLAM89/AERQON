// Pure Dart: Arabic tax invoice PDF with the ETA QR code.
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'tax.dart';

class InvoicePdfData {
  const InvoicePdfData({
    required this.number,
    required this.documentType,
    required this.date,
    required this.company,
    required this.companyTaxId,
    required this.companyAddress,
    required this.customer,
    required this.customerTaxId,
    required this.customerAddress,
    required this.lines,
    required this.totals,
    this.etaUuid = '',
    this.qrData = '',
    this.notes = '',
    this.commercialRegister = '',
  });
  final String number, documentType, company, companyTaxId, companyAddress, customer, customerTaxId, customerAddress;
  final String etaUuid, qrData, notes, commercialRegister;
  final DateTime date;
  final List<InvoiceLine> lines;
  final InvoiceTotals totals;
}

String docTitle(String type) => switch (type) {
      'C' => 'إشعار دائن (خصم)',
      'D' => 'إشعار مدين (إضافة)',
      _ => 'فاتورة ضريبية',
    };

Future<Uint8List> invoicePdf(InvoicePdfData d, {required ByteData regular, required ByteData bold}) async {
  final f = NumberFormat('#,##0.00', 'en_US');
  const navy = PdfColor.fromInt(0xFF1E3A5F);
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: pw.Font.ttf(regular), bold: pw.Font.ttf(bold)), title: d.number);
  String two(int v) => v.toString().padLeft(2, '0');
  final date = '${d.date.year}/${two(d.date.month)}/${two(d.date.day)}';

  pw.Widget party(String title, String name, String tax, String address) => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: .6), borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(title, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
            pw.Text(name, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
            if (tax.isNotEmpty) pw.Text('رقم التسجيل الضريبي / الهوية: $tax', style: const pw.TextStyle(fontSize: 9)),
            if (address.isNotEmpty) pw.Text(address, style: const pw.TextStyle(fontSize: 9)),
          ]),
        ),
      );

  pw.Widget total(String label, double v, {bool strong = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(children: [
          pw.Expanded(child: pw.Text(label, style: pw.TextStyle(fontSize: strong ? 11 : 10, fontWeight: strong ? pw.FontWeight.bold : null))),
          pw.Text(f.format(v), style: pw.TextStyle(fontSize: strong ? 12 : 10, fontWeight: strong ? pw.FontWeight.bold : null)),
        ]),
      );

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    textDirection: pw.TextDirection.rtl,
    margin: const pw.EdgeInsets.all(28),
    build: (ctx) => [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(d.company, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: navy)),
            if (d.commercialRegister.isNotEmpty) pw.Text('سجل تجاري: ${d.commercialRegister}', style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 6),
            pw.Text(docTitle(d.documentType), style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
            pw.Text('رقم: ${d.number}    التاريخ: $date', style: const pw.TextStyle(fontSize: 10)),
            if (d.etaUuid.isNotEmpty) pw.Text('الرقم الإلكتروني (ETA): ${d.etaUuid}', style: const pw.TextStyle(fontSize: 8)),
          ]),
        ),
        if (d.qrData.isNotEmpty)
          pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: d.qrData, width: 92, height: 92, drawText: false),
      ]),
      pw.SizedBox(height: 12),
      pw.Row(children: [
        party('البائع', d.company, d.companyTaxId, d.companyAddress),
        pw.SizedBox(width: 10),
        party('المشتري', d.customer, d.customerTaxId, d.customerAddress),
      ]),
      pw.SizedBox(height: 12),
      pw.TableHelper.fromTextArray(
        headers: ['#', 'الصنف', 'الكود', 'الكمية', 'الوحدة', 'السعر', 'الخصم', 'الصافي', 'الضرائب', 'الإجمالي'],
        data: [
          for (var i = 0; i < d.lines.length; i++)
            [
              '${i + 1}',
              d.lines[i].description,
              d.lines[i].itemCode,
              f.format(d.lines[i].qty),
              d.lines[i].unitType,
              f.format(d.lines[i].unitPrice),
              f.format(d.lines[i].discount),
              f.format(d.lines[i].netTotal),
              d.lines[i].taxes.map((t) => '${t.type} ${t.rate.toStringAsFixed(t.rate % 1 == 0 ? 0 : 2)}%').join(' '),
              f.format(d.lines[i].total),
            ],
        ],
        headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 8.5),
        headerDecoration: const pw.BoxDecoration(color: navy),
        cellStyle: const pw.TextStyle(fontSize: 8.5),
        headerAlignment: pw.Alignment.center,
        cellAlignment: pw.Alignment.center,
        border: pw.TableBorder.all(color: PdfColors.grey300, width: .5),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 4),
      ),
      pw.SizedBox(height: 10),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: d.notes.isEmpty ? pw.SizedBox() : pw.Text('ملاحظات: ${d.notes}', style: const pw.TextStyle(fontSize: 9)),
        ),
        pw.SizedBox(width: 16),
        pw.SizedBox(
          width: 220,
          child: pw.Column(children: [
            total('إجمالي المبيعات', d.totals.salesTotal),
            total('الخصومات', d.totals.discountTotal),
            total('الصافي', d.totals.netAmount),
            total('ضريبة القيمة المضافة', d.totals.vat),
            if (d.totals.withholding > 0) total('خصم من المنبع (-)', d.totals.withholding),
            if (d.totals.extraDiscount > 0) total('خصم إضافي (-)', d.totals.extraDiscount),
            pw.Divider(color: navy),
            total('الإجمالي المستحق', d.totals.totalAmount, strong: true),
          ]),
        ),
      ]),
      pw.SizedBox(height: 18),
      pw.Text(
          d.etaUuid.isEmpty
              ? 'مستند غير مُرسل بعد لمنظومة الفاتورة الإلكترونية.'
              : 'هذا المستند مسجل بمنظومة الفاتورة الإلكترونية - مصلحة الضرائب المصرية. امسح رمز QR للتحقق.',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
    ],
  ));
  return doc.save();
}
