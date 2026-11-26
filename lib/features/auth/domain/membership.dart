import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/auth/roles.dart';

/// A user's membership in one station: stations/{tenantId}/members/{uid}
class Membership {
  final String tenantId;
  final String stationName;
  final StationRole role; // main job
  final Set<StationRole> roles; // all jobs assigned by the manager
  final String stationStatus; // active | trial | suspended | expired

  const Membership({
    required this.tenantId,
    required this.stationName,
    required this.role,
    required this.roles,
    required this.stationStatus,
  });

  bool get canEnter => stationStatus == 'active' || stationStatus == 'trial';

  factory Membership.fromDocs(
    DocumentSnapshot<Map<String, dynamic>> member,
    DocumentSnapshot<Map<String, dynamic>> station,
  ) {
    final s = station.data() ?? {};
    final m = member.data() ?? {};
    final main = StationRole.fromString(m['role'] as String?);
    final extra = ((m['roles'] as List?) ?? const []).map((e) => StationRole.fromString(e as String?));
    return Membership(
      tenantId: station.id,
      stationName: (s['name'] as String?) ?? station.id,
      role: main,
      roles: {main, ...extra},
      stationStatus: (s['status'] as String?) ?? 'suspended',
    );
  }
}
