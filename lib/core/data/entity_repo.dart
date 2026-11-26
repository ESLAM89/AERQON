import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/auth_repository.dart';
import '../license/license.dart';
import '../util/fmt.dart';
import 'write_util.dart';
import 'entity.dart';

class Doc {
  Doc(this.id, this.data);
  final String id;
  final Map<String, dynamic> data;
  String s(String k) => (data[k] as String?) ?? '';
  double n(String k) => numOf(data[k]);
  DateTime? d(String k) => dateOf(data[k]);
}

class EntityRepo {
  EntityRepo(this.tenantId, this.uid, {this.treasuryOn = true});
  final String tenantId, uid;
  final bool treasuryOn; // false when the finance feature is not licensed
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> col(String name) =>
      _db.collection('stations').doc(tenantId).collection(name);
  DocumentReference<Map<String, dynamic>> get _bal => col('meta').doc('treasury');

  Map<String, dynamic> _stamp(Map<String, dynamic> d) =>
      {...d, 'createdAt': FieldValue.serverTimestamp(), 'createdBy': uid};

  /// Treasury entry + running balance (atomic increment, safe offline). The "remaining"
  /// column on the treasury page is derived from the current balance, not stored.
  void _treasury(WriteBatch b,
      {required bool isIn,
      required String statement,
      required double amount,
      String person = '',
      String notes = '',
      String? refType,
      String? refId,
      DateTime? date}) {
    b.set(
        col('treasury').doc(),
        _stamp({
          'type': isIn ? 'in' : 'out',
          'statement': statement,
          'person': person,
          'notes': notes,
          'amount': amount,
          'date': Timestamp.fromDate(date ?? DateTime.now()),
          'refType': refType,
          'refId': refId,
        }));
    b.set(_bal, {'balance': FieldValue.increment(isIn ? amount : -amount)}, SetOptions(merge: true));
  }

  Future<void> add(String c, Map<String, dynamic> data, {TreasuryHook? hook}) {
    final ref = col(c).doc();
    final b = _db.batch();
    b.set(ref, _stamp(data));
    if (hook != null && treasuryOn) {
      _treasury(b,
          isIn: false,
          statement: hook.statement,
          amount: numOf(data['amount']),
          person: hook.personKey == null ? '' : (data[hook.personKey] as String? ?? ''),
          refType: c,
          refId: ref.id,
          date: dateOf(data['date']));
    }
    return softWait(b.commit());
  }

  Future<void> update(String c, String id, Map<String, dynamic> d) => softWait(col(c).doc(id).update(d));

  Future<void> addTreasury(
      {required bool isIn,
      required String statement,
      required double amount,
      required String person,
      String notes = '',
      DateTime? date}) {
    final b = _db.batch();
    _treasury(b, isIn: isIn, statement: statement, amount: amount, person: person, notes: notes, date: date);
    return softWait(b.commit());
  }

  /// Customer receipt (customer=true) or supplier payment. Cash also hits the treasury.
  Future<void> addPayment(
      {required bool customer,
      required String partyId,
      required String partyName,
      required double amount,
      required String method,
      required DateTime date,
      String notes = ''}) {
    final pay = col(customer ? 'customerPayments' : 'supplierPayments').doc();
    final b = _db.batch();
    b.set(
        pay,
        _stamp({
          if (customer) 'customerId': partyId else 'supplierId': partyId,
          if (customer) 'customerName': partyName else 'supplierName': partyName,
          'amount': amount,
          'method': method,
          'date': Timestamp.fromDate(date),
          'notes': notes,
        }));
    b.update(col(customer ? 'customers' : 'suppliers').doc(partyId), {'totalPaid': FieldValue.increment(amount)});
    if (method == 'cash') {
      _treasury(b,
          isIn: customer,
          statement: customer ? 'تحصيل من عميل' : 'سداد لمورد',
          amount: amount,
          person: partyName,
          notes: notes,
          refType: pay.parent.id,
          refId: pay.id,
          date: date);
    }
    return softWait(b.commit());
  }

  Future<void> addPurchase(
      {required Doc supplier, required Doc material, required double qty, required double unitPrice, required DateTime date}) {
    final ref = col('purchases').doc();
    final total = qty * unitPrice;
    final b = _db.batch();
    b.set(
        ref,
        _stamp({
          'supplierId': supplier.id,
          'supplierName': supplier.s('name'),
          'materialId': material.id,
          'materialName': material.s('name'),
          'unit': material.s('unit'),
          'qty': qty,
          'unitPrice': unitPrice,
          'total': total,
          'date': Timestamp.fromDate(date),
        }));
    b.update(col('suppliers').doc(supplier.id), {'totalPurchases': FieldValue.increment(total)});
    b.update(col('materials').doc(material.id), {'stockQty': FieldValue.increment(qty)});
    return softWait(b.commit());
  }

