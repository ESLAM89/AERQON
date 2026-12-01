import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/auth_repository.dart';
import 'trusted_clock.dart';

/// Reads the license fields of stations/{id}. A station with no `plan` field
/// (created before licensing existed) keeps full access.
class License {
  License._(this.plan, this.trialDays, this.maxTickets, this.createdAt, this.paidUntil, this.features, this.legacy,
      {this.tier, this.maxUsers = 0, this.maxBranches = 0});

  final String plan; // trial | paid | suspended
  final String? tier; // starter | business | enterprise (see kPlans)
  final int trialDays, maxTickets;
  final int maxUsers, maxBranches; // 0 = unlimited
  final DateTime? createdAt, paidUntil;
  final Set<String> features;
  final bool legacy;

  static final loading = License._('trial', 0, 0, null, null, const {}, true);

  factory License.from(Map<String, dynamic>? m) {
    if (m == null || m['plan'] == null) return License._('paid', 0, 0, null, null, const {}, true);
    final limits = (m['limits'] as Map?) ?? const {};
    return License._(
      m['plan'] as String,
      (m['trialDays'] as num?)?.toInt() ?? 7,
      (limits['maxTickets'] as num?)?.toInt() ?? 0,
      (m['createdAt'] as Timestamp?)?.toDate(),
      (m['paidUntil'] as Timestamp?)?.toDate(),
      ((m['features'] as List?) ?? const []).map((e) => '$e').toSet(),
      false,
      tier: m['tier'] as String?,
      maxUsers: (limits['maxUsers'] as num?)?.toInt() ?? 0,
      maxBranches: (limits['maxBranches'] as num?)?.toInt() ?? 0,
    );
  }

  bool get isTrial => !legacy && plan == 'trial';

  int get daysLeft {
    if (!isTrial) return 0;
    final start = createdAt ?? TrustedClock.now(); // pending server timestamp = just created
    final left = start.add(Duration(days: trialDays)).difference(TrustedClock.now());
    return left.isNegative ? 0 : (left.inHours / 24).ceil();
  }

  bool get active {
    if (legacy) return true;
    switch (plan) {
      case 'trial':
        return !TrustedClock.tampered && daysLeft > 0;
      case 'paid':
        return paidUntil == null || paidUntil!.isAfter(TrustedClock.now());
      default:
        return false;
    }
  }

  /// Is this paid feature usable right now?
  bool has(String? feature) {
    if (!active) return false;
    if (feature == null || legacy || isTrial) return true;
    return features.contains(feature);
  }

  bool usersCapReached(int users) => !legacy && maxUsers > 0 && users >= maxUsers;
  bool branchesCapReached(int branches) => !legacy && maxBranches > 0 && branches >= maxBranches;

  bool capReached(int ticketsSoFar) => isTrial && maxTickets > 0 && ticketsSoFar >= maxTickets;

  String get reason {
    if (!isTrial && plan == 'paid') return 'انتهى اشتراكك';
    if (plan == 'suspended') return 'تم إيقاف الاشتراك';
    if (TrustedClock.tampered) return 'تم اكتشاف تغيير في تاريخ الجهاز';
    return 'انتهت الفترة التجريبية';
  }
}

final stationDocProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  final t = ref.watch(selectedTenantProvider);
  if (t == null) return Stream.value(null);
  return FirebaseFirestore.instance.collection('stations').doc(t.tenantId).snapshots().map((d) => d.data());
});

/// The document that carries the plan: the station itself, or for an independent branch its parent company
/// (a branch has no plan of its own - it uses the company's subscription and limits).
final licenseDocProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  final t = ref.watch(selectedTenantProvider);
  if (t == null) return Stream.value(null);
  final id = t.parentId.isNotEmpty ? t.parentId : t.tenantId;
  return FirebaseFirestore.instance.collection('stations').doc(id).snapshots().map((d) => d.data());
});

final licenseProvider = Provider<License>((ref) {
  final s = ref.watch(licenseDocProvider);
  if (s.isLoading && !s.hasValue) return License.loading;
  return License.from(s.valueOrNull);
});
