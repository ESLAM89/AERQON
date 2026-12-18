import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/license/license.dart';
import '../../core/tenant/branch_scope.dart';

import '../../core/data/write_util.dart';
import '../../core/util/fmt.dart';
import '../auth/data/auth_repository.dart';

enum PourStatus {
  inProgress('قيد التنفيذ'),
  running('شغالة حالياً'),
  finished('منتهية');

  const PourStatus(this.labelAr);
  final String labelAr;
  static PourStatus parse(String? v) =>
      PourStatus.values.firstWhere((s) => s.name == v, orElse: () => PourStatus.inProgress);
}

/// How the concrete is placed on site (stored on the pour and on each ticket).
const kPourMethods = <String, String>{
  'pump': 'مضخة',
  'chute': 'مزراب (مباشر من الخلاطة)',
  'crane': 'ونش / قادوس',
  'dumper': 'قلاب / تفريغ مباشر',
  'manual': 'يدوي (عمالة)',
};
String methodAr(String m) => kPourMethods[m] ?? m;

/// One material used per m³ (from the mix design chosen on the pour).
class MixPart {
  const MixPart(this.materialId, this.materialName, this.perM3);
  final String materialId, materialName;
  final double perM3;
  Map<String, Object> toMap() => {'materialId': materialId, 'materialName': materialName, 'perM3': perM3};
  static List<MixPart> listOf(Object? v) => [
        for (final e in (v as List?) ?? const [])
          if (e is Map) MixPart('${e['materialId'] ?? ''}', '${e['materialName'] ?? ''}', numOf(e['perM3'])),
      ];
}

class Pour {
  final String id, customerId, customerName, site, method, materialType;
  final double strength, cementContent, requiredQty, deliveredQty, pricePerM3;
  final PourStatus status;
  String mixName = '';
  List<MixPart> mix = const [];
  Pour._(this.id, this.customerId, this.customerName, this.site, this.method, this.materialType, this.strength,
      this.cementContent, this.requiredQty, this.deliveredQty, this.pricePerM3, this.status);

  factory Pour.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data();
    return Pour._(
      d.id,
      m['customerId'] as String? ?? '',
      m['customerName'] as String? ?? '',
      m['site'] as String? ?? '',
      m['method'] as String? ?? 'pump',
      m['materialType'] as String? ?? '',
      numOf(m['strength']),
      numOf(m['cementContent']),
      numOf(m['requiredQty']),
      numOf(m['deliveredQty']),
      numOf(m['pricePerM3']),
      PourStatus.parse(m['status'] as String?),
    )
      ..mixName = m['mixName'] as String? ?? ''
      ..mix = MixPart.listOf(m['mix']);
  }
}

class Ticket {
  final String id, ticketNo, customerName, site, method, materialType, driverName, truckNo, status;
  final double strength, cementContent, qty, prevQty, totalDelivered;
  final DateTime createdAt;
  String pourId = '', customerId = '', invoiceId = '';
  double unitPrice = 0;
  List<MixPart> consumption = const [];
  int edits = 0;
  Ticket._(this.id, this.ticketNo, this.customerName, this.site, this.method, this.materialType, this.driverName,
      this.truckNo, this.status, this.strength, this.cementContent, this.qty, this.prevQty, this.totalDelivered,
      this.createdAt);

