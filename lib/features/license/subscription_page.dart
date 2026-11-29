import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/backup/backup_service.dart';
import '../../core/config/app_config.dart';
import '../../core/data/write_util.dart';
import '../../core/license/license.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';

class SubscriptionPage extends ConsumerStatefulWidget {
  const SubscriptionPage({super.key});
  @override
  ConsumerState<SubscriptionPage> createState() => _SubscriptionPageState();
}

class _SubscriptionPageState extends ConsumerState<SubscriptionPage> {
  final _picked = <String>{};
  bool _busy = false;
  String? _msg;

  Future<void> _request(String tenantId, String email) async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      await softWait(FirebaseFirestore.instance.collection('stations').doc(tenantId).collection('upgradeRequests').add({
        'features': _picked.toList(),
        'email': email,
        'createdAt': FieldValue.serverTimestamp(),
      }));
      setState(() => _msg = 'تم إرسال طلب التفعيل. سيتم التفعيل فور الدفع.');
    } catch (e) {
      setState(() => _msg = 'تعذر الإرسال: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lic = ref.watch(licenseProvider);
    final t = ref.watch(selectedTenantProvider);
    final user = ref.watch(authStateProvider).valueOrNull;
    final role = ref.watch(activeRoleProvider);
    if (t == null) return const SizedBox.shrink();
    final expired = !lic.active;
    final title = expired
        ? lic.reason
        : lic.isTrial
            ? 'نسخة تجريبية - متبقي ${lic.daysLeft} يوم'
            : 'اشتراك فعّال';
    return NavyScaffold(
      title: 'الاشتراك',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          child: Column(children: [
            Icon(expired ? Icons.lock_clock_rounded : Icons.verified_rounded, size: 48, color: expired ? AppColors.danger : AppColors.success),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            if (expired)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('بياناتك محفوظة بالكامل وتعود فوراً عند التفعيل.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
              ),
            if (lic.paidUntil != null)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text('ينتهي في ${dateStr(lic.paidUntil!)}')),
          ]),
        ),
        const SectionTitle('الوحدات'),
        for (final f in kFeatures)
          Panel(
            padding: const EdgeInsets.all(8),
            child: CheckboxListTile(
              value: lic.has(f.slug) || _picked.contains(f.slug),
              onChanged: lic.has(f.slug) ? null : (v) => setState(() => v! ? _picked.add(f.slug) : _picked.remove(f.slug)),
              secondary: Icon(f.icon, color: AppColors.blue),
              title: Text(f.title, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(lic.has(f.slug) ? 'مفعّلة' : f.desc, style: TextStyle(fontSize: 12, color: lic.has(f.slug) ? AppColors.success : Colors.black54)),
            ),
          ),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('كود المحطة (أرسله عند طلب التفعيل)', style: TextStyle(fontSize: 12, color: Colors.black54)),
            SelectableText(t.tenantId, textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
        ),
        if (_msg != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_msg!, textAlign: TextAlign.center)),
        PFilledButton(
          onPressed: _busy || _picked.isEmpty ? null : () => _request(t.tenantId, user?.email ?? ''),
          child: const Text('طلب تفعيل الوحدات المحددة'),
        ),
        if (AppConfig.supportWhatsapp.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Text('أو تواصل واتساب: ${AppConfig.supportWhatsapp}', textAlign: TextAlign.center)),
        const SizedBox(height: 8),
        if (role?.isOwnerLevel ?? false)
          POutlinedButton(onPressed: () => exportBackup(t.tenantId, t.stationName), child: const Text('تصدير نسخة احتياطية')),
        if (expired) ...[
          const SizedBox(height: 8),
          TextButton(onPressed: () => ref.read(authRepositoryProvider).signOut(), child: const Text('تسجيل الخروج')),
        ] else
          TextButton(onPressed: () => context.pop(), child: const Text('رجوع')),
      ]),
    );
  }
}
