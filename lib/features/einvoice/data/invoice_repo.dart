import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/data/entity_repo.dart';
import '../../../core/data/write_util.dart';
import '../../../core/export/export_service.dart';
import '../../../core/tenant/branch_scope.dart';
import '../domain/invoice_pdf.dart';
import '../domain/tax.dart';

/// ETA status of a document, stored in invoices/{id}.eta.status.
const etaStatusAr = {
  'none': 'لم يُرسل',
  'submitted': 'قيد المراجعة',
  'valid': 'مقبول',
  'invalid': 'مرفوض',
  'rejected': 'مرفوض من العميل',
  'cancelled': 'ملغى',
};
const invoiceStatusAr = {'draft': 'مسودة', 'issued': 'صادرة', 'cancelled': 'ملغاة'};

String _addr(Map m) => [m['street'], m['buildingNumber'], m['regionCity'], m['governate']]
    .where((e) => e != null && '$e'.trim().isNotEmpty)
    .join('، ');

EtaParty issuerOf(Doc? company, {Doc? branch}) {
  final c = company?.data ?? const {};
  final b = branch?.data;
  return EtaParty(
    type: 'B',
    id: '${c['taxId'] ?? ''}',
    name: '${c['legalName'] ?? ''}',
    address: EtaAddress(
      branchId: '${b?['etaBranchId'] ?? c['etaBranchId'] ?? '0'}',
      governate: '${b?['governate'] ?? c['governate'] ?? ''}',
      regionCity: '${b?['regionCity'] ?? c['regionCity'] ?? ''}',
      street: '${b?['street'] ?? c['street'] ?? ''}',
      buildingNumber: '${b?['buildingNumber'] ?? c['buildingNumber'] ?? ''}',
    ),
  );
}

EtaParty receiverOf(Map<String, dynamic> inv) {
  final r = (inv['receiver'] as Map?) ?? const {};
  return EtaParty(type: '${r['type'] ?? 'P'}', id: '${r['id'] ?? ''}', name: '${r['name'] ?? ''}', address: EtaAddress.fromMap(r));
}

List<InvoiceLine> linesOf(Map<String, dynamic> inv) => [for (final l in (inv['lines'] as List? ?? const [])) InvoiceLine.fromJson(l as Map)];

class InvoiceRepo {
  InvoiceRepo(this.base);
  final EntityRepo base;
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _inv => base.col('invoices');

  /// Saves a draft. Number: {prefix}-{yyMM}-{5 chars of the id}, unique without a server counter (works offline).
  Future<String> saveDraft({
    required Doc customer,
    required String documentType,
    required DateTime date,
    required List<InvoiceLine> lines,
    required Map<String, dynamic> receiver,
    double extraDiscount = 0,
    List<String> references = const [],
    String notes = '',
    String prefix = 'INV',
  }) async {
    final ref = _inv.doc();
    final t = computeTotals(lines, extraDiscount: extraDiscount);
    final p = documentType == 'C' ? 'CN' : (documentType == 'D' ? 'DN' : prefix);
    final number = '$p-${date.year % 100}${date.month.toString().padLeft(2, '0')}-${ref.id.substring(0, 5).toUpperCase()}';
    final ticketValue = lines.where((l) => l.ticketId != null).fold<double>(0, (a, l) => a + l.salesTotal);
    await softWait(ref.set({
      'number': number,
      'documentType': documentType,
      'status': 'draft',
      'customerId': customer.id,
      'customerName': customer.s('name'),
      'receiver': receiver,
      'date': Timestamp.fromDate(date),
      'lines': [for (final l in lines) l.toJson()],
      'totals': t.toJson(),
      'extraDiscount': extraDiscount,
      'references': references,
      'notes': notes,
      'ticketIds': [for (final l in lines) if (l.ticketId != null) l.ticketId],
      'ticketValue': ticketValue,
      'eta': {'status': 'none'},
      if (base.branch != null) 'branchId': base.branch!.id,
      if (base.branch != null) 'branchName': base.branch!.name,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': base.uid,
    }));
    return ref.id;
  }

  /// Draft -> issued. Posts to the customer's balance only what the tickets did not already post
  /// (taxes, manual lines); a credit note reduces the balance by its total.
  Future<void> issue(Doc inv) {
    final total = ((inv.data['totals'] as Map?)?['totalAmount'] as num? ?? 0).toDouble();
    final type = inv.s('documentType');
    final delta = switch (type) {
      'C' => -total,
      'D' => total,
      _ => total - inv.n('ticketValue'),
    };
    final b = _db.batch();
    b.update(_inv.doc(inv.id), {'status': 'issued', 'issuedAt': FieldValue.serverTimestamp(), 'receivableDelta': delta});
    b.update(base.col('customers').doc(inv.s('customerId')), {'totalSales': FieldValue.increment(delta)});
    for (final t in (inv.data['ticketIds'] as List? ?? const [])) {
      b.update(base.col('tickets').doc('$t'), {'invoiceId': inv.id});
    }
    return softWait(b.commit());
  }

