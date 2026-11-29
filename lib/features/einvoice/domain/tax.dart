// Pure Dart (no Flutter): Egyptian tax engine, ETA e-invoice document builder, validation,
// ETA canonical serialization and hashing. Tested in test_dart/run_tests.dart.
import 'dart:convert';

import 'package:crypto/crypto.dart';

/// ETA amounts use at most 5 decimals.
double r5(double v) => double.parse(v.toStringAsFixed(5));
double r2(double v) => double.parse(v.toStringAsFixed(2));

/// A tax applied to an invoice line. [type] / [subType] are ETA codes (T1/V009, T4/W002...).
class TaxRule {
  const TaxRule(this.type, this.subType, this.rate, this.labelAr);
  final String type, subType, labelAr;
  final double rate; // percent

  /// Withholding tax (T4) is deducted from the invoice total, every other tax is added.
  bool get withholding => type == 'T4';

  Map<String, dynamic> toJson() => {'type': type, 'subType': subType, 'rate': rate, 'label': labelAr};
  factory TaxRule.fromJson(Map m) => TaxRule('${m['type']}', '${m['subType']}', (m['rate'] as num).toDouble(), '${m['label'] ?? ''}');
}

/// Common Egyptian rates. Editable per line; check current rates with your tax advisor.
const kTaxPresets = <TaxRule>[
  TaxRule('T1', 'V009', 14, 'ضريبة القيمة المضافة 14%'),
  TaxRule('T1', 'V003', 0, 'معفى من القيمة المضافة'),
  TaxRule('T1', 'V001', 0, 'تصدير (صفر)'),
  TaxRule('T4', 'W002', 1, 'خصم من المنبع - توريدات 1%'),
  TaxRule('T4', 'W001', 1, 'خصم من المنبع - مقاولات 1%'),
  TaxRule('T4', 'W004', 3, 'خصم من المنبع - خدمات 3%'),
];

/// ETA unit codes commonly used by concrete plants.
const kUnitTypes = <(String, String)>[('MTQ', 'متر مكعب'), ('TNE', 'طن'), ('EA', 'عدد / قطعة'), ('KGM', 'كيلوجرام'), ('HUR', 'ساعة'), ('DAY', 'يوم')];

class InvoiceLine {
  const InvoiceLine({
    required this.description,
    required this.qty,
    required this.unitPrice,
    this.itemType = 'EGS',
    this.itemCode = '',
    this.internalCode = '',
    this.unitType = 'MTQ',
    this.discountRate = 0,
    this.taxes = const [],
    this.ticketId,
  });
  final String description, itemType, itemCode, internalCode, unitType;
  final double qty, unitPrice, discountRate;
  final List<TaxRule> taxes;
  final String? ticketId; // production ticket this line bills, if any

  double get salesTotal => r5(qty * unitPrice);
  double get discount => r5(salesTotal * discountRate / 100);
  double get netTotal => r5(salesTotal - discount);

  /// Non-withholding taxes are computed on the net total; T4 withholding as well.
  List<(TaxRule, double)> get taxAmounts => [for (final t in taxes) (t, r5(netTotal * t.rate / 100))];

  double get total =>
      r5(netTotal + taxAmounts.fold<double>(0, (a, e) => a + (e.$1.withholding ? -e.$2 : e.$2)));

  Map<String, dynamic> toJson() => {
        'description': description,
        'qty': qty,
        'unitPrice': unitPrice,
        'itemType': itemType,
        'itemCode': itemCode,
        'internalCode': internalCode,
        'unitType': unitType,
        'discountRate': discountRate,
        'taxes': [for (final t in taxes) t.toJson()],
        if (ticketId != null) 'ticketId': ticketId,
        'netTotal': netTotal,
        'total': total,
      };

  factory InvoiceLine.fromJson(Map m) => InvoiceLine(
        description: '${m['description'] ?? ''}',
        qty: (m['qty'] as num?)?.toDouble() ?? 0,
        unitPrice: (m['unitPrice'] as num?)?.toDouble() ?? 0,
        itemType: '${m['itemType'] ?? 'EGS'}',
        itemCode: '${m['itemCode'] ?? ''}',
        internalCode: '${m['internalCode'] ?? ''}',
        unitType: '${m['unitType'] ?? 'MTQ'}',
        discountRate: (m['discountRate'] as num?)?.toDouble() ?? 0,
        taxes: [for (final t in (m['taxes'] as List? ?? const [])) TaxRule.fromJson(t as Map)],
        ticketId: m['ticketId'] as String?,
      );
}

