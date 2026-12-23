import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/roles.dart';
import '../../../core/config/app_config.dart';
import '../../../core/data/write_util.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../platform/platform_admin.dart';
import '../data/auth_repository.dart';

class NoAccessPage extends ConsumerStatefulWidget {
  const NoAccessPage({super.key});
  @override
  ConsumerState<NoAccessPage> createState() => _NoAccessPageState();
}

class _NoAccessPageState extends ConsumerState<NoAccessPage> {
  final _code = TextEditingController();
  final _plant = TextEditingController();
  bool _busy = false, _sent = false;
  String? _err;

  @override
  void dispose() {
    _code.dispose();
    _plant.dispose();
    super.dispose();
  }

  Future<void> _startTrial(User u, String? requestedRole) async {
    final name = _plant.text.trim();
    if (name.isEmpty) {
      setState(() => _err = 'أدخل اسم المحطة');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final db = FirebaseFirestore.instance;
      final st = db.collection('stations').doc();
      final b = db.batch();
      b.set(st, {
        'name': name,
        'status': 'active',
        'plan': 'trial',
        'trialDays': AppConfig.trialDays,
        'features': [for (final f in kFeatures) f.slug],
        'limits': {'maxTickets': AppConfig.trialMaxTickets},
        'ownerUid': u.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      b.set(st.collection('members').doc(u.uid), {
        'uid': u.uid,
        'role': 'manager',
        'active': true,
        'email': u.email ?? '',
        'name': u.displayName ?? '',
        'createdAt': FieldValue.serverTimestamp(),
      });
      b.set(db.collection('trials').doc(u.uid), {
        'stationId': st.id,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await softWait(b.commit());
      ref.invalidate(membershipsProvider);
    } catch (e) {
      if (mounted) setState(() => _err = 'تعذر بدء التجربة (قد تكون استخدمتها من قبل): $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send(User u, String? requestedRole) async {
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _err = 'أدخل كود المحطة');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await FirebaseFirestore.instance.collection('stations').doc(code).collection('joinRequests').doc(u.uid).set({
        'uid': u.uid,
        'email': u.email ?? '',
        'name': u.displayName ?? '',
        'requestedRole': requestedRole ?? 'viewer',
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      // tell the station managers (best effort)
      FirebaseFirestore.instance.collection('stations').doc(code).collection('notifications').add({
        'type': 'joinRequest',
        'title': 'مستخدم جديد يطلب صلاحية دخول',
        'body': '${u.displayName ?? ''} ${u.email ?? ''} - الوظيفة المطلوبة: ${StationRole.fromString(requestedRole).labelAr}',
        'route': '/users',
        'roles': ['manager', 'generalManager'],
        'readBy': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
        'createdBy': u.uid,
      }).ignore();
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) setState(() => _err = 'تعذر إرسال الطلب: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).valueOrNull;
    final requested = ref.watch(requestedRoleProvider).valueOrNull;
    final memberships = ref.watch(membershipsProvider);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Icon(Icons.lock_outline, size: 52),
                const SizedBox(height: 12),
                const Text('ابدأ مع AERQON', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(user?.email ?? '', textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: TextStyle(color: AppColors.muted)),
                if (user != null)
                  SelectableText('UID: ${user.uid}', textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: TextStyle(color: AppColors.faint, fontSize: 11)),
                if (requested != null) ...[
                  const SizedBox(height: 6),
                  Text('الوظيفة المطلوبة: ${StationRole.fromString(requested).labelAr}', textAlign: TextAlign.center),
                ],
                const SizedBox(height: 20),
                Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('محطة جديدة؟ جرّب مجاناً', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    Text('${AppConfig.trialDays} أيام بكل المميزات - حتى ${AppConfig.trialMaxTickets} بون',
                        style: TextStyle(color: AppColors.muted, fontSize: 12)),
                    const SizedBox(height: 10),
                    TextField(controller: _plant, decoration: const InputDecoration(labelText: 'اسم المحطة', prefixIcon: Icon(Icons.factory_outlined))),
                    const SizedBox(height: 10),
                    PFilledButton(onPressed: _busy || user == null ? null : () => _startTrial(user, requested), child: const Text('ابدأ التجربة المجانية')),
                  ]),
                ),
                Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text('أو انضم لمحطة موجودة', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted))),
                if (_sent)
                  const Text('تم إرسال طلبك لمدير المحطة. بعد موافقته اضغط تحديث.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.success, fontWeight: FontWeight.w700))
                else ...[
                  TextField(controller: _code, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'كود المحطة (يعطيه لك المدير)', prefixIcon: Icon(Icons.vpn_key_outlined))),
                  const SizedBox(height: 10),
                  PFilledButton(onPressed: _busy || user == null ? null : () => _send(user, requested), child: const Text('إرسال طلب انضمام')),
                ],
                if (_err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_err!, style: const TextStyle(color: AppColors.danger, fontSize: 12))),
                if (memberships.hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('تعذر قراءة بيانات المحطة:\n${memberships.error}', textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: AppColors.danger)),
                  ),
                const SizedBox(height: 16),
                if (ref.watch(isPlatformAdminProvider).valueOrNull == true) ...[
                  PFilledButton(onPressed: () => context.push('/platform'), child: const Text('لوحة المطور')),
                  const SizedBox(height: 8),
                ],
                POutlinedButton(onPressed: () => ref.invalidate(membershipsProvider), child: const Text('تحديث')),
                const SizedBox(height: 8),
                TextButton(onPressed: () => ref.read(authRepositoryProvider).signOut(), child: const Text('تسجيل الخروج')),
                TextButton(onPressed: () => context.push('/account'), child: const Text('حذف الحساب', style: TextStyle(color: AppColors.danger))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
