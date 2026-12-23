import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../../core/auth/roles.dart';
import '../../core/backup/backup_service.dart';

/// Every sub-collection a station can hold. Deleting a station walks all of them.
/// Keep in sync with new collections (kModuleCollections / kBackupCollections cover most).
final List<String> kStationCollections =
    {
        ...kBackupCollections,
        ...kModuleCollections.values.expand((c) => c),
        'pours', 'tickets', 'settings', 'branches', 'attachments', 'workOrders', 'stockCounts', 'changeRequests',
        'notifications', 'joinRequests', 'upgradeRequests', 'branchMembers', 'childStations',
        'postings', 'ledgerMonths', 'backups', 'backupBlobs', 'documents', 'documentBlobs',
        // members last: the owner's own membership goes just before the station document
        'members',
      }.toList()
      ..remove('members')
      ..add('members');

/// The user still owns a company: it must be deleted (or handed over) before the account.
class OwnsStationsException implements Exception {
  OwnsStationsException(this.names);
  final List<String> names;
}

/// The station has independent branches: each branch is deleted first.
class HasBranchesException implements Exception {
  HasBranchesException(this.names);
  final List<String> names;
}

class AccountDeletion {
  AccountDeletion([FirebaseAuth? auth, FirebaseFirestore? db]) : _auth = auth ?? FirebaseAuth.instance, _db = db ?? FirebaseFirestore.instance;
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  User get _user {
    final u = _auth.currentUser;
    if (u == null) throw StateError('not signed in');
    return u;
  }

  /// How the user signs in: 'password', 'google.com' or 'apple.com'.
  String get provider {
    final ids = _user.providerData.map((p) => p.providerId).toList();
    if (ids.contains('password')) return 'password';
    if (ids.contains('google.com')) return 'google.com';
    if (ids.contains('apple.com')) return 'apple.com';
    return ids.isEmpty ? 'password' : ids.first;
  }