  factory Ticket.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data();
    return Ticket._(
      d.id,
      m['ticketNo'] as String? ?? '',
      m['customerName'] as String? ?? '',
      m['site'] as String? ?? '',
      m['method'] as String? ?? 'pump',
      m['materialType'] as String? ?? '',
      m['driverName'] as String? ?? '',
      m['truckNo'] as String? ?? '',
      m['status'] as String? ?? 'onTrip',
      numOf(m['strength']),
      numOf(m['cementContent']),
      numOf(m['qty']),
      numOf(m['prevQty']),
      numOf(m['totalDelivered']),
      (m['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    )
      ..pourId = m['pourId'] as String? ?? ''
      ..customerId = m['customerId'] as String? ?? ''
      ..invoiceId = m['invoiceId'] as String? ?? ''
      ..unitPrice = numOf(m['unitPrice'])
      ..consumption = MixPart.listOf(m['consumption'])
      ..edits = ((m['editHistory'] as List?) ?? const []).length;
  }
}

class OperationsRepository {
  OperationsRepository(this.tenantId, this.uid, {this.branch, this.stockOn = true});
  final String tenantId, uid;
  final bool stockOn; // the plan includes the warehouse: production consumes materials
  final BranchRef? branch; // stamped on pours and tickets
  Map<String, String> get _branch => branch == null ? const {} : {'branchId': branch!.id, 'branchName': branch!.name};
  final _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _c(String n) => _db.collection('stations').doc(tenantId).collection(n);

  Future<void> addPour({
    required String customerId,
    required String customerName,
    required String site,
    required double strength,
    required double cementContent,
    required double requiredQty,
    required double pricePerM3,
    required String method,
    required String materialType,
    String mixName = '',
    List<MixPart> mix = const [],
  }) async {
    await softWait(_c('pours').doc().set({
      if (mix.isNotEmpty) 'mixName': mixName,
      if (mix.isNotEmpty) 'mix': [for (final p in mix) p.toMap()],
      'customerId': customerId,
      'customerName': customerName,
      'site': site,
      'strength': strength,
      'cementContent': cementContent,
      'requiredQty': requiredQty,
      'pricePerM3': pricePerM3,
      'method': method,
      'materialType': materialType,
      'deliveredQty': 0,
      'status': PourStatus.inProgress.name,
      ..._branch,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': uid,
    }));
  }

  Future<void> setPourStatus(String id, PourStatus s) => softWait(_c('pours').doc(id).update({'status': s.name}));

  /// Ticket document id: one id per ticket number and branch, so the same number can never be saved twice
  /// (a second write to an existing id is an update, which the security rules refuse).
  String ticketDocId(String ticketNo) {
    final no = ticketNo.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '').replaceAll(RegExp(r'[/\\.#\[\]]'), '-');
    return 'T_${branch?.id ?? 'main'}_$no';
  }

  /// Throws an Arabic message if this ticket number already exists (server when reachable, else local cache).
  Future<void> ensureTicketIsNew(String ticketNo) async {
    if (ticketNo.trim().isEmpty) throw 'رقم البون مطلوب';
    final ref = _c('tickets').doc(ticketDocId(ticketNo));
    DocumentSnapshot<Map<String, dynamic>>? snap;
    try {
      snap = await ref.get().timeout(const Duration(seconds: 3));
    } catch (_) {
      try {
        snap = await ref.get(const GetOptions(source: Source.cache)); // offline: what this device has seen
      } catch (_) {
        snap = null; // not in the cache: unknown, the security rules still refuse a duplicate on sync
      }
    }
    if (snap != null && snap.exists) throw 'البون رقم ${ticketNo.trim()} مسجل من قبل (${snap.data()?['customerName'] ?? ''}). لا يمكن تكرار رقم البون.';
  }

  /// Ticket + pour totals + customer's sales total in ONE batch (works offline).
  /// Totals come from the pour as last seen on this device; increments keep sales exact.
  Future<void> addTicket({
    required Pour pour,
    required String ticketNo,
    required String driverName,
    required String truckNo,
    required double qty,
    String? method,
  }) async {
    await ensureTicketIsNew(ticketNo);
    final ticketId = ticketDocId(ticketNo);
    final pourRef = _c('pours').doc(pour.id);
    final prev = pour.deliveredQty;
    final total = prev + qty;
    final price = pour.pricePerM3;
    final b = _db.batch();
    b.set(_c('tickets').doc(ticketId), {
      'ticketNo': ticketNo.trim(),
      'pourId': pour.id,
      'customerId': pour.customerId,
      'customerName': pour.customerName,
      'site': pour.site,
      'strength': pour.strength,
      'cementContent': pour.cementContent,
      'method': method ?? pour.method,
      'materialType': pour.materialType,
      if (pour.mix.isNotEmpty) 'consumption': [for (final p in pour.mix) p.toMap()],
      'driverName': driverName,
      'truckNo': truckNo,
      'qty': qty,
      'unitPrice': price,
      'prevQty': prev,
      'totalDelivered': total,
      'status': 'onTrip',
      ..._branch,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': uid,
    });
    b.update(pourRef, {
      'deliveredQty': FieldValue.increment(qty),
      if (pour.status == PourStatus.inProgress) 'status': PourStatus.running.name,
    });
    if (pour.customerId.isNotEmpty && price > 0) {
      b.update(_c('customers').doc(pour.customerId), {'totalSales': FieldValue.increment(qty * price)});
    }
    _consume(b, pour.mix, qty, ticketNo.trim(), ticketId, 'استهلاك إنتاج - بون ${ticketNo.trim()}');
    return softWait(b.commit());
  }

  /// Raw materials used by [qty] m³ leave the stock automatically (negative [qty] gives them back).
  void _consume(WriteBatch b, List<MixPart> mix, double qty, String ticketNo, String ticketId, String note) {
    if (!stockOn) return;
    for (final p in mix) {
      final used = p.perM3 * qty;
      if (p.materialId.isEmpty || used == 0) continue;
      b.update(_c('materials').doc(p.materialId), {'stockQty': FieldValue.increment(-used)});
      b.set(_c('materialIssues').doc(), {
        'materialId': p.materialId,
        'materialName': p.materialName,
        'qty': used,
        'note': note,
        'source': 'production',
        'refType': 'tickets',
        'refId': ticketId,
        'ticketNo': ticketNo,
        ..._branch,
        'date': Timestamp.now(),
        'createdAt': FieldValue.serverTimestamp(),
        'createdBy': uid,
      });
    }
  }

  /// Corrects a ticket. A quantity change also corrects the pour, the customer's sales and the materials used.
  Future<void> editTicket(Ticket t,
      {required String driverName, required String truckNo, required double qty, required String method, required String reason, String byName = ''}) {
    if (qty <= 0) return Future.error('الكمية لازم تكون أكبر من صفر');
    final delta = qty - t.qty;
    if (delta != 0 && t.invoiceId.isNotEmpty) return Future.error('البون عليه فاتورة: لا يمكن تعديل الكمية. عدّل السائق أو العربية أو طريقة الصب فقط.');
    final b = _db.batch();
    b.update(_c('tickets').doc(t.id), {
      'driverName': driverName,
      'truckNo': truckNo,
      'qty': qty,
      'method': method,
      'totalDelivered': t.totalDelivered + delta,
      'editHistory': FieldValue.arrayUnion([
        {
          'at': Timestamp.now(),
          'by': uid,
          'byName': byName,
          'reason': reason,
          'before': {'driverName': t.driverName, 'truckNo': t.truckNo, 'qty': t.qty, 'method': t.method},
          'after': {'driverName': driverName, 'truckNo': truckNo, 'qty': qty, 'method': method},
        }
      ]),
    });
    if (delta != 0) {
      if (t.pourId.isNotEmpty) b.update(_c('pours').doc(t.pourId), {'deliveredQty': FieldValue.increment(delta)});
      if (t.customerId.isNotEmpty && t.unitPrice > 0) {
        b.update(_c('customers').doc(t.customerId), {'totalSales': FieldValue.increment(delta * t.unitPrice)});
      }
      _consume(b, t.consumption, delta, t.ticketNo, t.id, 'تعديل كمية بون ${t.ticketNo} (${money(t.qty)} ← ${money(qty)} م³)');
    }
    return softWait(b.commit());
  }

  Future<void> markDelivered(String ticketId) => softWait(_c('tickets').doc(ticketId).update({'status': 'delivered'}));
}

final operationsRepoProvider = Provider<OperationsRepository>((ref) {
  final t = ref.watch(selectedTenantProvider);
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  return OperationsRepository(t?.tenantId ?? '', uid ?? '',
      branch: ref.watch(selectedBranchProvider), stockOn: ref.watch(licenseProvider).has('inventory'));
});

bool _inBranch(Ref ref, Map<String, dynamic> m) {
  final b = ref.read(selectedBranchProvider);
  return b == null || m['branchId'] == b.id;
}

CollectionReference<Map<String, dynamic>>? _opsCol(Ref ref, String c) {
  final t = ref.watch(selectedTenantProvider);
  ref.watch(selectedBranchProvider);
  return t == null ? null : FirebaseFirestore.instance.collection('stations').doc(t.tenantId).collection(c);
}

/// Pours still open (any age) — they must never drop out of the list.
final _openPoursProvider = StreamProvider<List<Pour>>((ref) {
  final col = _opsCol(ref, 'pours');
  if (col == null) return Stream.value(const []);
  return col
      .where('status', whereIn: [PourStatus.inProgress.name, PourStatus.running.name])
      .snapshots()
      .map((s) => s.docs.where((d) => _inBranch(ref, d.data())).map(Pour.fromDoc).toList());
});

/// Pours of the last 60 days (finished ones included), newest first.
final _recentPoursProvider = StreamProvider<List<Pour>>((ref) {
  final col = _opsCol(ref, 'pours');
  if (col == null) return Stream.value(const []);
  final since = DateTime.now().subtract(const Duration(days: 60));
  return col
      .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(DateTime(since.year, since.month, since.day)))
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.where((d) => _inBranch(ref, d.data())).map(Pour.fromDoc).toList());
});