  /// Only a draft, or an issued document never sent to ETA, can be cancelled here. A document
  /// accepted by ETA is cancelled through ETA (within its cancellation window) or by a credit note.
  Future<void> cancel(Doc inv) {
    final eta = '${(inv.data['eta'] as Map?)?['status'] ?? 'none'}';
    if (eta != 'none' && eta != 'invalid') {
      return Future.error('المستند مسجل في منظومة الضرائب: ألغِه من المنظومة أو أصدر إشعار دائن');
    }
    final b = _db.batch();
    b.update(_inv.doc(inv.id), {'status': 'cancelled', 'cancelledAt': FieldValue.serverTimestamp()});
    if (inv.s('status') == 'issued') {
      b.update(base.col('customers').doc(inv.s('customerId')), {'totalSales': FieldValue.increment(-inv.n('receivableDelta'))});
      for (final t in (inv.data['ticketIds'] as List? ?? const [])) {
        b.update(base.col('tickets').doc('$t'), {'invoiceId': FieldValue.delete()});
      }
    }
    return softWait(b.commit());
  }

  Map<String, dynamic> etaDocument(Doc inv, Doc? company, {Doc? branch}) => buildEtaDocument(
        issuer: issuerOf(company, branch: branch),
        receiver: receiverOf(inv.data),
        documentType: inv.s('documentType'),
        issuedAt: inv.d('date') ?? DateTime.now(),
        internalId: inv.s('number'),
        activityCode: company?.s('activityCode') ?? '',
        lines: linesOf(inv.data),
        extraDiscount: inv.n('extraDiscount'),
        references: [for (final r in (inv.data['references'] as List? ?? const [])) '$r'],
      );

  /// Sends the document to the company's signing gateway, which signs it with the USB token / HSM
  /// and submits it to ETA. Expected reply: {submissionId, uuid, longId, status}.
  Future<void> submit(Doc inv, Doc company, {Doc? branch}) async {
    final gateway = company.s('etaGatewayUrl').trim();
    if (gateway.isEmpty) throw 'أدخل رابط بوابة التوقيع والإرسال في (بيانات الشركة والضرائب) أولاً';
    final doc = etaDocument(inv, company, branch: branch);
    final errors = validateEtaDocument(doc);
    if (errors.isNotEmpty) throw errors.join('\n');
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    final res = await http.post(
      Uri.parse('${gateway.replaceAll(RegExp(r'/+$'), '')}/documents'),
      headers: {'Content-Type': 'application/json', if (token != null) 'Authorization': 'Bearer $token'},
      body: jsonEncode({
        'tenantId': base.tenantId,
        'invoiceId': inv.id,
        'environment': company.s('etaEnvironment').isEmpty ? 'preprod' : company.s('etaEnvironment'),
        'hash': etaHash(doc),
        'document': doc,
      }),
    );
    final body = res.body.isEmpty ? <String, dynamic>{} : (jsonDecode(res.body) as Map).cast<String, dynamic>();
    if (res.statusCode >= 300) {
      await _inv.doc(inv.id).update({'eta.status': 'invalid', 'eta.errors': '${body['error'] ?? body['message'] ?? res.body}'});
      throw 'رفضت البوابة / المنظومة المستند (${res.statusCode}): ${body['error'] ?? body['message'] ?? ''}';
    }
    await _inv.doc(inv.id).update({
      'eta.status': '${body['status'] ?? 'submitted'}'.toLowerCase(),
      'eta.uuid': body['uuid'] ?? '',
      'eta.longId': body['longId'] ?? '',
      'eta.submissionId': body['submissionId'] ?? '',
      'eta.hash': etaHash(doc),
      'eta.submittedAt': FieldValue.serverTimestamp(),
      'eta.errors': FieldValue.delete(),
    });
  }

