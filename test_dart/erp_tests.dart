// ignore_for_file: avoid_print
// Run from the project root: dart run test_dart/erp_tests.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart' as xl;

import 'package:aerqon/core/export/branded_pdf.dart';
import 'package:aerqon/core/export/export_table.dart';
import 'package:aerqon/features/lab/domain/cube.dart';
import 'package:aerqon/features/costing/domain/costing.dart';
import 'package:aerqon/features/accounting/domain/ledger.dart';
import 'package:aerqon/features/batching/domain/batch_report.dart';
import 'package:aerqon/core/backup/backup_codec.dart';
import 'package:aerqon/features/exchange/domain/exchange.dart';
import 'package:aerqon/features/banking/domain/reconcile.dart';
import 'package:aerqon/features/einvoice/domain/tax.dart';
import 'package:aerqon/core/import/sheet_reader.dart' as sheet;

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
  check('whole numbers normalized to ints', (doc['taxTotals'] as List).every((t) => (t as Map)['amount'] is int || (t['amount'] as num) % 1 != 0));
  // Shared fixture with the Node signing gateway: both sides must produce the same canonical hash.
  final fixture = File('gateway/test/fixtures/eta_document.json');
  if (Platform.environment['WRITE_ETA_FIXTURE'] == '1') {
    fixture.writeAsStringSync(const JsonEncoder.withIndent('  ').convert({'hash': etaHash(doc), 'serialized': etaSerialize(doc), 'document': doc}));
  }
  if (fixture.existsSync()) {
    final fx = jsonDecode(fixture.readAsStringSync()) as Map;
    check('gateway fixture hash matches Dart', fx['hash'] == etaHash((fx['document'] as Map).cast<String, dynamic>()));
  }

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

  // ---------------- cube test report (numbers from the Masaya sheet of 19-Oct-2026)
  const calc = CubeCalc();
  check('cube strength 882 kN -> 399.5', calc.strength(882) == 399.5);
  check('cube strength 1097 kN -> 496.9', calc.strength(1097) == 496.9);
  check('cube strength 798 kN -> 361.5', calc.strength(798) == 361.5);
  check('unit weight 7953 g -> 2.36', calc.unitWeight(7953) == 2.36);
  final cubes = [
    for (final (w, k) in [(7953.0, 882.0), (7999.0, 1097.0), (8031.0, 845.0), (8065.0, 798.0), (8070.0, 997.0)])
      CubeSample(id: '${w.toInt()}', weightG: w, readingKn: k),
  ];
  check('average of the five cubes = 418.5', calc.average(cubes) == 418.5);
  check('percentage 426.4 / 300 = 142.1%', calc.percentage(426.4, 300) == 142.1);
  check('age 17-Sep -> 19-Oct = 32 days', cubeAge(DateTime(2026, 9, 17), DateTime(2026, 10, 19)) == 32);
  check('lab date format', labDate(DateTime(2026, 10, 19)) == '19-Oct-2026');
  check('cube json round trip', CubeSample.fromJson(cubes.first.toJson()).readingKn == 882);

  const brand = Branding(name: 'مسايا للخرسانة الجاهزة', nameEn: 'Masaya', address: '10th of Ramadan City,\nDevelopers Zone', phones: '01022250472', email: 'x@y.com', labStampText: 'مسايا كونكريت');
  final rep = await cubeReportPdf(
      CubeReportDoc(number: 'CR-1', testDate: DateTime(2026, 10, 19), castDate: DateTime(2026, 9, 21), cubes: cubes, grade: 300, mixStrength: 300, project: 'مصنع القناوي', element: 'أعمدة عنبر الإنتاج', managerName: 'Mohamed Hessen'),
      brand, regular: reg, bold: bold);
  check('cube report pdf', utf8.decode(rep.sublist(0, 5), allowMalformed: true) == '%PDF-');
  final qt = await quotationPdf(
      QuotationDoc(number: 'QT-1', date: DateTime(2026, 11, 9), customer: 'مقاولات النيل', signerName: 'عمرو علاء',
          rows: const [QuotationRow(180, 250, 2100), QuotationRow(200, 300, 2300), QuotationRow(250, 350, 2500), QuotationRow(300, 400, 2700)]),
      brand, regular: reg, bold: bold);
  check('quotation pdf', utf8.decode(qt.sublist(0, 5), allowMalformed: true) == '%PDF-');
  check('9 default quotation notes', kQuotationNotes.length == 9);
  File('/tmp/claude-0/-home-user-AERQON/a94c85d3-b615-5c15-b4fb-08e992f5a46d/scratchpad/quotation.pdf').writeAsBytesSync(qt);
  File('/tmp/claude-0/-home-user-AERQON/a94c85d3-b615-5c15-b4fb-08e992f5a46d/scratchpad/cube.pdf').writeAsBytesSync(rep);

  print(fails == 0 ? 'ALL PASSED' : '$fails FAILED');
  // ---------------- cost of 1 m3 (numbers from the "اسلام تكاليف" workbook)
  final cm = CostModel.template();
  check('sand 720kg/1.55 x 100 = 46.45', near(cm.mix[0].cost, 46.4516129, 1e-4));
  check('gravel 1150kg/1.45 x 320 = 253.79', near(cm.mix[1].cost, 253.7931034, 1e-4));
  check('cement 0.25t x 3850 = 962.5', near(cm.mix[3].cost, 962.5));
  check('water 200kg x 75 = 15', near(cm.mix[4].cost, 15));
  check('admixture 2kg/1.16 x 25 = 43.10', near(cm.mix[5].cost, 43.1034483, 1e-4));
  check('materials per m3 = 1320.85', near(cm.materialsCost, 1320.8481646, 1e-4));
  check('running cost = 386', near(cm.runningCost, 386));
  check('price per m3 = 1856.85', near(cm.sellingPrice, 1856.8481646, 1e-4));
  check('yield = 2322 / 2.4 / 1000 = 0.9675', near(cm.yieldM3, 0.9675));
  check('cost model round trip', near(CostModel.from(cm.toMap()).sellingPrice, cm.sellingPrice));

  // ---------------- daily average cost (sheet "1" of the daily workbook, 1-Apr-2021)
  final day = DailyCost(
    dieselPrice: 21.25,
    mixers: [MixerRow(dieselL: 100, rent: 4200, trips: 8, m3: 72), MixerRow(dieselL: 50, rent: 4200, trips: 5, m3: 45), MixerRow(dieselL: 50, rent: 4200, trips: 5, m3: 45)],
    pumps: [PumpRow(name: 'مضخه 47', dieselL: 100, m3: 162, rent: 16000)],
    equipment: [EquipRow(name: 'لودر', dieselL: 100), EquipRow(name: 'خدمات', dieselL: 60), EquipRow(name: 'مولد', dieselL: 500)],
    monthly: [CostItem('رواتب', 230000), CostItem('ارض', 180000), CostItem('سكن', 14000), CostItem('مكتب', 8000), CostItem('صيانة', 25000), CostItem('سيارة', 35000)],
    daily: [CostItem('تربات', 18), CostItem('نثريات', 3000)],
    materials: [MaterialRow(price: 385, qty: 67.31), MaterialRow(price: 385, qty: 61.77), MaterialRow(price: 80, qty: 77.22), MaterialRow(price: 18, qty: 490), MaterialRow(price: 3850, qty: 56.7), MaterialRow(price: 70, qty: 48.6)],
    sales: [SaleRow(customer: 'ابراهيم جمال', qty: 162, price: 2400)],
  );
  check('mixers cost 16850 / 162 = 104.01', near(day.mixersCost, 16850) && near(day.mixersPerM3, 104.0123457, 1e-4));
  check('pump cost 18125 / 162 = 111.88', near(day.pumpsCost, 18125) && near(day.pumpsPerM3, 111.8827160, 1e-4));
  check('other costs 33443', near(day.otherCost, 33443, 1e-6));
  check('materials 286390.4', near(day.materialsCost, 286390.4, 1e-6));
  check('cost per m3 2190.18', near(day.costPerM3, 2190.1753086, 1e-4));
  check('sales 388800, net profit 33991.6', near(day.salesValue, 388800) && near(day.netProfit, 33991.6, 1e-6));
  check('daily round trip', near(DailyCost.from(day.toMap()).netProfit, day.netProfit));

  // ---- accounting: journal -> trial balance -> income statement -> balance sheet
  {
    final d1 = DateTime(2026, 11, 5), d2 = DateTime(2026, 12, 2);
    final src = AccSources(
      treasuryOpening: 10000,
      customers: [{'_id': 'c1', 'name': 'أحمد', 'openingBalance': 2000}],
      suppliers: [{'_id': 's1', 'name': 'أسمنت', 'openingBalance': 1000}],
      purchases: [{'_id': 'p1', 'supplierName': 'أسمنت', 'materialId': 'cem', 'qty': 10, 'unitPrice': 100, 'net': 1000, 'vat': 140, 'total': 1140, 'date': d1}],
      tickets: [{'_id': 't1', 'ticketNo': '1', 'customerName': 'أحمد', 'qty': 8, 'unitPrice': 500, 'createdAt': d2}],
      materialIssues: [{'_id': 'm1', 'materialId': 'cem', 'qty': 4, 'source': 'production', 'date': d2}],
      customerPayments: [{'_id': 'cp', 'customerName': 'أحمد', 'amount': 3000, 'method': 'cash', 'date': d2}],
      supplierPayments: [{'_id': 'sp', 'supplierName': 'أسمنت', 'amount': 500, 'method': 'cheque', 'date': d2}],
      treasury: [
        {'_id': 'x1', 'type': 'in', 'amount': 3000, 'refType': 'customerPayments', 'date': d2}, // already posted by the payment
        {'_id': 'x2', 'type': 'out', 'amount': 700, 'statement': 'سولار', 'refType': 'fuel', 'date': d2},
        {'_id': 'x3', 'type': 'out', 'amount': 2000, 'refType': 'transfer', 'date': d2},
        {'_id': 'x4', 'type': 'out', 'amount': 50, 'voided': true, 'date': d2},
        {'_id': 'x5', 'type': 'out', 'amount': 300, 'account': '5400', 'date': d2},
      ],
      bankTx: [{'_id': 'b1', 'type': 'in', 'amount': 2000, 'refType': 'transfer', 'date': d2}],
      manual: [
        {'_id': 'j1', 'memo': 'إهلاك', 'date': d2, 'lines': [{'account': '5290', 'debit': 100}, {'account': '1700', 'credit': 100}]},
      ],
    );
    final j = buildJournal(src);
    check('every journal entry is balanced', j.every((e) => e.balanced));
    check('treasury rows of payments are not doubled', j.where((e) => e.source == 'treasury').length == 3);
    final tb = trialBalance(j);
    final dr = tb.fold<double>(0, (a, r) => a + r.closeDr), cr = tb.fold<double>(0, (a, r) => a + r.closeCr);
    check('trial balance: debit = credit', near(dr, cr, 0.001));
    final cash = ledgerOf(j, '1100');
    check('cash ledger = 10000 + 3000 - 700 - 2000 - 300', near(cash.closing, 10000));
    check('transfer clearing nets to zero', near(ledgerOf(j, '1900').closing, 0));
    check('customer balance = 2000 + 4000 - 3000', near(ledgerOf(j, '1300').closing, 3000));
    check('supplier balance = 1000 + 1140 - 500', near(ledgerOf(j, '2100').closing, 1640));
    check('stock = 1000 - 4 x 100', near(ledgerOf(j, '1400').closing, 600));
    final inc = incomeStatement(j, from: DateTime(2026, 12, 1), to: DateTime(2027, 1, 1));
    check('income: sales 4000, cogs 400', near(inc.totalRevenue, 4000) && near(inc.cogs, 400));
    check('income: net = 4000 - 400 - 700 - 300 - 100', near(inc.netProfit, 2500));
    final bs = balanceSheet(j);
    check('balance sheet balances', bs.balanced);
    check('retained earnings = net profit', near(bs.retained, 2500));
    final nov = ledgerOf(j, '1400', from: DateTime(2026, 12, 1));
    check('ledger opening carries earlier movements', near(nov.opening, 1000) && near(nov.closing, 600));
  }

  // ---- batching plant report import
  {
    final en = parseBatchReport([
      ['PLANT 1 - Production report'],
      ['Batch No', 'Date', 'Time', 'Ticket', 'Customer', 'Recipe', 'Volume m3', 'Truck', 'Cement kg', 'Sand kg', 'Water L'],
      ['101', '03/12/2026', '07:15:20', 'T-55', 'Ahmed', 'C30', '8', 'ABC 123', '2800', '5600', '1400'],
      ['102', '03/12/2026', '07:42:05', 'T-56', 'Ahmed', 'C30', '7.5', 'ABC 124', '2625', '5250', ''],
      ['', '', '', '', '', '', '', '', '', '', ''],
      ['Total', '', '', '', '', '', '15.5', '', '5425', '10850', '1400'],
    ]);
    check('batch report: rows read, total line skipped', en.rows.length == 2 && en.skipped == 1);
    check('batch report: real loading time', en.rows.first.time == DateTime(2026, 12, 3, 7, 15, 20));
    check('batch report: fields', en.rows[1].batchNo == '102' && en.rows[1].ticketNo == 'T-56' && en.rows[1].recipe == 'C30' && near(en.rows[1].qty, 7.5) && en.rows[1].truck == 'ABC 124');
    check('batch report: materials detected', near(en.rows.first.materials['Cement kg'] ?? 0, 2800) && !en.rows[1].materials.containsKey('Water L'));
    check('batch report: stable key', en.rows.first.key == parseBatchReport([
      ['Batch No', 'Date', 'Time', 'Ticket', 'Recipe', 'Volume m3'],
      ['101', '2026-12-03', '07:15:20', 'T-55', 'C30', '8'],
    ]).rows.first.key);
    final ar = parseBatchReport([
      ['رقم الباتش', 'وقت التحميل', 'العميل', 'الخلطة', 'الكمية م3', 'السائق', 'أسمنت', 'رمل'],
      ['5', '2026-12-03 9:05 PM', 'شركة النيل', 'C25', '٦', 'محمود', '2100', '4200'],
    ]);
    check('batch report (Arabic): datetime + Arabic digits', ar.rows.length == 1 && ar.rows.first.time == DateTime(2026, 12, 3, 21, 5) && near(ar.rows.first.qty, 6) && ar.rows.first.driver == 'محمود');
    check('batch report (Arabic): customer and materials', ar.rows.first.customer == 'شركة النيل' && ar.rows.first.materials.length == 2);
  }

  // ---- concrete exchanged with other plants ----
  {
    XMove mv(String id, String dir, double q, DateTime d, {String p = 'A', double price = 0, bool voided = false}) =>
        XMove(id, {'direction': dir, 'qty': q, 'date': d, 'partnerId': p, 'unitPrice': price, if (voided) 'voided': true});
    final moves = [
      mv('1', 'out', 20, DateTime(2026, 11, 20), price: 1000),
      mv('2', 'in', 8, DateTime(2026, 12, 2)),
      mv('3', 'out', 12, DateTime(2026, 12, 5), price: 1100),
      mv('4', 'in', 50, DateTime(2026, 12, 6), voided: true),
      mv('5', 'in', 6, DateTime(2026, 12, 7), p: 'B'),
    ];
    final all = exchangeStatement(moves, 'A', opening: 5);
    check('exchange: balance = opening + out - in', near(all.closing, 29) && all.rows.length == 3 && near(all.rows.last.balance, 29));
    final dec = exchangeStatement(moves, 'A', opening: 5, from: DateTime(2026, 12), to: DateTime(2027));
    check('exchange: period opening carries earlier moves', near(dec.opening, 25) && near(dec.out, 12) && near(dec.inn, 8) && near(dec.closing, 29));
    check('exchange: value from unit price', near(all.outValue, 20 * 1000 + 12 * 1100));
    final b = exchangeBalances(moves, {'A': 5});
    check('exchange: balances per plant, voided ignored', near(b['A']!, 29) && near(b['B']!, -6) && balanceWords(-6) == 'لهم عندنا');
  }

  // ---- backups: dated, compressed, dates survive a round trip; old (v1) files still restore ----
  {
    final when = DateTime(2026, 12, 18, 14, 5, 30);
    final enc = encodeValue({'date': when, 'qty': 8, 'tags': ['a', when], 'note': '2026-12-01'},
        isTimestamp: (_) => false, millisOf: (_) => 0);
    final bytes = encodeBackup(station: 'محطة', tenantId: 't1', exportedAt: when, data: {
      'tickets': {'k1': enc, 'k2': {'qty': 6}},
      'treasury': {'t1': {'amount': 1000}},
    });
    check('backup: gzip file', bytes[0] == 0x1f && bytes[1] == 0x8b);
    final b = decodeBackup(bytes);
    final k1 = b.data['tickets']!['k1']!;
    check('backup: header and counts', b.station == 'محطة' && b.tenantId == 't1' && b.exportedAt == when && b.total == 3 && b.counts['tickets'] == 2 && b.format == 2);
    check('backup: dates come back as dates', k1['date'] == when && (k1['tags'] as List)[1] == when);
    check('backup: plain strings stay strings', k1['note'] == '2026-12-01' && k1['qty'] == 8);
    final v1 = Uint8List.fromList(utf8.encode(jsonEncode({
      'app': 'AERQON', 'station': 'قديم', 'tenantId': 't1', 'exportedAt': '2026-11-01T10:00:00.000',
      'tickets': {'k1': {'date': '2026-11-01T09:30:00.000', 'qty': 7, 'day': '2026-11-01'}},
    })));
    final o = decodeBackup(v1);
    final ok = o.data['tickets']!['k1']!;
    check('backup v1: old JSON still restores, ISO date-times become dates', o.format == 1 && ok['date'] == DateTime(2026, 11, 1, 9, 30) && ok['day'] == '2026-11-01' && o.total == 1);
    var rejected = false;
    try {
      decodeBackup(Uint8List.fromList(utf8.encode('{"hello":1}')));
    } catch (_) {
      rejected = true;
    }
    check('backup: a non-AERQON file is rejected', rejected);
  }

  // ---------------- Excel import: reading numbers, dates and names as people type them
  {
    check('import: 12,500.50 -> 12500.5', sheet.parseAmount('12,500.50') == 12500.5);
    check('import: 12.500,50 -> 12500.5', sheet.parseAmount('12.500,50') == 12500.5);
    check('import: Arabic digits ١٢٬٥٠٠ ج.م -> 12500', sheet.parseAmount('١٢٬٥٠٠ ج.م') == 12500);
    check('import: (300) -> -300 and 1.250.000 -> 1250000', sheet.parseAmount('(300)') == -300 && sheet.parseAmount('1.250.000') == 1250000);
    check('import: 2,5 -> 2.5 and empty / dash -> null', sheet.parseAmount('2,5') == 2.5 && sheet.parseAmount('') == null && sheet.parseAmount('-') == null);
    check('import: 1/9/2026 is 1 September (day first)', sheet.parseDate('1/9/2026') == DateTime(2026, 9, 1));
    check('import: 2026-09-01, 01.09.26 and ٠١/٠٩/٢٠٢٦', sheet.parseDate('2026-09-01') == DateTime(2026, 9, 1) && sheet.parseDate('01.09.26') == DateTime(2026, 9, 1) && sheet.parseDate('٠١/٠٩/٢٠٢٦') == DateTime(2026, 9, 1));
    check('import: 9/25/2026 (month first) still understood', sheet.parseDate('9/25/2026') == DateTime(2026, 9, 25));
    check('import: Excel serial 46266 is a date, 31/2/2026 is not', sheet.parseDate('46266') != null && sheet.parseDate('31/2/2026') == null);
    check('import: header names match without hamza / ta marbuta / spaces', sheet.normKey('الإجمالي ') == sheet.normKey('الاجمالى') && sheet.normKey('رقم العربية') == sheet.normKey('رقم  العربيه'));
    check('import: totals lines are not records', sheet.looksLikeTotal(['الإجمالي', '', '5000']) && !sheet.looksLikeTotal(['2026-09-01', 'سولار', '500']));
    final xlsx = toExcel(const ExportTable(title: 'خزينة', columns: [ExportColumn('التاريخ'), ExportColumn('البيان'), ExportColumn('وارد', numeric: true)], rows: [
      [null, 'رصيد', 1500.0],
    ]));
    final sheets = sheet.readSheets('t.xlsx', xlsx);
    final rows = sheets.values.first;
    check('import: reads back an .xlsx made by the app (headers and numbers)', rows.any((r) => r.contains('البيان')) && rows.any((r) => r.contains('1500')));
    {
      // a workbook whose styles.xml declares built-in format 44 as custom (as some Excel / Sheets files do)
      final z = ZipDecoder().decodeBytes(xlsx);
      final fixed = Archive();
      for (final f in z.files) {
        if (f.name == 'xl/styles.xml') {
          var x = utf8.decode(f.content as List<int>);
          const fmt = '<numFmts count="1"><numFmt numFmtId="44" formatCode="0.00"/></numFmts>';
          x = x.contains('<numFmts') ? x.replaceFirst(RegExp(r'<numFmts\b[^>]*>'), '<numFmts count="9"><numFmt numFmtId="44" formatCode="0.00"/>') : x.replaceFirstMapped(RegExp(r'<styleSheet\b[^>]*>'), (m) => '${m[0]}$fmt');
          final d = utf8.encode(x);
          fixed.addFile(ArchiveFile(f.name, d.length, d));
        } else {
          fixed.addFile(ArchiveFile(f.name, f.size, f.content));
        }
      }
      final bad = ZipEncoder().encode(fixed)!;
      var failsRaw = false;
      try {
        xl.Excel.decodeBytes(bad);
      } catch (_) {
        failsRaw = true;
      }
      final got = sheet.readSheets('bad.xlsx', bad).values.first;
      check('import: workbook with built-in number format declared as custom (id 44) still opens', failsRaw && got.any((r) => r.contains('1500')));
    }
    final csv = sheet.readSheets('t.csv', utf8.encode('\uFEFFالتاريخ,المبلغ\n2026-09-01,"1,200"\n'));
    check('export: CSV text that looks like a formula stays text, numbers untouched',
        safeCellText('=HYPERLINK("x")') == "'=HYPERLINK(\"x\")" && safeCellText('@SUM(A1)').startsWith("'") && safeCellText('-500') == '-500' && safeCellText('سولار') == 'سولار');
    check('import: reads CSV with BOM and quoted thousands', csv.values.first[1][1] == '1,200' && sheet.parseAmount(csv.values.first[1][1]) == 1200);
  }

  if (fails > 0) exit(1);
}
