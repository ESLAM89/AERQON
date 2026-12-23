import 'package:material_ui/material_ui.dart';

import '../auth/roles.dart';
import '../config/app_config.dart';
import '../license/license.dart';
import '../theme/app_colors.dart';

/// One "app" in the ERP launcher.
class AppModule {
  const AppModule(this.title, this.icon, this.route, this.permission, {this.keywords = ''});
  final String title, route;
  final IconData icon;
  /// Key checked with [StationRole.can] and mapped to a paid feature by [kModuleFeature].
  final String permission;
  final String keywords; // extra words for the launcher search
}

/// A group of apps (sales, production, finance...).
class ModuleCategory {
  const ModuleCategory(this.id, this.title, this.icon, this.color, this.modules);
  final String id, title;
  final IconData icon;
  final Color color;
  final List<AppModule> modules;
}

const kCategories = <ModuleCategory>[
  ModuleCategory('sales', 'المبيعات والعملاء', Icons.storefront_rounded, AppColors.primaryBright, [
    AppModule('العملاء', Icons.groups_rounded, '/customers', 'customers', keywords: 'كشف حساب تحصيل'),
    AppModule('عروض الأسعار', Icons.request_quote_rounded, '/quotations', 'quotations', keywords: 'ختم عرض سعر'),
    AppModule('فواتير المبيعات', Icons.receipt_long_rounded, '/invoices', 'invoices', keywords: 'فاتورة ضريبية الكترونية ETA'),
  ]),
  ModuleCategory('production', 'الإنتاج والجودة', Icons.factory_rounded, AppColors.accent, [
    AppModule('تقارير محطة الخلط (الباتشات)', Icons.precision_manufacturing_rounded, '/batching', 'batching', keywords: 'باتش برنامج المحطة ملف رفع تلقائي فلاشة'),
    AppModule('الإنتاج والصبات', Icons.precision_manufacturing_rounded, '/execution', 'execution', keywords: 'بون رحلات'),
    AppModule('تبادل الخرسانة مع المحطات', Icons.swap_horiz_rounded, '/exchange', 'exchange', keywords: 'محطة تانية سلفة امتار خدت مني كشف رصيد سواق خلاطة'),
    AppModule('أوامر التشغيل', Icons.engineering_rounded, '/work-orders', 'workOrders', keywords: 'أمر تشغيل عمال موافقة'),
    AppModule('حجوزات المضخات', Icons.water_rounded, '/pumps', 'pumps'),
    AppModule('فحوصات المكعبات', Icons.science_rounded, '/lab', 'lab', keywords: 'معمل'),
    AppModule('تقارير التكسير', Icons.assignment_turned_in_rounded, '/lab/reports', 'lab', keywords: 'مكعبات ختم المعمل تقرير'),
    AppModule('الخلطات', Icons.layers_rounded, '/mixes', 'lab', keywords: 'تصميم'),
  ]),
  ModuleCategory('supply', 'المشتريات والمخازن', Icons.warehouse_rounded, AppColors.teal, [
    AppModule('الموردون', Icons.store_rounded, '/suppliers', 'suppliers', keywords: 'مشتريات سداد'),
    AppModule('المخازن والخامات', Icons.inventory_2_rounded, '/warehouse', 'warehouse', keywords: 'صرف مواد'),
    AppModule('جرد المخازن', Icons.inventory_rounded, '/stock-count', 'stockCount', keywords: 'جرد اعتماد فروق'),
  ]),
  ModuleCategory('finance', 'المالية والبنوك', Icons.account_balance_rounded, AppColors.success, [
    AppModule('الخزينة', Icons.account_balance_wallet_rounded, '/treasury', 'treasury', keywords: 'نقدية'),
    AppModule('البنوك والحسابات', Icons.account_balance_rounded, '/banks', 'banks', keywords: 'ايداع تحويل تسوية كشف'),
    AppModule('المصروفات', Icons.payments_rounded, '/expenses', 'expenses'),
    AppModule('الشيكات', Icons.money_rounded, '/cheques', 'cheques'),
    AppModule('مراجعة واعتماد التعديلات', Icons.fact_check_rounded, '/approvals', 'approvals', keywords: 'تعديل حركة محاسب قانوني مدير مالي'),
    AppModule('سجل التعديلات والحذف', Icons.history_rounded, '/audit-log', 'approvals', keywords: 'مين عدل مين حذف مراجعة صلاحيات'),
    AppModule('ملخص حسابات اليوم', Icons.summarize_rounded, '/daily-summary', 'dailySummary', keywords: 'يومي تقرير'),
  ]),
  ModuleCategory('costing', 'التكاليف والحسابات العامة', Icons.calculate_rounded, AppColors.teal, [
    AppModule('تكلفة المتر المكعب', Icons.calculate_rounded, '/costing/m3', 'costing', keywords: 'خلطة سعر بيع هامش ربح تشغيل'),
    AppModule('متوسط التكلفة اليومية', Icons.today_rounded, '/costing/daily', 'costing', keywords: 'خلاطات مضخات سولار صافي ربح اليوم'),
    AppModule('اليومية الأمريكية', Icons.menu_book_rounded, '/accounting/journal', 'accounting', keywords: 'قيود مدين دائن قيد يدوي'),
    AppModule('دفتر الأستاذ', Icons.library_books_rounded, '/accounting/ledger', 'accounting', keywords: 'حساب رصيد'),
    AppModule('ميزان المراجعة', Icons.balance_rounded, '/accounting/trial', 'accounting', keywords: 'أرصدة متزن'),
    AppModule('قائمة الدخل (أرباح وخسائر)', Icons.trending_up_rounded, '/accounting/income', 'accounting', keywords: 'ميزان مرابحة ربح خسارة'),
    AppModule('الميزانية العمومية', Icons.account_balance_rounded, '/accounting/balance', 'accounting', keywords: 'مركز مالي أصول خصوم'),
  ]),
  ModuleCategory('tax', 'الضرائب والفاتورة الإلكترونية', Icons.gavel_rounded, AppColors.pink, [
    AppModule('الفواتير الإلكترونية', Icons.qr_code_2_rounded, '/invoices?eta=1', 'invoices', keywords: 'ETA منظومة'),
    AppModule('إقرار القيمة المضافة', Icons.percent_rounded, '/tax/vat', 'tax', keywords: 'ضريبة خصم منبع'),
    AppModule('إعدادات الضرائب', Icons.tune_rounded, '/company', 'company', keywords: 'رقم تسجيل نشاط ETA'),
  ]),
  ModuleCategory('fleet', 'الأسطول والمعدات', Icons.local_shipping_rounded, AppColors.warning, [
    AppModule('المعدات والسيارات', Icons.local_shipping_rounded, '/equipment', 'equipment', keywords: 'وقود صيانة خلاطة'),
  ]),
  ModuleCategory('hr', 'الموارد البشرية', Icons.badge_rounded, AppColors.violet, [
    AppModule('العاملون', Icons.badge_rounded, '/employees', 'hr'),
    AppModule('الحضور والانصراف', Icons.fingerprint, '/attendance', 'hr'),
    AppModule('الرواتب', Icons.payments_outlined, '/payroll', 'hr'),
    AppModule('السلف', Icons.request_page_rounded, '/advances', 'hr'),
    AppModule('الإجازات', Icons.beach_access_rounded, '/leaves', 'hr'),
  ]),
  ModuleCategory('analytics', 'التقارير والتحليل', Icons.insights_rounded, AppColors.info, [
    AppModule('التقارير المالية', Icons.bar_chart_rounded, '/reports', 'reports'),
    AppModule('كشوف حسابات العملاء', Icons.people_alt_rounded, '/reports/customers', 'reports', keywords: 'أرصدة مديونية'),
    AppModule('الكشف المالي الشهري', Icons.calendar_month_rounded, '/reports/monthly', 'reports', keywords: 'خزينة بنوك مقبوضات مدفوعات'),
    AppModule('التحليل واتخاذ القرار', Icons.insights_rounded, '/intelligence', 'intelligence'),
    AppModule('التوصيات والاعتماد', Icons.lightbulb_rounded, '/recommendations', 'intelligence'),
    if (AppConfig.documentsArchive)
      AppModule('أرشيف المستندات', Icons.cloud_rounded, '/documents', 'documents', keywords: 'سحابة ملفات تصدير'),
  ]),
  ModuleCategory('admin', 'الإدارة والإعدادات', Icons.admin_panel_settings_rounded, AppColors.primary, [
    AppModule('المستخدمون والصلاحيات', Icons.manage_accounts_rounded, '/users', 'users'),
    AppModule('الفروع', Icons.account_tree_rounded, '/branches', 'branches'),
    AppModule('بيانات الشركة', Icons.domain_rounded, '/company', 'company'),
    AppModule('استيراد من Excel', Icons.upload_file_rounded, '/import', 'company', keywords: 'اكسيل اكسل شيت نقل بيانات'),
    AppModule('الاشتراك والباقة', Icons.workspace_premium_rounded, '/subscription', 'company'),
  ]),
];

enum ModuleAccess { open, locked, hidden }

/// hidden: the job may not use it; locked: not in the paid plan; open: usable.
ModuleAccess accessOf(AppModule m, StationRole? role, License lic) {
  if (m.route == '/subscription') return role?.isOwnerLevel ?? false ? ModuleAccess.open : ModuleAccess.hidden;
  if (role == null || !role.can(m.permission)) return ModuleAccess.hidden;
  return lic.has(kModuleFeature[m.permission]) ? ModuleAccess.open : ModuleAccess.locked;
}

/// Categories with only the apps this job can see.
List<ModuleCategory> visibleCategories(StationRole? role, License lic, {String query = ''}) {
  final q = query.trim();
  bool match(ModuleCategory c, AppModule m) =>
      q.isEmpty || m.title.contains(q) || c.title.contains(q) || m.keywords.contains(q);
  return [
    for (final c in kCategories)
      ModuleCategory(c.id, c.title, c.icon, c.color, [
        for (final m in c.modules)
          // only what the plan includes: modules outside the subscription are not shown at all
          if (accessOf(m, role, lic) == ModuleAccess.open && match(c, m)) m,
      ]),
  ].where((c) => c.modules.isNotEmpty).toList();
}
