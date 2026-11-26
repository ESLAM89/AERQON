/// Roles inside a station (tenant). Super Admin is a platform-level custom claim, not here.
enum StationRole {
  generalManager('مدير عام'),
  manager('مدير'),
  lab('معمل'),
  operations('تشغيل وصيانة'),
  storekeeper('مخزن'),
  qualityManager('جودة'),
  accountant('مالي'),
  fleet('مركبات'),
  reports('تقارير وتحليل'),
  support('دعم فني'),
  execution('مسؤول التنفيذ'),
  viewer('مشاهدة فقط');

  const StationRole(this.labelAr);
  final String labelAr;

  static StationRole fromString(String? v) =>
      StationRole.values.firstWhere((r) => r.name == v, orElse: () => StationRole.viewer);

  /// Roles shown in the "choose your job" screen.
  static const picker = [generalManager, manager, lab, operations, storekeeper, qualityManager, accountant, fleet, reports, support];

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
  'warehouse': {StationRole.storekeeper, StationRole.accountant, StationRole.operations},
  'equipment': {StationRole.operations, StationRole.fleet, StationRole.accountant},
  'hr': {StationRole.accountant},
  'users': {},
  'expenses': {StationRole.accountant},
  'cheques': {StationRole.accountant},
  'quotations': {StationRole.accountant, StationRole.execution},
  'lab': {StationRole.lab, StationRole.qualityManager},
  'pumps': {StationRole.execution, StationRole.operations, StationRole.fleet},
  'reports': {StationRole.accountant, StationRole.reports},
  'intelligence': {StationRole.accountant, StationRole.reports},
};