  /// Firebase only deletes an account after a recent sign-in, so we always confirm the identity first.
  /// [password] is needed for e-mail accounts. Returns false if the user cancelled.
  Future<bool> reauthenticate({String? password}) async {
    final u = _user;
    switch (provider) {
      case 'google.com':
        if (kIsWeb) {
          await u.reauthenticateWithPopup(GoogleAuthProvider());
          return true;
        }
        final account = await GoogleSignIn().signIn();
        if (account == null) return false;
        final t = await account.authentication;
        await u.reauthenticateWithCredential(GoogleAuthProvider.credential(accessToken: t.accessToken, idToken: t.idToken));
        return true;
      case 'apple.com':
        final p = AppleAuthProvider();
        if (kIsWeb) {
          await u.reauthenticateWithPopup(p);
        } else {
          await u.reauthenticateWithProvider(p);
        }
        return true;
      default:
        await u.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email ?? '', password: password ?? ''));
        return true;
    }
  }

  /// Companies created by this user that still exist.
  Future<List<({String id, String name})>> ownedStations() async {
    final uid = _user.uid;
    final mine = await _db.collectionGroup('members').where('uid', isEqualTo: uid).get();
    final out = <({String id, String name})>[];
    for (final m in mine.docs) {
      final st = m.reference.parent.parent;
      if (st == null) continue;
      try {
        final s = await st.get();
        if (s.exists && s.data()?['ownerUid'] == uid) out.add((id: s.id, name: (s.data()?['name'] ?? '') as String));
      } catch (_) {}
    }
    return out;
  }

  /// Deletes the signed-in user's account and personal data:
  /// their memberships and join requests in every company, the profile document and the login itself.
  /// Records they entered (tickets, payments...) stay with the company, which owns them.
  /// Call [reauthenticate] first.
  Future<void> deleteAccount() async {
    final u = _user;
    final owned = await ownedStations();
    if (owned.isNotEmpty) throw OwnsStationsException([for (final s in owned) s.name]);

    for (final group in ['members', 'joinRequests']) {
      final snap = await _db.collectionGroup(group).where('uid', isEqualTo: u.uid).get();
      for (final d in snap.docs) {
        await d.reference.delete();
      }
    }
    await _db.collection('users').doc(u.uid).delete();
    if (!kIsWeb) {
      try {
        await GoogleSignIn().signOut();
      } catch (_) {}
    }
    await u.delete();
  }

  /// Is a deletion of this station already under way (started earlier and interrupted)?
  Future<bool> deletionStarted(String tenantId) async {
    final s = await _db.collection('stations').doc(tenantId).get();
    return (s.data()?['deletingBy'] as String?) == _user.uid;
  }

  /// Deletes the whole company: every record in every collection, then the company itself.
  /// Only the user who created the company may do it. Safe to run again after an interruption
  /// (lost network, daily quota): it continues where it stopped.
  /// [onProgress] gets the collection being deleted and the running count of deleted records.
  Future<int> deleteStation(String tenantId, {void Function(String collection, int deleted)? onProgress}) async {
    final uid = _user.uid;
    final st = _db.collection('stations').doc(tenantId);
    final snap = await st.get();
    final data = snap.data() ?? const <String, dynamic>{};
    if (data['ownerUid'] != uid) throw StateError('only the company creator can delete it');

    final children = await st.collection('childStations').get();
    final alive = <String>[];
    for (final c in children.docs) {
      if ((await _db.collection('stations').doc(c.id).get()).exists) alive.add((c.data()['name'] ?? c.id) as String);
    }
    if (alive.isNotEmpty) throw HasBranchesException(alive);

    if (data['deletingBy'] != uid) {
      await st.update({'deletingBy': uid, 'deletingAt': FieldValue.serverTimestamp()});
    }

    var deleted = 0;
    for (final c in kStationCollections) {
      onProgress?.call(c, deleted);
      while (true) {
        final page = await st.collection(c).limit(300).get();
        var docs = page.docs;
        // the owner's own membership goes last, so the rules keep recognising them until the end
        if (c == 'members') docs = [...docs.where((d) => d.id != uid), ...docs.where((d) => d.id == uid)];
        if (docs.isEmpty) break;
        final b = _db.batch();
        for (final d in docs) {
          b.delete(d.reference);
        }
        await b.commit();
        deleted += docs.length;
        onProgress?.call(c, deleted);
        if (docs.length < 300) break;
      }
    }

    await st.delete();
    // an independent branch: remove it from the parent company's list (best effort)
    final parent = data['parentId'] as String?;
    if (parent != null && parent.isNotEmpty) {
      try {
        await _db.collection('stations').doc(parent).collection('childStations').doc(tenantId).delete();
      } catch (_) {}
    }
    return deleted;
  }

  /// Arabic message for errors shown on the deletion screen.
  static String messageFor(Object e) {
    if (e is OwnsStationsException) {
      return 'أنت منشئ الشركة: ${e.names.join('، ')}.\nاحذف الشركة الأول من نفس الشاشة، أو تواصل معنا لنقل ملكيتها، وبعدين احذف حسابك.';
    }
    if (e is HasBranchesException) {
      return 'للشركة فروع مستقلة: ${e.names.join('، ')}.\nاحذف كل فرع الأول (ادخل عليه واحذفه من نفس الشاشة)، وبعدين احذف الشركة.';
    }
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'wrong-password':
        case 'invalid-credential':
          return 'كلمة المرور غير صحيحة.';
        case 'requires-recent-login':
          return 'لازم تأكيد الدخول من جديد قبل الحذف. حاول مرة أخرى.';
        case 'user-mismatch':
          return 'سجلت الدخول بحساب مختلف. استخدم نفس الحساب.';
        case 'network-request-failed':
          return 'لا يوجد اتصال بالإنترنت.';
      }
      return e.message ?? e.code;
    }
    if (e is FirebaseException && e.code == 'resource-exhausted') {
      return 'تم الوصول لحد العمليات اليومي للباقة المجانية. اللي اتحذف اتحذف، كمّل الحذف بكرة من نفس الشاشة.';
    }
    if (e is FirebaseException && e.code == 'permission-denied') {
      return 'مفيش صلاحية للحذف. تأكد إن قواعد الأمان الجديدة اترفعت على Firebase.';
    }
    return '$e';
  }
}