class InvoiceTotals {
  const InvoiceTotals(this.salesTotal, this.discountTotal, this.netAmount, this.taxTotals, this.extraDiscount, this.totalAmount);
  final double salesTotal, discountTotal, netAmount, extraDiscount, totalAmount;
  final Map<String, double> taxTotals; // tax type -> amount (T4 positive, deducted in totalAmount)

  double get vat => taxTotals['T1'] ?? 0;
  double get withholding => taxTotals['T4'] ?? 0;

  Map<String, dynamic> toJson() => {
        'salesTotal': salesTotal,
        'discountTotal': discountTotal,
        'netAmount': netAmount,
        'taxTotals': taxTotals,
        'vat': vat,
        'withholding': withholding,
        'extraDiscount': extraDiscount,
        'totalAmount': totalAmount,
      };
}

InvoiceTotals computeTotals(List<InvoiceLine> lines, {double extraDiscount = 0}) {
  final taxes = <String, double>{};
  for (final l in lines) {
    for (final (t, amt) in l.taxAmounts) {
      taxes[t.type] = r5((taxes[t.type] ?? 0) + amt);
    }
  }
  final sales = r5(lines.fold<double>(0, (a, l) => a + l.salesTotal));
  final disc = r5(lines.fold<double>(0, (a, l) => a + l.discount));
  final net = r5(lines.fold<double>(0, (a, l) => a + l.netTotal));
  final total = r5(lines.fold<double>(0, (a, l) => a + l.total) - extraDiscount);
  return InvoiceTotals(sales, disc, net, taxes, extraDiscount, total);
}

// ------------------------------------------------------------------ ETA parties

class EtaAddress {
  const EtaAddress({this.branchId = '0', this.country = 'EG', this.governate = '', this.regionCity = '', this.street = '', this.buildingNumber = ''});
  final String branchId, country, governate, regionCity, street, buildingNumber;

  Map<String, dynamic> toEta({bool issuer = false}) => {
        if (issuer) 'branchID': branchId,
        'country': country,
        'governate': governate,
        'regionCity': regionCity,
        'street': street,
        'buildingNumber': buildingNumber,
      };

  factory EtaAddress.fromMap(Map? m) => EtaAddress(
        branchId: '${m?['branchId'] ?? '0'}',
        country: '${m?['country'] ?? 'EG'}',
        governate: '${m?['governate'] ?? ''}',
        regionCity: '${m?['regionCity'] ?? ''}',
        street: '${m?['street'] ?? ''}',
        buildingNumber: '${m?['buildingNumber'] ?? ''}',
      );
}

/// type: B = business (tax registration number), P = person (national ID), F = foreigner.
class EtaParty {
  const EtaParty({required this.type, required this.id, required this.name, this.address = const EtaAddress()});
  final String type, id, name;
  final EtaAddress address;

  Map<String, dynamic> toEta({bool issuer = false}) => {
        'address': address.toEta(issuer: issuer),
        'type': type,
        'id': id,
        'name': name,
      };
}

/// ETA receiver ID is mandatory for persons only from this invoice total (EGP).
const kPersonIdThreshold = 50000.0;

// ------------------------------------------------------------------ ETA document

/// Whole doubles become ints (14.0 -> 14) so the JSON text and the canonical serialization are
/// identical in Dart and in the signing gateway (JavaScript prints 14.0 as "14").
Object? etaNormalize(Object? v) {
  if (v is double && v.isFinite && v == v.truncateToDouble() && v.abs() < 1e15) return v.toInt();
  if (v is Map) return {for (final e in v.entries) '${e.key}': etaNormalize(e.value)};
  if (v is List) return [for (final x in v) etaNormalize(x)];
  return v;
}

