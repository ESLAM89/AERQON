import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/entity_repo.dart';
import '../../../core/license/license.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/util/fmt.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/data/auth_repository.dart';
import '../../operations/operations_repository.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tenant = ref.watch(selectedTenantProvider);
    final role = ref.watch(activeRoleProvider);
    if (tenant == null || role == null) return const SizedBox.shrink();
    final user = ref.watch(authStateProvider).valueOrNull;
    final full = (user?.displayName?.trim().isNotEmpty ?? false) ? user!.displayName!.trim() : (user?.email ?? '').split('@').first;
    final first = full.split(' ').first;
    final now = DateTime.now();
    final lic = ref.watch(licenseProvider);

    return Scaffold(
      backgroundColor: AppColors.navy,
      bottomNavigationBar: const AppBottomNav(current: 0),
      body: Column(children: [
        Stack(children: [
          SizedBox(
            height: 210,
            width: double.infinity,
            child: Image.asset('assets/images/aerqon_home.jpg', fit: BoxFit.cover, alignment: Alignment.center),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black.withValues(alpha: .45), Colors.transparent],
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(now.hour < 12 ? 'صباح الخير' : 'مساء الخير', style: const TextStyle(color: Colors.white70, fontSize: 14)),
                    Text(first.isEmpty ? 'مرحباً' : first, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text('${role.labelAr} - ${tenant.stationName}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                    Text(arabicDate(now), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ]),
                ),
                const SyncBadge(light: true),
                const SizedBox(width: 8),
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.white,
                  child: Text(first.isEmpty ? '?' : first.characters.first.toUpperCase(),
                      style: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.w800, fontSize: 20)),
                ),
              ]),
            ),
          ),
        ]),
        Expanded(
          child: Container(
            decoration: const BoxDecoration(color: AppColors.lightGray, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                if (lic.isTrial) const _LicenseBanner(),
                if (role.can('execution')) const _Operations(),
                if (role.can('treasury') && lic.has('finance')) const _Finance(),
                if (!role.can('treasury') && !role.can('execution'))
                  const Padding(padding: EdgeInsets.all(24), child: Text('اختر الوحدة المناسبة من تبويب المزيد')),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

Widget _grid(List<Widget> kids) => GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 1.45,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      children: kids,
    );

class _Operations extends ConsumerWidget {
  const _Operations();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pours = ref.watch(poursProvider);
    final tickets = ref.watch(ticketsProvider).valueOrNull ?? const <Ticket>[];
    if (pours.hasError) {
      return Panel(
        child: Text('تعذر تحميل البيانات:\n${pours.error}',
            textDirection: TextDirection.ltr, style: const TextStyle(color: AppColors.danger, fontSize: 11)),
      );
    }
    final ps = pours.valueOrNull ?? const <Pour>[];
    int n(PourStatus s) => ps.where((p) => p.status == s).length;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final today = tickets.where((t) => !t.createdAt.isBefore(start)).toList();
    final todayQty = today.fold<double>(0, (a, t) => a + t.qty);
    final trucks = tickets.where((t) => t.status == 'onTrip').length;
    final active = ps.where((p) => p.status != PourStatus.finished).take(6).toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _grid([
        KpiTile('عدد الرحلات', '${today.length}', 'رحلة', Icons.local_shipping_rounded, AppColors.blue, AppColors.blueTint, sub: '$trucks في الطريق الآن'),
        KpiTile('إنتاج اليوم', money(todayQty), 'م³', Icons.water_drop_rounded, AppColors.warning, AppColors.orangeTint, sub: 'من ${today.length} بون'),
        KpiTile('صبات شغالة', '${n(PourStatus.running)}', 'صبة', Icons.play_circle_rounded, AppColors.success, AppColors.greenTint, sub: '${n(PourStatus.inProgress)} قيد التنفيذ'),
        KpiTile('صبات منتهية', '${n(PourStatus.finished)}', 'صبة', Icons.check_circle_rounded, AppColors.blue, AppColors.blueTint, sub: 'إجمالي ${ps.length} صبة'),
      ]),
      const SizedBox(height: 18),
      const Text('أعمال اليوم', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
      const SizedBox(height: 10),
      if (active.isEmpty)
        const Panel(child: Text('لا توجد صبات جارية الآن. أضف صبة جديدة من تبويب الإنتاجية.')),
      for (var i = 0; i < active.length; i++)
        Appear(
          index: i,
          child: Panel(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: AppColors.blueTint, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.construction_rounded, color: AppColors.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(active[i].customerName, style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink)),
                  Text('${active[i].site} - ${methodAr(active[i].method)}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Pill(active[i].status.labelAr, active[i].status == PourStatus.running ? AppColors.success : AppColors.warning),
                const SizedBox(height: 4),
                Text('${money(active[i].deliveredQty)} / ${money(active[i].requiredQty)} م³', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
            ]),
          ),
        ),
    ]);
  }
}

class _Finance extends ConsumerWidget {
  const _Finance();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bal = ref.watch(docProvider(('meta', 'treasury'))).valueOrNull?.n('balance') ?? 0;
    final cust = ref.watch(docsProvider('customers')).valueOrNull ?? const <Doc>[];
    final sup = ref.watch(docsProvider('suppliers')).valueOrNull ?? const <Doc>[];
    final rec = cust.fold<double>(0, (a, c) => a + c.n('openingBalance') + c.n('totalSales') - c.n('totalPaid'));
    final pay = sup.fold<double>(0, (a, s) => a + s.n('openingBalance') + s.n('totalPurchases') - s.n('totalPaid'));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 18),
      const Text('الحسابات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
      const SizedBox(height: 10),
      _grid([
        KpiTile('رصيد الخزينة', money(bal), 'ج.م', Icons.savings_rounded, AppColors.blue, AppColors.blueTint),
        KpiTile('مستحقات العملاء', money(rec), 'ج.م', Icons.trending_up_rounded, AppColors.success, AppColors.greenTint, sub: '${cust.length} عميل'),
        KpiTile('مستحقات الموردين', money(pay), 'ج.م', Icons.trending_down_rounded, AppColors.warning, AppColors.orangeTint, sub: '${sup.length} مورد'),
      ]),
    ]);
  }
}

class _LicenseBanner extends ConsumerWidget {
  const _LicenseBanner();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lic = ref.watch(licenseProvider);
    final used = (ref.watch(ticketsProvider).valueOrNull ?? const <Ticket>[]).length;
    final cap = lic.maxTickets;
    final urgent = lic.daysLeft <= 2;
    final color = urgent ? AppColors.warning : AppColors.blue;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => context.push('/subscription'),
      child: Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.workspace_premium_rounded, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text('نسخة تجريبية - متبقي ${lic.daysLeft} يوم',
                  style: TextStyle(fontWeight: FontWeight.w800, color: color)),
            ),
            const Text('تفعيل', style: TextStyle(color: AppColors.blue, fontWeight: FontWeight.w700)),
            const Icon(Icons.chevron_left, color: AppColors.blue),
          ]),
          if (cap > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: (used / cap).clamp(0, 1).toDouble(), minHeight: 8, color: color, backgroundColor: AppColors.border),
            ),
            const SizedBox(height: 4),
            Text('$used من $cap بون في النسخة التجريبية', style: const TextStyle(fontSize: 11, color: Colors.black54)),
          ],
        ]),
      ),
    );
  }
}
