import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/auth/roles.dart';
import '../domain/membership.dart';

class AuthRepository {
  AuthRepository(this._auth, this._db);
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  Future<void> signIn(String email, String password) async {
    final cred = await _auth.signInWithEmailAndPassword(email: email.trim(), password: password);
    await _upsertProfile(cred.user);
  }

  /// users/{uid}: basic profile, written on every sign-in. Best-effort (never blocks login).
  Future<void> _upsertProfile(User? u, {String? name, String? requestedRole}) async {
    if (u == null) return;
    try {
      final ref = _db.collection('users').doc(u.uid);
      final exists = (await ref.get()).exists;
      await ref.set(<String, Object?>{
        'email': u.email,
        'displayName': name ?? u.displayName,
        if (requestedRole != null) 'requestedRole': requestedRole,
        'lastLoginAt': FieldValue.serverTimestamp(),
        if (!exists) 'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  /// [requestedRole] is only a REQUEST shown to the station manager; it grants nothing.
  Future<void> signUp(String name, String email, String password, {String? requestedRole}) async {
    final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(), password: password);
    await cred.user?.updateDisplayName(name.trim());
    await _upsertProfile(cred.user, name: name.trim(), requestedRole: requestedRole);
  }

  /// Returns normally (without signing in) if the user cancels the Google dialog.
  Future<void> signInWithGoogle() async {
    if (kIsWeb) {
      final c = await _auth.signInWithPopup(GoogleAuthProvider());
      await _upsertProfile(c.user);
      return;
    }
    final account = await GoogleSignIn().signIn();
    if (account == null) return; // cancelled
    final tokens = await account.authentication;
    final credential = GoogleAuthProvider.credential(
        accessToken: tokens.accessToken, idToken: tokens.idToken);
    final c = await _auth.signInWithCredential(credential);
    await _upsertProfile(c.user);
  }

  Future<void> signInWithApple() async {
    final provider = AppleAuthProvider()..addScope('email')..addScope('name');
    if (kIsWeb) {
      final c = await _auth.signInWithPopup(provider);
      await _upsertProfile(c.user);
    } else {
      final c = await _auth.signInWithProvider(provider);
      await _upsertProfile(c.user);
    }
  }

  Future<void> signOut() async {
    if (!kIsWeb) {
      try {
        await GoogleSignIn().signOut();
      } catch (_) {}
    }
    await _auth.signOut();
  }

  /// All active memberships of the user (collection group query on `members`).
  Future<List<Membership>> fetchMemberships(String uid) async {
    final snap = await _db
        .collectionGroup('members')
        .where('uid', isEqualTo: uid)
        .where('active', isEqualTo: true)
        .get();

    final result = <Membership>[];
    for (final m in snap.docs) {
      final stationRef = m.reference.parent.parent; // stations/{tenantId}
      if (stationRef == null) continue;
      final station = await stationRef.get();
      if (!station.exists) continue;
      result.add(Membership.fromDocs(m, station));
    }
    return result;
  }

  /// Arabic, user-friendly message for Firebase Auth errors.
  static String messageFor(Object e) {
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'invalid-email':
          return 'صيغة البريد الإلكتروني غير صحيحة.';
        case 'user-disabled':
          return 'تم إيقاف هذا الحساب. تواصل مع مدير المحطة.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'البريد الإلكتروني أو كلمة المرور غير صحيحة.';
        case 'too-many-requests':
          return 'محاولات كثيرة. انتظر قليلاً ثم حاول مرة أخرى.';
        case 'email-already-in-use':
          return 'هذا البريد مسجل بالفعل. جرّب تسجيل الدخول.';
        case 'weak-password':
          return 'كلمة المرور ضعيفة. استخدم 8 أحرف على الأقل.';
        case 'account-exists-with-different-credential':
          return 'هذا البريد مسجل بطريقة دخول أخرى.';
        case 'canceled':
        case 'web-context-canceled':
        case 'popup-closed-by-user':
        case 'cancelled-popup-request':
          return 'تم إلغاء تسجيل الدخول.';
        case 'network-request-failed':
          return 'لا يوجد اتصال بالإنترنت. تأكد من الشبكة وحاول مرة أخرى.';
      }
    }
    return 'حدث خطأ غير متوقع. حاول مرة أخرى.';
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(FirebaseAuth.instance, FirebaseFirestore.instance),
);

final authStateProvider =
    StreamProvider<User?>((ref) => ref.watch(authRepositoryProvider).authStateChanges());

final membershipsProvider = FutureProvider<List<Membership>>((ref) async {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return [];
  return ref.watch(authRepositoryProvider).fetchMemberships(user.uid);
});

/// The station the user is currently working in. Every data query must be scoped by this tenantId.
final selectedTenantProvider = StateProvider<Membership?>((ref) {
  // reset when the user changes / signs out
  ref.watch(authStateProvider.select((a) => a.valueOrNull?.uid));
  return null;
});

/// The job/role view the user chose after picking a station (limited by their membership role).
final activeRoleProvider = StateProvider<StationRole?>((ref) {
  ref.watch(selectedTenantProvider);
  return null;
});

/// Job the user asked for at sign-up (users/{uid}.requestedRole), shown while waiting for approval.
final requestedRoleProvider = FutureProvider<String?>((ref) async {
  final u = ref.watch(authStateProvider).valueOrNull;
  if (u == null) return null;
  final d = await FirebaseFirestore.instance.collection('users').doc(u.uid).get();
  return d.data()?['requestedRole'] as String?;
});