/// Open pours + the last 60 days. Reading stays small however old the company is.
final poursProvider = Provider<AsyncValue<List<Pour>>>((ref) {
  final open = ref.watch(_openPoursProvider);
  final recent = ref.watch(_recentPoursProvider);
  if (open.hasError) return AsyncValue.error(open.error!, open.stackTrace ?? StackTrace.current);
  if (recent.hasError) return AsyncValue.error(recent.error!, recent.stackTrace ?? StackTrace.current);
  if (!open.hasValue || !recent.hasValue) return const AsyncValue.loading();
  final ids = {for (final p in recent.value!) p.id};
  return AsyncValue.data([...recent.value!, ...open.value!.where((p) => !ids.contains(p.id))]);
});

/// Tickets of one calendar month, newest first.
final ticketsOfMonthProvider = StreamProvider.autoDispose.family<List<Ticket>, DateTime>((ref, m) {
  final col = _opsCol(ref, 'tickets');
  if (col == null) return Stream.value(const []);
  return col
      .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(DateTime(m.year, m.month)))
      .where('createdAt', isLessThan: Timestamp.fromDate(DateTime(m.year, m.month + 1)))
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.where((d) => _inBranch(ref, d.data())).map(Ticket.fromDoc).toList());
});

/// This month's tickets (home screen: today's quantity, trucks on the road).
final ticketsProvider = StreamProvider<List<Ticket>>((ref) {
  final now = DateTime.now();
  final m = DateTime(now.year, now.month);
  final col = _opsCol(ref, 'tickets');
  if (col == null) return Stream.value(const []);
  return col
      .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(m))
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.where((d) => _inBranch(ref, d.data())).map(Ticket.fromDoc).toList());
});

/// Number of tickets ever made, counted only up to [cap] + 1 (free trial limit).
final ticketCountUpToProvider = StreamProvider.autoDispose.family<int, int>((ref, cap) {
  final col = _opsCol(ref, 'tickets');
  if (col == null) return Stream.value(0);
  return col.limit(cap + 1).snapshots().map((s) => s.docs.length);
});
