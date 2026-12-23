import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/license/license.dart';
import '../../../core/security/app_lock.dart';
import '../../../core/tenant/branch_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/data/auth_repository.dart';
import '../../platform/platform_admin.dart';

/// Account, company and app settings.
class MorePage extends ConsumerWidget {
  const MorePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tenant = ref.watch(selectedTenantProvider);
    final role = ref.watch(activeRoleProvider);
    final memberships = ref.watch(membershipsProvider).valueOrNull ?? const [];
    final user = ref.watch(authStateProvider).valueOrNull;
    final lic = ref.watch(licenseProvider);
    final branch = ref.watch(selectedBranchProvider);
    final mode = ref.watch(themeModeProvider);
    if (tenant == null || role == null) return const SizedBox.shrink();
    final name = (user?.displayName?.trim().isNotEmpty ?? false) ? user!.displayName! : (user?.email ?? '');
    final plan = planOf(lic.tier);

    Widget tile(IconData i, String t, VoidCallback onTap, {Color? color, String? sub}) => Panel(
          padding: EdgeInsets.zero,
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: onTap,
            leading: IconBox(i, color ?? AppColors.blue, size: 38),
            title: Text(t, style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
            subtitle: sub == null ? null : Text(sub, style: TextStyle(fontSize: 12, color: AppColors.muted)),
            trailing: Icon(Icons.chevron_left_rounded, color: AppColors.faint),
          ),
        );

    return NavyScaffold(
      title: 'حسابي والإعدادات',
      tab: 3,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Panel(
          child: Row(children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: AppColors.primary,
              child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.ink)),
                Text('${role.labelAr} - ${role.category.labelAr}', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                Text('${tenant.stationName}${branch == null ? '' : ' / ${branch.name}'}', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                const SizedBox(height: 6),
                const SyncBadge(),
              ]),
            ),
          ]),
        ),
        const SectionTitle('الشركة والاشتراك'),
        tile(Icons.workspace_premium_rounded, 'الاشتراك والباقة', () => context.push('/subscription'),
            color: AppColors.gold, sub: lic.isTrial ? 'تجريبي - متبقي ${lic.daysLeft} يوم' : (plan?.title ?? 'اشتراك فعّال')),
        if (role.isOwnerLevel) ...[
          tile(Icons.domain_rounded, 'بيانات الشركة والضرائب', () => context.push('/company'), sub: 'السجل التجاري، رقم التسجيل الضريبي، الفاتورة الإلكترونية'),
          tile(Icons.account_tree_rounded, 'الفروع', () => context.push('/branches'), color: AppColors.teal),
          tile(Icons.manage_accounts_rounded, 'المستخدمون والصلاحيات', () => context.push('/users'), color: AppColors.violet),
          tile(Icons.upload_file_rounded, 'استيراد من Excel', () => context.push('/import'), color: AppColors.success, sub: 'انقل شيتات الخزينة والعملاء والموردين والإنتاجية للتطبيق'),
          tile(Icons.backup_rounded, 'النسخ الاحتياطية', () => context.push('/backups'), color: AppColors.success, sub: 'اعمل نسخة بتاريخها، واسترجع أي نسخة'),
        ],
        if (AppConfig.documentsArchive)
          tile(Icons.cloud_rounded, 'أرشيف المستندات السحابي', () => context.push('/documents'), color: AppColors.info),
        tile(Icons.system_update_rounded, 'التحديثات', () => context.push('/updates'), color: AppColors.teal, sub: 'النسخة الحالية وآخر التحديثات'),
        if (ref.watch(isPlatformAdminProvider).valueOrNull == true)
          tile(Icons.developer_mode_rounded, 'لوحة المطور', () => context.push('/platform'), color: AppColors.violet, sub: 'تفعيل الباقات والتجربة وصلاحيات كل الشركات'),
        const SectionTitle('الأمان'),
        tile(Icons.lock_rounded, 'قفل التطبيق', () => context.push('/security'), color: AppColors.primary,
            sub: ref.watch(appLockProvider).enabled ? 'مفعّل${ref.watch(appLockProvider).bio ? ' + البصمة / Face ID' : ''}' : 'رمز PIN أو البصمة / Face ID'),
        const SectionTitle('المظهر'),
        Panel(
          child: SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_rounded), label: Text('نهاري')),
              ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_rounded), label: Text('ليلي')),
              ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_rounded), label: Text('تلقائي')),
            ],
            selected: {mode},
            onSelectionChanged: (s) => ref.read(themeModeProvider.notifier).set(s.first),
          ),
        ),
        const SectionTitle('الحساب'),
        if (tenant.roles.length > 1)
          tile(Icons.swap_horiz_rounded, 'تغيير الوظيفة', () => ref.read(activeRoleProvider.notifier).state = null),
        if (memberships.length > 1)
          tile(Icons.business_rounded, 'تغيير الشركة', () => ref.read(selectedTenantProvider.notifier).state = null),
        tile(Icons.person_remove_rounded, 'حذف الحساب أو الشركة', () => context.push('/account'), color: AppColors.danger,
            sub: 'حذف حسابك نهائيًا، أو حذف الشركة بكل بياناتها (لمنشئ الشركة)'),
        tile(Icons.logout_rounded, 'تسجيل الخروج', () => ref.read(authRepositoryProvider).signOut(), color: AppColors.danger),
        const SizedBox(height: 8),
        Center(child: Text('${AppConfig.appName} - ${AppConfig.tagline}', style: TextStyle(fontSize: 11, color: AppColors.muted))),
        Center(child: Text('الإصدار ${AppConfig.build}', style: TextStyle(fontSize: 11, color: AppColors.muted))),
      ]),
    );
  }
}
