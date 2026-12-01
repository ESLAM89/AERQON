import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/auth/roles.dart';

/// A user's membership in one station: stations/{tenantId}/members/{uid}
class Membership {
  final String tenantId;
  final String stationName;
  final StationRole role; // main job
  final Set<StationRole> roles; // all jobs assigned by the manager
  final String stationStatus; // active | trial | suspended | expired
  /// Per-person overrides of the job's default access (module keys, see kModuleCollections).
  final Set<String> allowModules, denyModules;
  /// Set on an independent branch: its own accounts and data, licensed under the parent company's plan.
  final String parentId, parentName;

  const Membership({
    required this.tenantId,
    required this.stationName,
    required this.role,
    required this.roles,
    required this.stationStatus,
    this.allowModules = const {},
    this.denyModules = const {},
    this.parentId = '',
    this.parentName = '',
  });

  bool get isIndependentBranch => parentId.isNotEmpty;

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
      allowModules: {for (final e in (m['allowModules'] as List?) ?? const []) '$e'},
      denyModules: {for (final e in (m['denyModules'] as List?) ?? const []) '$e'},
      parentId: (s['parentId'] as String?) ?? '',
      parentName: (s['parentName'] as String?) ?? '',
    );
  }
}
