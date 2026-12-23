import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/auth_repository.dart';
import '../license/license.dart';
import '../tenant/branch_scope.dart';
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
  EntityRepo(this.tenantId, this.uid, {this.treasuryOn = true, this.branch, this.userName = '', this.parentId = ''});
  final String tenantId, uid;
  final String parentId; // parent company when this station is an independent branch
  final String userName; // shown as "by" on every record this user creates
  final bool treasuryOn; // false when the finance feature is not licensed
  final BranchRef? branch; // active branch, stamped on branch-scoped documents
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> col(String name) =>
      _db.collection('stations').doc(tenantId).collection(name);
  DocumentReference<Map<String, dynamic>> get _bal => col('meta').doc('treasury');

  Map<String, dynamic> _stamp(Map<String, dynamic> d, [String? collection]) => {
        ...d,
        if (branch != null && (collection == null || kBranchScoped.contains(collection))) ...{
          'branchId': branch!.id,
          'branchName': branch!.name,
        },
        'createdAt': FieldValue.serverTimestamp(),
        'createdBy': uid,
        if (userName.isNotEmpty) 'createdByName': userName,
      };

  /// Creator / branch / time stamp used on every record (for importers that build their own batches).
  Map<String, dynamic> stamp(Map<String, dynamic> d, [String? collection]) => _stamp(d, collection);

  /// Bank movement + running balance of the bank account (atomic increment, safe offline).
  void _bank(WriteBatch b,
      {required String accountId,
      required String accountName,
      required bool isIn,
      required String statement,
      required double amount,
      String person = '',
      String notes = '',
      String? refType,
      String? refId,
      String? reference,
      DateTime? date}) {
    b.set(
        col('bankTx').doc(),
        _stamp({
          'accountId': accountId,
          'accountName': accountName,
          'type': isIn ? 'in' : 'out',
          'statement': statement,
          'person': person,
          'notes': notes,
          'amount': amount,
          'reference': reference ?? '',
          'date': Timestamp.fromDate(date ?? DateTime.now()),
          'refType': refType,
          'refId': refId,
          'reconciled': false,
        }, 'bankTx'));
    b.update(col('bankAccounts').doc(accountId), {'balance': FieldValue.increment(isIn ? amount : -amount)});
  }

  Future<void> addBankTx(
      {required String accountId,
      required String accountName,
      required bool isIn,
      required String statement,
      required double amount,
      String person = '',
      String notes = '',
      String? reference,
      DateTime? date}) {
    final b = _db.batch();
    _bank(b,
        accountId: accountId,
        accountName: accountName,
        isIn: isIn,
        statement: statement,
        amount: amount,
        person: person,
        notes: notes,
        reference: reference,
        date: date);
    return softWait(b.commit());
  }

  /// Moves money between the cash treasury (null) and bank accounts, or between two banks.
  Future<void> transfer({Doc? from, Doc? to, required double amount, required DateTime date, String notes = ''}) {
    if (from == null && to == null) return Future.error('اختر حساباً بنكياً واحداً على الأقل');
    if (from != null && to != null && from.id == to.id) return Future.error('لا يمكن التحويل لنفس الحساب');
    final b = _db.batch();
    final fromName = from?.s('name') ?? 'الخزينة';
    final toName = to?.s('name') ?? 'الخزينة';
    if (from == null) {
      _treasury(b, isIn: false, statement: 'إيداع في $toName', amount: amount, notes: notes, refType: 'transfer', date: date);
    } else {
      _bank(b, accountId: from.id, accountName: fromName, isIn: false, statement: 'تحويل إلى $toName', amount: amount, notes: notes, refType: 'transfer', date: date);
    }
    if (to == null) {
      _treasury(b, isIn: true, statement: 'سحب من $fromName', amount: amount, notes: notes, refType: 'transfer', date: date);
    } else {
      _bank(b, accountId: to.id, accountName: toName, isIn: true, statement: 'تحويل من $fromName', amount: amount, notes: notes, refType: 'transfer', date: date);
    }
    return softWait(b.commit());
  }

  /// Saves imported bank-statement lines (one batch per 400 lines).
  Future<int> importStatementLines(String accountId, List<Map<String, dynamic>> lines) async {
    final importId = col('bankStatementLines').doc().id;
    for (var i = 0; i < lines.length; i += 400) {
      final b = _db.batch();
      for (final l in lines.skip(i).take(400)) {
        b.set(col('bankStatementLines').doc(), _stamp({...l, 'accountId': accountId, 'importId': importId, 'status': 'unmatched'}));
      }
      await softWait(b.commit());
    }
    return lines.length;
  }

  /// Confirms reconciliation matches: (statement line id, bank tx id).
  Future<void> reconcile(List<(String, String)> pairs) async {
    for (var i = 0; i < pairs.length; i += 200) {
      final b = _db.batch();
      for (final (line, tx) in pairs.skip(i).take(200)) {
        b.update(col('bankStatementLines').doc(line), {'status': 'matched', 'matchedTxId': tx});
        b.update(col('bankTx').doc(tx), {'reconciled': true, 'statementLineId': line, 'reconciledAt': FieldValue.serverTimestamp()});
      }
      await softWait(b.commit());
    }
  }

  /// Creates the missing book entry for a statement line (bank charges, interest...) and matches it.
  Future<void> bookStatementLine(Doc account, Doc line, String statement) {
    final amount = line.n('amount');
    final b = _db.batch();
    final tx = col('bankTx').doc();
    b.set(
        tx,
        _stamp({
          'accountId': account.id,
          'accountName': account.s('name'),
          'type': amount >= 0 ? 'in' : 'out',
          'statement': statement,
          'person': '',
          'notes': line.s('description'),
          'amount': amount.abs(),
          'reference': line.s('reference'),
          'date': line.data['date'] ?? Timestamp.now(),
          'refType': 'statement',
          'refId': line.id,
          'reconciled': true,
          'statementLineId': line.id,
        }, 'bankTx'));
    b.update(col('bankAccounts').doc(account.id), {'balance': FieldValue.increment(amount)});
    b.update(col('bankStatementLines').doc(line.id), {'status': 'matched', 'matchedTxId': tx.id});
    return softWait(b.commit());
  }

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
      String account = '',
      DateTime? date,
      Map<String, dynamic> extra = const {}}) {
    b.set(
        col('treasury').doc(),
        _stamp({
          ...extra,
          'type': isIn ? 'in' : 'out',
          'statement': statement,
          'person': person,
          'notes': notes,
          'amount': amount,
          'date': Timestamp.fromDate(date ?? DateTime.now()),
          'refType': refType,
          'refId': refId,
          if (account.isNotEmpty) 'account': account, // counter account in the journal
        }, 'treasury'));
    b.set(_bal, {'balance': FieldValue.increment(isIn ? amount : -amount)}, SetOptions(merge: true));
  }

  Future<void> add(String c, Map<String, dynamic> data, {TreasuryHook? hook}) {
    final ref = col(c).doc();
    final b = _db.batch();
    b.set(ref, _stamp(data, c));
    final bankId = data['bankAccountId'] as String?;
    if (hook != null && bankId != null && bankId.isNotEmpty) {
      _bank(b,
          accountId: bankId,
          accountName: (data['bankAccountName'] as String?) ?? '',
          isIn: false,
          statement: hook.statement,
          amount: numOf(data['amount']),
          person: hook.personKey == null ? '' : (data[hook.personKey] as String? ?? ''),
          refType: c,
          refId: ref.id,
          date: dateOf(data['date']));
    } else if (hook != null && treasuryOn) {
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

  /// Creates (id == null) or merges into an editable document; returns its id.
  Future<String> save(String c, String? id, Map<String, dynamic> data) async {
    final ref = id == null ? col(c).doc() : col(c).doc(id);
    await softWait(id == null
        ? ref.set(_stamp(data, c))
        : ref.set({...data, 'updatedAt': FieldValue.serverTimestamp(), 'updatedBy': uid}, SetOptions(merge: true)));
    return ref.id;
  }

  /// Short document number: {prefix}-{yyMM}-{5 chars}, unique without a server counter (offline safe).
  String newNumber(String prefix) {
    final now = DateTime.now();
    final id = col('meta').doc().id.substring(0, 5).toUpperCase();
    return '$prefix-${now.year % 100}${now.month.toString().padLeft(2, '0')}-$id';
  }

  Future<void> addTreasury(
      {required bool isIn,
      required String statement,
      required double amount,
      required String person,
      String notes = '',
      String account = '',
      DateTime? date,
      Map<String, dynamic> extra = const {}}) {
    final b = _db.batch();
    _treasury(b, isIn: isIn, statement: statement, amount: amount, person: person, notes: notes, account: account, date: date, extra: extra);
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
      String notes = '',
      Doc? bankAccount,
      String reference = '',
      bool toTreasury = true, // importers turn it off when the treasury sheet already has the cash
      Map<String, dynamic> extra = const {}}) {
    final pay = col(customer ? 'customerPayments' : 'supplierPayments').doc();
    final b = _db.batch();
    b.set(
        pay,
        _stamp({
          ...extra,
          if (customer) 'customerId': partyId else 'supplierId': partyId,
          if (customer) 'customerName': partyName else 'supplierName': partyName,
          'amount': amount,
          'method': method,
          'date': Timestamp.fromDate(date),
          'notes': notes,
          'reference': reference,
          if (bankAccount != null) 'bankAccountId': bankAccount.id,
          if (bankAccount != null) 'bankAccountName': bankAccount.s('name'),
        }, pay.parent.id));
    b.update(col(customer ? 'customers' : 'suppliers').doc(partyId), {'totalPaid': FieldValue.increment(amount)});
    if (method == 'transfer' && bankAccount != null) {
      _bank(b,
          accountId: bankAccount.id,
          accountName: bankAccount.s('name'),
          isIn: customer,
          statement: customer ? 'تحويل من عميل' : 'تحويل لمورد',
          amount: amount,
          person: partyName,
          notes: notes,
          reference: reference,
          refType: pay.parent.id,
          refId: pay.id,
          date: date);
    } else if (method == 'cash' && toTreasury) {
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

  Future<String> addPurchase(
      {required Doc supplier,
      required Doc material,
      required double qty,
      required double unitPrice,
      required DateTime date,
      double vatRate = 0,
      String supplierInvoiceNo = '',
      bool toStock = true,
      Map<String, dynamic> extra = const {}}) async {
    final ref = col('purchases').doc();
    final net = qty * unitPrice;
    final vat = double.parse((net * vatRate / 100).toStringAsFixed(2));
    final total = net + vat;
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
          'net': net,
          'vatRate': vatRate,
          'vat': vat,
          'total': total,
          'supplierInvoiceNo': supplierInvoiceNo,
          ...extra,
          'date': Timestamp.fromDate(date),
        }, 'purchases'));
    b.update(col('suppliers').doc(supplier.id), {'totalPurchases': FieldValue.increment(total)});
    if (toStock) b.update(col('materials').doc(material.id), {'stockQty': FieldValue.increment(qty)});
    await softWait(b.commit());
    return ref.id;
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
        }, 'materialIssues'));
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
    b.set(ref, _stamp({'employeeId': emp.id, 'employeeName': emp.s('name'), 'month': month, ...slip}, 'salaryPayments'));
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
    // lets a member of an independent branch read the parent company's plan (the branch's license)
    if (parentId.isNotEmpty) {
      b.set(_db.collection('stations').doc(parentId).collection('branchMembers').doc(req.id),
          {'childId': tenantId, 'createdAt': FieldValue.serverTimestamp()});
    }
    return softWait(b.commit());
  }

  /// Cheque collected / paid: posts to the cash treasury or, when given, to a bank account.
  Future<void> settleCheque(Doc cheque, {Doc? bankAccount}) {
    final isIn = cheque.s('kind') == 'in';
    final b = _db.batch();
    b.update(col('cheques').doc(cheque.id), {
      'status': 'collected',
      'settledAt': FieldValue.serverTimestamp(),
      if (bankAccount != null) 'bankAccountId': bankAccount.id,
      if (bankAccount != null) 'bankAccountName': bankAccount.s('name'),
    });
    final statement = isIn ? 'تحصيل شيك ${cheque.s('number')}' : 'صرف شيك ${cheque.s('number')}';
    if (bankAccount != null) {
      _bank(b,
          accountId: bankAccount.id,
          accountName: bankAccount.s('name'),
          isIn: isIn,
          statement: statement,
          amount: cheque.n('amount'),
          person: cheque.s('party'),
          reference: cheque.s('number'),
          refType: 'cheques',
          refId: cheque.id);
    } else if (treasuryOn) {
      _treasury(b, isIn: isIn, statement: statement, amount: cheque.n('amount'), person: cheque.s('party'), refType: 'cheques', refId: cheque.id);
    }
    return softWait(b.commit());
  }
}