/// documentType: I invoice, C credit note, D debit note.
Map<String, dynamic> buildEtaDocument({
  required EtaParty issuer,
  required EtaParty receiver,
  required String documentType,
  required DateTime issuedAt,
  required String internalId,
  required String activityCode,
  required List<InvoiceLine> lines,
  double extraDiscount = 0,
  List<String> references = const [],
  String currency = 'EGP',
}) {
  final t = computeTotals(lines, extraDiscount: extraDiscount);
  final issued = issuedAt.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  final stamp = '${issued.year}-${two(issued.month)}-${two(issued.day)}T${two(issued.hour)}:${two(issued.minute)}:${two(issued.second)}Z';
  return etaNormalize(<String, dynamic>{
    'issuer': issuer.toEta(issuer: true),
    'receiver': receiver.toEta(),
    'documentType': documentType.toUpperCase(),
    'documentTypeVersion': '1.0',
    'dateTimeIssued': stamp,
    'taxpayerActivityCode': activityCode,
    'internalID': internalId,
    if (references.isNotEmpty) 'references': references,
    'invoiceLines': [
      for (final l in lines)
        {
          'description': l.description,
          'itemType': l.itemType,
          'itemCode': l.itemCode,
          'unitType': l.unitType,
          'quantity': r5(l.qty),
          'internalCode': l.internalCode,
          'salesTotal': l.salesTotal,
          'total': l.total,
          'valueDifference': 0,
          'totalTaxableFees': 0,
          'netTotal': l.netTotal,
          'itemsDiscount': 0,
          'unitValue': {'currencySold': currency, 'amountEGP': r5(l.unitPrice)},
          'discount': {'rate': l.discountRate, 'amount': l.discount},
          'taxableItems': [
            for (final (tax, amt) in l.taxAmounts) {'taxType': tax.type, 'amount': amt, 'subType': tax.subType, 'rate': tax.rate},
          ],
        },
    ],
    'totalDiscountAmount': t.discountTotal,
    'totalSalesAmount': t.salesTotal,
    'netAmount': t.netAmount,
    'taxTotals': [for (final e in t.taxTotals.entries) {'taxType': e.key, 'amount': e.value}],
    'totalAmount': t.totalAmount,
    'extraDiscountAmount': extraDiscount,
    'totalItemsDiscountAmount': 0,
  }) as Map<String, dynamic>;
}

/// Arabic list of problems that would make ETA reject the document. Empty = ready to submit.
List<String> validateEtaDocument(Map<String, dynamic> doc) {
  final e = <String>[];
  final digits = RegExp(r'^\d+$');
  final issuer = doc['issuer'] as Map;
  final receiver = doc['receiver'] as Map;
  final ia = issuer['address'] as Map;
  if (!(digits.hasMatch('${issuer['id']}') && '${issuer['id']}'.length == 9)) e.add('رقم التسجيل الضريبي للشركة يجب أن يكون 9 أرقام');
  if ('${issuer['name']}'.trim().isEmpty) e.add('اسم الشركة (المصدر) مطلوب');
  if (!(digits.hasMatch('${doc['taxpayerActivityCode']}') && '${doc['taxpayerActivityCode']}'.length == 4)) {
    e.add('كود النشاط الضريبي يجب أن يكون 4 أرقام');
  }
  for (final k in ['governate', 'regionCity', 'street', 'buildingNumber']) {
    if ('${ia[k] ?? ''}'.trim().isEmpty) e.add('عنوان الشركة غير مكتمل ($k)');
  }
  if ('${ia['branchID'] ?? ''}'.trim().isEmpty) e.add('كود فرع الشركة لدى المصلحة مطلوب (0 للمركز الرئيسي)');
  final total = (doc['totalAmount'] as num).toDouble();
  final rType = '${receiver['type']}';
  final rId = '${receiver['id'] ?? ''}';
  if ('${receiver['name']}'.trim().isEmpty) e.add('اسم العميل مطلوب');
  if (rType == 'B') {
    if (!(digits.hasMatch(rId) && rId.length == 9)) e.add('رقم التسجيل الضريبي للعميل (شركة) يجب أن يكون 9 أرقام');
    final ra = receiver['address'] as Map;
    for (final k in ['governate', 'regionCity', 'street', 'buildingNumber']) {
      if ('${ra[k] ?? ''}'.trim().isEmpty) e.add('عنوان العميل غير مكتمل ($k)');
    }
  } else if (rType == 'P') {
    if (total >= kPersonIdThreshold && !(digits.hasMatch(rId) && rId.length == 14)) {
      e.add('الرقم القومي للعميل (14 رقم) مطلوب للفواتير من ${kPersonIdThreshold.toStringAsFixed(0)} ج.م');
    }
  } else if (rType == 'F') {
    if (rId.trim().isEmpty) e.add('رقم هوية العميل الأجنبي مطلوب');
  } else {
    e.add('نوع العميل يجب أن يكون شركة أو فرد أو أجنبي');
  }
  final lines = doc['invoiceLines'] as List;
  if (lines.isEmpty) e.add('الفاتورة لا تحتوي على بنود');
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i] as Map;
    final n = i + 1;
    if ('${l['description']}'.trim().isEmpty) e.add('البند $n: الوصف مطلوب');
    if (!['EGS', 'GS1'].contains(l['itemType'])) e.add('البند $n: نوع الكود يجب أن يكون EGS أو GS1');
    if ('${l['itemCode']}'.trim().isEmpty) e.add('البند $n: كود الصنف المسجل لدى المصلحة مطلوب');
    if (((l['quantity'] as num?) ?? 0) <= 0) e.add('البند $n: الكمية يجب أن تكون أكبر من صفر');
    if ((l['taxableItems'] as List).isEmpty) e.add('البند $n: حدد ضريبة القيمة المضافة (أو الإعفاء)');
  }
  if (doc['documentType'] != 'I' && (doc['references'] as List?)?.isEmpty != false) {
    e.add('إشعار الخصم / الإضافة يجب أن يشير إلى رقم (UUID) الفاتورة الأصلية');
  }
  return e;
}

