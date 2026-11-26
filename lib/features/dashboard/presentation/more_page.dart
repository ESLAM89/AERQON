import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/backup/backup_service.dart';
import '../../../core/config/app_config.dart';
import '../../../core/license/license.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/data/auth_repository.dart';

class _Item {
  const _Item(this.label, this.icon, this.route, this.module);
  final String label, route, module;
  final IconData icon;
}

const _items = <_Item>[
  _Item('الخزينة اليومية', Icons.account_balance_wallet_rounded, '/treasury', 'treasury'),
  _Item('الموردون', Icons.store_rounded, '/suppliers', 'suppliers'),
  _Item('المخازن', Icons.inventory_2_rounded, '/warehouse', 'warehouse'),
  _Item('العاملون', Icons.badge_rounded, '/employees', 'hr'),
  _Item('الحضور والانصراف', Icons.fingerprint, '/attendance', 'hr'),
  _Item('الرواتب', Icons.payments_rounded, '/payroll', 'hr'),
  _Item('السلف', Icons.request_page_rounded, '/advances', 'hr'),
  _Item('الإجازات', Icons.beach_access_rounded, '/leaves', 'hr'),
  _Item('المصروفات', Icons.receipt_long_rounded, '/expenses', 'expenses'),
  _Item('الشيكات', Icons.payments_outlined, '/cheques', 'cheques'),
  _Item('عروض الأسعار', Icons.request_quote_rounded, '/quotations', 'quotations'),
  _Item('حجوزات المضخات', Icons.water_rounded, '/pumps', 'pumps'),
  _Item('فحوصات المكعبات', Icons.science_rounded, '/lab', 'lab'),
  _Item('الخلطات', Icons.layers_rounded, '/mixes', 'lab'),
  _Item('التقارير المالية', Icons.bar_chart_rounded, '/reports', 'reports'),
  _Item('التحليل واتخاذ القرار', Icons.insights_rounded, '/intelligence', 'intelligence'),
  _Item('التوصيات والاعتماد', Icons.lightbulb_rounded, '/recommendations', 'intelligence'),
  _Item('المستخدمون والصلاحيات', Icons.admin_panel_settings_rounded, '/users', 'users'),
];

class MorePage extends ConsumerWidget {
  const MorePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tenant = ref.watch(selectedTenantProvider);
    final role = ref.watch(activeRoleProvider);
    final memberships = ref.watch(membershipsProvider).valueOrNull ?? const [];
    final user = ref.watch(authStateProvider).valueOrNull;
    final lic = ref.watch(licenseProvider);
    if (tenant == null || role == null) return const SizedBox.shrink();
    final name = (user?.displayName?.trim().isNotEmpty ?? false) ? user!.displayName! : (user?.email ?? '');

    Widget tile(IconData i, String t, VoidCallback onTap, {Color color = AppColors.blue}) => InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Panel(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(12)),
                child: Icon(i, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink))),
              const Icon(Icons.chevron_left, color: Colors.black26),
            ]),
          ),
        );

    return NavyScaffold(
      title: 'المزيد',
      tab: 4,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Panel(
          child: Row(children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: AppColors.navy,
              child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text('${role.labelAr} - ${tenant.stationName}', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                const SizedBox(height: 4),
                const SyncBadge(),
              ]),
            ),
          ]),
        ),
        const SectionTitle('الوحدات'),
        for (final i in _items.where((i) => role.can(i.module)))
          if (lic.has(kModuleFeature[i.module]))
            tile(i.icon, i.label, () => context.push(i.route))
          else
            tile(Icons.lock_rounded, '${i.label} (غير مفعّلة)', () => context.push('/subscription'), color: Colors.black38),
        tile(Icons.workspace_premium_rounded, 'الاشتراك والتفعيل', () => context.push('/subscription'), color: AppColors.gold),
        if (role.isOwnerLevel) tile(Icons.cloud_download_rounded, 'نسخة احتياطية', () => exportBackup(tenant.tenantId, tenant.stationName), color: AppColors.success),
        const SectionTitle('الحساب'),
        if (tenant.roles.length > 1)
          tile(Icons.swap_horiz_rounded, 'تغيير الوظيفة', () => ref.read(activeRoleProvider.notifier).state = null),
        if (memberships.length > 1)
          tile(Icons.business_rounded, 'تغيير المحطة', () => ref.read(selectedTenantProvider.notifier).state = null),
        tile(Icons.logout_rounded, 'تسجيل الخروج', () => ref.read(authRepositoryProvider).signOut(), color: AppColors.danger),
      ]),
    );
  }
}