final entityRepoProvider = Provider<EntityRepo>((ref) {
  final t = ref.watch(selectedTenantProvider);
  final user = ref.watch(authStateProvider).valueOrNull;
  final name = (user?.displayName ?? '').trim();
  return EntityRepo(t?.tenantId ?? '', user?.uid ?? '',
      treasuryOn: ref.watch(licenseProvider).has('finance'),
      branch: ref.watch(selectedBranchProvider),
      userName: name.isNotEmpty ? name : (user?.email ?? '').split('@').first,
      parentId: t?.parentId ?? '');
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

/// Keeps only the active branch's documents for branch-scoped collections (null = all branches).
List<Doc> Function(List<Doc>) _branchFilter(Ref ref, String c) {
  final b = ref.watch(selectedBranchProvider);
  if (b == null || !kBranchScoped.contains(c)) return (l) => l;
  return (l) => l.where((d) => d.data['branchId'] == b.id).toList();
}

/// Movement collections: they grow every day, so screens read them by period with [rangeDocsProvider]
/// (only the chosen month / year is downloaded). Value = the date field the period is taken from.
/// Everything else is master data (customers, suppliers, materials...) and is read in full.
const kDateField = <String, String>{
  'tickets': 'createdAt', 'pours': 'createdAt', 'treasury': 'date', 'bankTx': 'date', 'expenses': 'date',
  'fuel': 'date', 'maintenance': 'date', 'advances': 'date', 'adjustments': 'date', 'purchases': 'date',
  'customerPayments': 'date', 'supplierPayments': 'date', 'materialIssues': 'date', 'invoices': 'date',
  'journal': 'date', 'concreteExchange': 'date', 'stockAdjustments': 'date', 'dailyCosts': 'date',
  'batches': 'time', 'salaryPayments': 'createdAt',
};

/// Whole collection, no limit. Use for master data; for movements prefer [rangeDocsProvider].
/// (The old 2000-document cap silently cut totals once a company grew past it.)
final docsProvider = StreamProvider.family<List<Doc>, String>((ref, c) {
  final col = _col(ref, c);
  final f = _branchFilter(ref, c);
  return col == null ? Stream.value(const []) : col.snapshots().map((s) => f(_docs(s)));
});

/// Whole collection, released when no screen uses it (accounting: full history, only while it is open).
final allDocsProvider = StreamProvider.autoDispose.family<List<Doc>, String>((ref, c) {
  final col = _col(ref, c);
  final f = _branchFilter(ref, c);
  return col == null ? Stream.value(const []) : col.snapshots().map((s) => f(_docs(s)));
});

/// (collection, field, value): e.g. one customer's tickets. No limit.
final docsWhereProvider = StreamProvider.family<List<Doc>, (String, String, Object)>((ref, q) {
  final col = _col(ref, q.$1);
  final f = _branchFilter(ref, q.$1);
  return col == null ? Stream.value(const []) : col.where(q.$2, isEqualTo: q.$3).snapshots().map((s) => f(_docs(s)));
});

/// A period [from, to) of a movement collection, by its [kDateField]. Pass millisecondsSinceEpoch.
/// Only that period is downloaded, so the cost stays the same however old the company is.
/// Released as soon as no screen shows it.
final rangeDocsProvider = StreamProvider.autoDispose.family<List<Doc>, (String, int, int)>((ref, q) {
  final col = _col(ref, q.$1);
  final f = _branchFilter(ref, q.$1);
  if (col == null) return Stream.value(const []);
  final field = kDateField[q.$1] ?? 'createdAt';
  return col
      .where(field, isGreaterThanOrEqualTo: Timestamp.fromMillisecondsSinceEpoch(q.$2))
      .where(field, isLessThan: Timestamp.fromMillisecondsSinceEpoch(q.$3))
      .snapshots()
      .map((s) => f(_docs(s)));
});

/// What a report needs for [from, to): movement collections by period, master data in full.
List<Doc> periodDocs(WidgetRef ref, String c, DateTime from, DateTime to) => kDateField.containsKey(c)
    ? ref.watch(rangeDocsProvider((c, from.millisecondsSinceEpoch, to.millisecondsSinceEpoch))).valueOrNull ?? const <Doc>[]
    : ref.watch(docsProvider(c)).valueOrNull ?? const <Doc>[];

/// "From this date until now" (used to roll a running total back from today's balance).
final kFarFuture = DateTime(2100);

/// Convenience: the records of one calendar month.
(String, int, int) monthRange(String c, DateTime m) =>
    (c, DateTime(m.year, m.month).millisecondsSinceEpoch, DateTime(m.year, m.month + 1).millisecondsSinceEpoch);

/// Convenience: the records of one day.
(String, int, int) dayRange(String c, DateTime d) =>
    (c, DateTime(d.year, d.month, d.day).millisecondsSinceEpoch, DateTime(d.year, d.month, d.day + 1).millisecondsSinceEpoch);

/// Active branches of the company.
final branchListProvider = Provider<List<BranchRef>>((ref) => [
      for (final d in ref.watch(docsProvider('branches')).valueOrNull ?? const <Doc>[])
        if (d.data['active'] != false) BranchRef(d.id, d.s('name')),
    ]);

/// settings/company: legal & tax profile used by invoices, PDFs and the e-invoice integration.
final companyProvider = Provider<Doc?>((ref) => ref.watch(docProvider(('settings', 'company'))).valueOrNull);

/// (collection, id)
final docProvider = StreamProvider.family<Doc?, (String, String)>((ref, q) {
  final col = _col(ref, q.$1);
  if (col == null) return Stream.value(null);
  return col.doc(q.$2).snapshots().map((d) => d.exists ? Doc(d.id, d.data()!) : null);
});