  Future<void> issueMaterial(Doc material, double qty, String note) {
    final cur = material.n('stockQty');
    if (qty > cur) return Future.error('الكمية أكبر من الرصيد (${money(cur)})');
    final b = _db.batch();
    b.update(col('materials').doc(material.id), {'stockQty': FieldValue.increment(-qty)});
    b.set(
        col('materialIssues').doc(),
        _stamp({
          'materialId': material.id,
          'materialName': material.s('name'),
          'qty': qty,
          'note': note,
          'date': Timestamp.now(),
        }));
    return softWait(b.commit());
  }

  Future<void> setAttendance(Doc emp, String day, Map<String, dynamic> patch) =>
      softWait(col('attendance').doc('${emp.id}_$day').set({
        'employeeId': emp.id,
        'employeeName': emp.s('name'),
        'date': day,
        'month': day.substring(0, 7),
        ...patch,
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)));

  /// One payment per employee per month (document id), recorded in the treasury.
  Future<void> paySalary(Doc emp, String month, Map<String, dynamic> slip) async {
    final ref = col('salaryPayments').doc('${emp.id}_$month');
    try {
      // cache is enough offline; the server is checked when it is reachable
      final snap = await ref.get().timeout(const Duration(seconds: 2));
      if (snap.exists) throw 'تم صرف راتب هذا الشهر من قبل';
    } on TimeoutException {
      final c = await ref.get(const GetOptions(source: Source.cache));
      if (c.exists) throw 'تم صرف راتب هذا الشهر من قبل';
    }
    final b = _db.batch();
    b.set(ref, _stamp({'employeeId': emp.id, 'employeeName': emp.s('name'), 'month': month, ...slip}));
    if (treasuryOn) {
      _treasury(b,
          isIn: false,
          statement: 'راتب $month',
          amount: numOf(slip['net']),
          person: emp.s('name'),
          refType: 'salaryPayments',
          refId: ref.id);
    }
    await softWait(b.commit());
  }

  Future<void> approveJoin(Doc req, String role) {
    final b = _db.batch();
    b.set(col('members').doc(req.id), {
      'uid': req.id,
      'role': role,
      'active': true,
      'email': req.s('email'),
      'name': req.s('name'),
      'createdAt': FieldValue.serverTimestamp(),
    });
    b.update(col('joinRequests').doc(req.id), {'status': 'approved'});
    return softWait(b.commit());
  }
}

final entityRepoProvider = Provider<EntityRepo>((ref) {
  final t = ref.watch(selectedTenantProvider);
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  return EntityRepo(t?.tenantId ?? '', uid ?? '', treasuryOn: ref.watch(licenseProvider).has('finance'));
});

CollectionReference<Map<String, dynamic>>? _col(Ref ref, String c) {
  final t = ref.watch(selectedTenantProvider);
  return t == null ? null : FirebaseFirestore.instance.collection('stations').doc(t.tenantId).collection(c);
}

List<Doc> _docs(QuerySnapshot<Map<String, dynamic>> s) {
  final l = s.docs.map((d) => Doc(d.id, d.data())).toList();
  final far = DateTime(2100);
  l.sort((a, b) => (b.d('createdAt') ?? far).compareTo(a.d('createdAt') ?? far));
  return l;
}

final docsProvider = StreamProvider.family<List<Doc>, String>((ref, c) {
  final col = _col(ref, c);
  return col == null ? Stream.value(const []) : col.limit(1000).snapshots().map(_docs);
});

/// (collection, field, value)
final docsWhereProvider = StreamProvider.family<List<Doc>, (String, String, Object)>((ref, q) {
  final col = _col(ref, q.$1);
  return col == null ? Stream.value(const []) : col.where(q.$2, isEqualTo: q.$3).limit(1000).snapshots().map(_docs);
});

/// (collection, id)
final docProvider = StreamProvider.family<Doc?, (String, String)>((ref, q) {
  final col = _col(ref, q.$1);
  if (col == null) return Stream.value(null);
  return col.doc(q.$2).snapshots().map((d) => d.exists ? Doc(d.id, d.data()!) : null);
});
