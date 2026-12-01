import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/auth_repository.dart';
import 'roles.dart';

/// The signed-in member's own document, watched live: when a manager (or the developer) changes this
/// person's permissions, job or status, it applies immediately without signing out.
class LiveAccess {
  const LiveAccess(this.allow, this.deny, this.active, this.role);
  final Set<String> allow, deny;
  final bool active;
  final String role;

  /// Changes whenever anything that affects the menus changes (used to rebuild the app).
  String get signature => '${(allow.toList()..sort()).join(',')}|${(deny.toList()..sort()).join(',')}|$active|$role';
}

final liveAccessProvider = StreamProvider<LiveAccess?>((ref) {
  final t = ref.watch(selectedTenantProvider);
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  if (t == null || uid == null) return Stream.value(null);
  return FirebaseFirestore.instance.collection('stations').doc(t.tenantId).collection('members').doc(uid).snapshots().map((d) {
    final m = d.data() ?? const <String, dynamic>{};
    final access = LiveAccess(
      {for (final e in (m['allowModules'] as List?) ?? const []) '$e'},
      {for (final e in (m['denyModules'] as List?) ?? const []) '$e'},
      m['active'] != false,
      '${m['role'] ?? t.role.name}',
    );
    AccessOverrides.apply(access.allow, access.deny);
    return access;
  });
});