/// ETA canonical serialization (the text that is hashed and signed). Keys are upper-cased; every array
/// element is prefixed with its property name; scalars are quoted. `signatures` is excluded.
String etaSerialize(Object? v) {
  if (v is Map) {
    final b = StringBuffer();
    v.forEach((k, value) {
      final key = '$k';
      if (key == 'signatures') return;
      final name = '"${key.toUpperCase()}"';
      if (value is List) {
        b.write(name);
        for (final el in value) {
          b.write(name);
          b.write(etaSerialize(el));
        }
      } else {
        b.write(name);
        b.write(etaSerialize(value));
      }
    });
    return b.toString();
  }
  if (v is List) return v.map(etaSerialize).join();
  return '"${v ?? ''}"';
}

/// SHA-256 of the canonical serialization (hex). The issuer's USB token / HSM signs this.
String etaHash(Map<String, dynamic> doc) => sha256.convert(utf8.encode(etaSerialize(doc))).toString();

/// Public verification link printed as a QR code on the invoice after ETA accepts it.
String etaPublicUrl(String uuid, String longId, {bool preprod = false}) =>
    'https://${preprod ? 'preprod.' : ''}invoicing.eta.gov.eg/print/documents/$uuid/share/$longId';

// ------------------------------------------------------------------ VAT return

class VatSummary {
  const VatSummary(this.outputVat, this.inputVat, this.withholdingDeducted, this.sales, this.purchases, this.invoices, this.creditNotes);
  final double outputVat, inputVat, withholdingDeducted, sales, purchases;
  final int invoices, creditNotes;
  double get netPayable => r2(outputVat - inputVat);
}

/// [invoices]: maps with `documentType` (I/C/D), `status`, and `totals` {netAmount, vat, withholding}.
/// [purchases]: maps with `net` and `vat`. Credit notes reduce sales and output VAT. Cancelled / draft are ignored.
VatSummary vatSummary(List<Map<String, dynamic>> invoices, List<Map<String, dynamic>> purchases) {
  var out = 0.0, wht = 0.0, sales = 0.0;
  var nInv = 0, nCn = 0;
  for (final i in invoices) {
    if (i['status'] != 'issued') continue;
    final t = (i['totals'] as Map?) ?? const {};
    final sign = i['documentType'] == 'C' ? -1 : 1;
    sign < 0 ? nCn++ : nInv++;
    out += sign * ((t['vat'] as num?)?.toDouble() ?? 0);
    wht += sign * ((t['withholding'] as num?)?.toDouble() ?? 0);
    sales += sign * ((t['netAmount'] as num?)?.toDouble() ?? 0);
  }
  var inp = 0.0, pur = 0.0;
  for (final p in purchases) {
    inp += (p['vat'] as num?)?.toDouble() ?? 0;
    pur += (p['net'] as num?)?.toDouble() ?? ((p['total'] as num?)?.toDouble() ?? 0);
  }
  return VatSummary(r2(out), r2(inp), r2(wht), r2(sales), r2(pur), nInv, nCn);
}
