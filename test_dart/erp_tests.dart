// Run from the project root: dart run test_dart/erp_tests.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../lib/core/export/export_table.dart';
import '../lib/features/banking/domain/reconcile.dart';
import '../lib/features/einvoice/domain/tax.dart';

int fails = 0;
void check(String name, bool ok) {
  if (!ok) fails++;
  print('${ok ? 'PASS' : 'FAIL'}  $name');
}

bool near(double a, double b, [double e = 1e-6]) => (a - b).abs() < e;

Future<void> main() async {
  // ---------------- tax engine
  const vat = TaxRule('T1', 'V009', 14, 'VAT');
  const wht = TaxRule('T4', 'W002', 1, 'WHT');
  const l1 = InvoiceLine(description: 'خرسانة C30', qty: 10, unitPrice: 1000, itemCode: 'EG-123456789-C30', taxes: [vat, wht]);
  check('line net 10000', near(l1.netTotal, 10000));
  check('line total = net + 14% - 1% = 11300', near(l1.total, 11300));
  const l2 = InvoiceLine(description: 'نقل', qty: 1, unitPrice: 500, discountRate: 10, itemCode: 'EG-123456789-T', taxes: [vat]);
  check('discount 10% -> net 450', near(l2.netTotal, 450) && near(l2.discount, 50));
  final t = computeTotals([l1, l2], extraDiscount: 13);
  check('totals vat = 1400 + 63', near(t.vat, 1463));
  check('totals withholding 100', near(t.withholding, 100));
  check('totals amount = 11300 + 513 - 13', near(t.totalAmount, 11800));
  check('line json round trip', near(InvoiceLine.fromJson(jsonDecode(jsonEncode(l1.toJson())) as Map).total, l1.total));

  // ---------------- ETA document
  const issuer = EtaParty(
      type: 'B',
      id: '123456789',
      name: 'شركة الخرسانة',
      address: EtaAddress(governate: 'Cairo', regionCity: 'Nasr City', street: 'Abbas El Akkad', buildingNumber: '10'));
  const receiver = EtaParty(
      type: 'B',
      id: '987654321',
      name: 'مقاولات النيل',
      address: EtaAddress(governate: 'Giza', regionCity: 'Dokki', street: 'Tahrir', buildingNumber: '5'));
  final doc = buildEtaDocument(
      issuer: issuer,
      receiver: receiver,
      documentType: 'i',
      issuedAt: DateTime.utc(2026, 11, 29, 8, 5, 9),
      internalId: 'INV-1',
      activityCode: '2395',
      lines: [l1, l2],
      extraDiscount: 13);
  check('ETA date format', doc['dateTimeIssued'] == '2026-11-29T08:05:09Z');
  check('ETA type upper-cased', doc['documentType'] == 'I');
  check('ETA issuer has branchID, receiver does not',
      (doc['issuer'] as Map)['address'].containsKey('branchID') && !(doc['receiver'] as Map)['address'].containsKey('branchID'));
  check('ETA tax totals', (doc['taxTotals'] as List).length == 2);
  check('valid document has no errors', validateEtaDocument(doc).isEmpty);

  final bad = buildEtaDocument(
      issuer: const EtaParty(type: 'B', id: '12', name: 'x'),
      receiver: const EtaParty(type: 'P', id: '', name: 'فرد'),
      documentType: 'C',
      issuedAt: DateTime.utc(2026),
      internalId: 'X',
      activityCode: '23',
      lines: [const InvoiceLine(description: 'خرسانة', qty: 60, unitPrice: 1000, taxes: [vat])]);
  final errs = validateEtaDocument(bad);
  check('bad RIN reported', errs.any((e) => e.contains('9 أرقام')));
  check('activity code reported', errs.any((e) => e.contains('كود النشاط')));
  check('person >= 50k needs national id', errs.any((e) => e.contains('الرقم القومي')));
  check('missing item code reported', errs.any((e) => e.contains('كود الصنف')));
  check('credit note needs reference', errs.any((e) => e.contains('UUID')));

  // canonical serialization (ETA algorithm)
  check('serialize scalar', etaSerialize({'a': 1}) == '"A""1"');
  check('serialize nested + array',
      etaSerialize({'x': {'y': 'z'}, 'l': [{'k': 1}, {'k': 2}]}) == '"X""Y""z""L""L""K""1""L""K""2"');
  check('serialize skips signatures', etaSerialize({'a': 'b', 'signatures': [1]}) == '"A""b"');
  check('hash is 64 hex', RegExp(r'^[0-9a-f]{64}$').hasMatch(etaHash(doc)));
  check('hash is stable', etaHash(doc) == etaHash(jsonDecode(jsonEncode(doc)) as Map<String, dynamic>));
  check('public url', etaPublicUrl('U', 'L').endsWith('/print/documents/U/share/L'));

  // VAT return
  final s = vatSummary([
    {'status': 'issued', 'documentType': 'I', 'totals': {'vat': 1400, 'withholding': 100, 'netAmount': 10000}},
    {'status': 'issued', 'documentType': 'C', 'totals': {'vat': 140, 'withholding': 10, 'netAmount': 1000}},
    {'status': 'draft', 'documentType': 'I', 'totals': {'vat': 999}},
  ], [
    {'net': 5000, 'vat': 700},
  ]);
  check('VAT output net of credit note', near(s.outputVat, 1260) && s.invoices == 1 && s.creditNotes == 1);
  check('VAT payable = 1260 - 700', near(s.netPayable, 560));
  check('withholding deducted', near(s.withholdingDeducted, 90));

  // ---------------- bank statement + reconciliation
  final csv = parseCsv('﻿التاريخ,البيان,مدين,دائن,المرجع\r\n'
      '29/11/2026,"تحويل من عميل, النيل",,"11,800.00",TRX-55\r\n'
      '30/11/2026,مصاريف بنكية,25,,\r\n'
      '01/12/2026,شيك 1001,5000,,1001\r\n'
      ',,,,\r\n');
  check('csv parse quoted comma', csv.length == 4 && csv[1][1] == 'تحويل من عميل, النيل');
  final st = parseStatement(csv);
  check('statement lines parsed', st.error == null && st.lines.length == 3);
  check('credit positive, debit negative', near(st.lines[0].amount, 11800) && near(st.lines[1].amount, -25));
  check('date day-first', st.lines[0].date == DateTime(2026, 11, 29));
  check('amount formats', parseAmount('(1,200.5)') == -1200.5 && parseAmount('٣٠٠٫٥') == 300.5 && parseAmount('50 DR') == -50);
  check('excel serial date', parseDate('46355') == DateTime(2026, 11, 29));
  check('iso date', parseDate('2026-11-29 10:00') == DateTime(2026, 11, 29));
  check('unknown columns -> error', parseStatement([['a', 'b']]).error != null);

  final r = autoReconcile(st.lines, [
    BookEntry(id: 'b1', date: DateTime(2026, 11, 28), amount: 11800, reference: 'TRX-55'),
    BookEntry(id: 'b2', date: DateTime(2026, 11, 29), amount: 11800),
    BookEntry(id: 'b3', date: DateTime(2026, 12, 1), amount: -5000, reference: '1001'),
    BookEntry(id: 'b4', date: DateTime(2026, 10, 1), amount: -25),
  ]);
  check('reference wins over closer date', r.matches.any((m) => m.line.id == 'L1' && m.entry.id == 'b1'));
  check('cheque matched', r.matches.any((m) => m.entry.id == 'b3'));
  check('far date not matched', r.unmatchedLines.length == 1 && r.unmatchedLines.first.id == 'L2');
  check('unmatched book entries', r.unmatchedEntries.map((e) => e.id).toSet().containsAll(['b2', 'b4']));

  // ---------------- export
  final table = ExportTable(
    title: 'العملاء',
    company: 'شركة الخرسانة',
    columns: const [ExportColumn('الاسم'), ExportColumn('الرصيد', numeric: true), ExportColumn('التاريخ')],
    rows: [
      ['النيل', 1500.5, DateTime(2026, 11, 29)],
      ['الدلتا "الكبرى"', 200, null],
    ],
    totals: const ['الإجمالي', 1700.5, null],
  );
  final csvBytes = toCsv(table);
  final csvOut = utf8.decode(csvBytes);
  check('csv has UTF-8 BOM bytes', csvBytes[0] == 0xEF && csvBytes[1] == 0xBB && csvBytes[2] == 0xBF);
  check('csv escapes quotes', csvOut.contains('"الدلتا ""الكبرى"""'));
  final xlsx = toExcel(table);
  check('xlsx is a zip', xlsx.length > 1000 && xlsx[0] == 0x50 && xlsx[1] == 0x4B);
  final reg = ByteData.sublistView(File('assets/fonts/Cairo-400.ttf').readAsBytesSync());
  final bold = ByteData.sublistView(File('assets/fonts/Cairo-700.ttf').readAsBytesSync());
  final pdf = await toPdf(table, regular: reg, bold: bold);
  check('pdf header', utf8.decode(pdf.sublist(0, 5), allowMalformed: true) == '%PDF-');
  check('file stem keeps Arabic', table.fileStem.startsWith('العملاء_'));

  print(fails == 0 ? 'ALL PASSED' : '$fails FAILED');
  if (fails > 0) exit(1);
}