  /// Cancels a document in ETA through the gateway, then reverses it in the books.
  Future<void> cancelAtEta(Doc inv, Doc company, String reason) async {
    final gateway = company.s('etaGatewayUrl').trim();
    final uuid = '${(inv.data['eta'] as Map?)?['uuid'] ?? ''}';
    if (gateway.isEmpty || uuid.isEmpty) throw 'المستند لم يُرسل للمنظومة';
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    final res = await http.post(
      Uri.parse('${gateway.replaceAll(RegExp(r'/+$'), '')}/documents/${Uri.encodeComponent(uuid)}/cancel'),
      headers: {'Content-Type': 'application/json', if (token != null) 'Authorization': 'Bearer $token'},
      body: jsonEncode({'tenantId': base.tenantId, 'reason': reason}),
    );
    if (res.statusCode >= 300) {
      final body = res.body.isEmpty ? const {} : jsonDecode(res.body) as Map;
      throw 'رفضت المنظومة الإلغاء: ${body['error'] ?? res.statusCode}';
    }
    final b = _db.batch();
    b.update(_inv.doc(inv.id), {
      'eta.status': 'cancelled',
      'eta.cancelReason': reason,
      'status': 'cancelled',
      'cancelledAt': FieldValue.serverTimestamp(),
    });
    if (inv.s('status') == 'issued') {
      b.update(base.col('customers').doc(inv.s('customerId')), {'totalSales': FieldValue.increment(-inv.n('receivableDelta'))});
      for (final t in (inv.data['ticketIds'] as List? ?? const [])) {
        b.update(base.col('tickets').doc('$t'), {'invoiceId': FieldValue.delete()});
      }
    }
    await softWait(b.commit());
  }

  /// Gateway /health: certificate, environment and companies it serves.
  static Future<Map<String, dynamic>> gatewayHealth(String gateway) async {
    final res = await http.get(Uri.parse('${gateway.trim().replaceAll(RegExp(r'/+$'), '')}/health')).timeout(const Duration(seconds: 15));
    if (res.statusCode >= 300) throw 'البوابة ردت بالخطأ ${res.statusCode}';
    return (jsonDecode(res.body) as Map).cast<String, dynamic>();
  }

  /// Asks the gateway for the latest ETA status of a submitted document.
  Future<String> refresh(Doc inv, Doc company) async {
    final gateway = company.s('etaGatewayUrl').trim();
    final uuid = '${(inv.data['eta'] as Map?)?['uuid'] ?? ''}';
    if (gateway.isEmpty || uuid.isEmpty) throw 'المستند لم يُرسل بعد';
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    final res = await http.get(Uri.parse('${gateway.replaceAll(RegExp(r'/+$'), '')}/documents/$uuid?tenantId=${base.tenantId}'),
        headers: {if (token != null) 'Authorization': 'Bearer $token'});
    if (res.statusCode >= 300) throw 'تعذر الاستعلام (${res.statusCode})';
    final body = (jsonDecode(res.body) as Map).cast<String, dynamic>();
    final st = '${body['status'] ?? 'submitted'}'.toLowerCase();
    await _inv.doc(inv.id).update({'eta.status': st, if (body['longId'] != null) 'eta.longId': body['longId'], if (body['errors'] != null) 'eta.errors': '${body['errors']}'});
    return st;
  }

  /// Unsigned ETA JSON for the official desktop signer tool (manual submission).
  ExportFile etaJsonFile(Doc inv, Doc? company, {Doc? branch}) {
    final doc = etaDocument(inv, company, branch: branch);
    final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert({'documents': [doc]}));
    return ExportFile('${inv.s('number')}_eta.json', Uint8List.fromList(bytes), 'application/json');
  }

  Future<ExportFile> pdfFile(Doc inv, Doc? company) async {
    final c = company?.data ?? const <String, dynamic>{};
    final eta = (inv.data['eta'] as Map?) ?? const {};
    final uuid = '${eta['uuid'] ?? ''}', longId = '${eta['longId'] ?? ''}';
    final lines = linesOf(inv.data);
    final r = (inv.data['receiver'] as Map?) ?? const {};
    final (reg, bold) = await ExportService.fonts();
    final bytes = await invoicePdf(
      InvoicePdfData(
        number: inv.s('number'),
        documentType: inv.s('documentType'),
        date: inv.d('date') ?? DateTime.now(),
        company: '${c['legalName'] ?? ''}',
        companyTaxId: '${c['taxId'] ?? ''}',
        companyAddress: _addr(c),
        commercialRegister: '${c['commercialRegister'] ?? ''}',
        customer: '${r['name'] ?? inv.s('customerName')}',
        customerTaxId: '${r['id'] ?? ''}',
        customerAddress: _addr(r),
        lines: lines,
        totals: computeTotals(lines, extraDiscount: inv.n('extraDiscount')),
        etaUuid: uuid,
        qrData: uuid.isNotEmpty && longId.isNotEmpty
            ? etaPublicUrl(uuid, longId, preprod: '${c['etaEnvironment'] ?? 'preprod'}' != 'prod')
            : '${inv.s('number')}|${c['taxId'] ?? ''}|${computeTotals(lines).totalAmount}',
        notes: inv.s('notes'),
      ),
      regular: reg,
      bold: bold,
    );
    return ExportFile('${inv.s('number')}.pdf', bytes, 'application/pdf');
  }
}

final invoiceRepoProvider = Provider<InvoiceRepo>((ref) {
  ref.watch(selectedBranchProvider);
  return InvoiceRepo(ref.watch(entityRepoProvider));
});
