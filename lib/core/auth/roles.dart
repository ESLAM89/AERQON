import 'package:material_ui/material_ui.dart';

/// Departments used to group jobs (role picker, users screen, sign-up).
enum RoleCategory {
  management('الإدارة العليا', Icons.business_center_rounded),
  operations('التشغيل والإنتاج', Icons.factory_rounded),
  quality('الجودة والمعمل', Icons.verified_rounded),
  finance('المالية والضرائب', Icons.account_balance_rounded),
  supply('المخازن والمشتريات', Icons.warehouse_rounded),
  support('التقارير والدعم', Icons.insights_rounded);

  const RoleCategory(this.labelAr, this.icon);
  final String labelAr;
  final IconData icon;
}

/// Roles inside a company (tenant). Super Admin is a platform-level custom claim, not here.
enum StationRole {
  generalManager('مدير عام', RoleCategory.management, Icons.trending_up_rounded),
  manager('مدير', RoleCategory.management, Icons.person_rounded),
  execution('مسؤول التنفيذ', RoleCategory.operations, Icons.engineering_rounded),
  operations('تشغيل وصيانة', RoleCategory.operations, Icons.settings_rounded),
  fleet('مركبات', RoleCategory.operations, Icons.local_shipping_rounded),
  lab('معمل', RoleCategory.quality, Icons.science_rounded),
  qualityManager('جودة', RoleCategory.quality, Icons.verified_user_rounded),
  accountant('مالي', RoleCategory.finance, Icons.calculate_rounded),
  storekeeper('مخزن', RoleCategory.supply, Icons.inventory_2_rounded),
  reports('تقارير وتحليل', RoleCategory.support, Icons.pie_chart_rounded),
  support('دعم فني', RoleCategory.support, Icons.headset_mic_rounded),
  viewer('مشاهدة فقط', RoleCategory.support, Icons.visibility_rounded);

  const StationRole(this.labelAr, this.category, this.icon);
  final String labelAr;
  final RoleCategory category;
  final IconData icon;

  static StationRole fromString(String? v) =>
      StationRole.values.firstWhere((r) => r.name == v, orElse: () => StationRole.viewer);

  /// Roles shown in the "choose your job" screen.
  static const picker = [generalManager, manager, execution, operations, fleet, lab, qualityManager, accountant, storekeeper, reports, support];

  /// [roles] grouped by department, departments in declaration order, empty ones skipped.
  static List<(RoleCategory, List<StationRole>)> grouped([Iterable<StationRole> roles = StationRole.values]) => [
        for (final c in RoleCategory.values)
          if (roles.any((r) => r.category == c)) (c, roles.where((r) => r.category == c).toList()),
      ];

  bool get isOwnerLevel => this == manager || this == generalManager;
  bool get canWriteProduction => isOwnerLevel || this == execution || this == operations;

  /// UI access. The REAL enforcement is in firestore.rules; keep both in sync.
  bool can(String module) => isOwnerLevel || (_access[module]?.contains(this) ?? false);
}

const _access = <String, Set<StationRole>>{
  'execution': {StationRole.execution, StationRole.operations, StationRole.fleet, StationRole.reports, StationRole.accountant},
  'customers': {StationRole.accountant},
  'suppliers': {StationRole.accountant, StationRole.storekeeper},
  'treasury': {StationRole.accountant},
  'banks': {StationRole.accountant},
  'invoices': {StationRole.accountant},
  'tax': {StationRole.accountant},
  'warehouse': {StationRole.storekeeper, StationRole.accountant, StationRole.operations},
  'equipment': {StationRole.operations, StationRole.fleet, StationRole.accountant},
  'hr': {StationRole.accountant},
  'users': {},
  'company': {StationRole.accountant},
  'expenses': {StationRole.accountant},
  'cheques': {StationRole.accountant},
  'quotations': {StationRole.accountant, StationRole.execution},
  'lab': {StationRole.lab, StationRole.qualityManager},
  'pumps': {StationRole.execution, StationRole.operations, StationRole.fleet},
  'reports': {StationRole.accountant, StationRole.reports},
  'intelligence': {StationRole.accountant, StationRole.reports},
  'documents': {StationRole.accountant, StationRole.reports},
};
