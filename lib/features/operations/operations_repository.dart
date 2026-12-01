import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

String methodAr(String m) => m == 'pump' ? 'مضخة' : 'مزراب';

class Pour {
  final String id, customerId, customerName, site, method, materialType;
  final double strength, cementContent, requiredQty, deliveredQty, pricePerM3;
  final PourStatus status;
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
    );
  }
}

class Ticket {
  final String id, ticketNo, customerName, site, method, materialType, driverName, truckNo, status;
  final double strength, cementContent, qty, prevQty, totalDelivered;
  final DateTime createdAt;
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
    );
  }
}

class OperationsRepository {
  OperationsRepository(this.tenantId, this.uid, {this.branch});
  final String tenantId, uid;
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
  }) async {
    await softWait(_c('pours').doc().set({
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
  }) async {
    await ensureTicketIsNew(ticketNo);
    final pourRef = _c('pours').doc(pour.id);
    final prev = pour.deliveredQty;
    final total = prev + qty;
    final price = pour.pricePerM3;
    final b = _db.batch();
    b.set(_c('tickets').doc(ticketDocId(ticketNo)), {
      'ticketNo': ticketNo.trim(),
      'pourId': pour.id,
      'customerId': pour.customerId,
      'customerName': pour.customerName,
      'site': pour.site,
      'strength': pour.strength,
      'cementContent': pour.cementContent,
      'method': pour.method,
      'materialType': pour.materialType,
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
    return softWait(b.commit());
  }

  Future<void> markDelivered(String ticketId) => softWait(_c('tickets').doc(ticketId).update({'status': 'delivered'}));
}

final operationsRepoProvider = Provider<OperationsRepository>((ref) {
  final t = ref.watch(selectedTenantProvider);
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  return OperationsRepository(t?.tenantId ?? '', uid ?? '', branch: ref.watch(selectedBranchProvider));
});

bool _inBranch(Ref ref, Map<String, dynamic> m) {
  final b = ref.read(selectedBranchProvider);
  return b == null || m['branchId'] == b.id;
}

final poursProvider = StreamProvider<List<Pour>>((ref) {
  final t = ref.watch(selectedTenantProvider);
  ref.watch(selectedBranchProvider);
  if (t == null) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('stations').doc(t.tenantId).collection('pours')
      .orderBy('createdAt', descending: true).limit(500)
      .snapshots().map((s) => s.docs.where((d) => _inBranch(ref, d.data())).map(Pour.fromDoc).toList());
});

final ticketsProvider = StreamProvider<List<Ticket>>((ref) {
  final t = ref.watch(selectedTenantProvider);
  ref.watch(selectedBranchProvider);
  if (t == null) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('stations').doc(t.tenantId).collection('tickets')
      .orderBy('createdAt', descending: true).limit(1000)
      .snapshots().map((s) => s.docs.where((d) => _inBranch(ref, d.data())).map(Ticket.fromDoc).toList());
});
