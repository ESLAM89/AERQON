import 'package:material_ui/material_ui.dart';

class AppConfig {
  static const appName = 'AERQON';
  static const tagline = 'منصة إدارة محطات الخرسانة الجاهزة';
  /// Support number for activation requests, international format without "+", e.g. 201001234567
  static const supportWhatsapp = '';
  static const trialDays = 7;
  static const trialMaxTickets = 50;
  static const currency = 'ج.م';
  /// Shown at the bottom of the settings screen: confirms which build is running on the device.
  static const build = '2026.12.25 (استيراد Excel: ملفات بتنسيقات أرقام خاصة)';
  /// true only after the Cloud Functions in functions/ are deployed (needs the Firebase Blaze plan).
  /// While false (free Spark plan) the accounting is computed in the app and the "build books" button is hidden.
  static const serverBooks = false;
  /// true only when Cloud Storage for Firebase is enabled (needs the Blaze plan). While false, files saved to
  /// the company archive are kept inside Firestore in chunks (see BlobStore), which works on the free plan.
  static const cloudStorage = false;

  /// The company documents archive (export -> save to the company cloud). Hidden for now: on the
  /// free plan the files would eat the daily Firestore quota. Set to true to bring the screen back.
  static const documentsArchive = false;
  /// Largest file accepted by the archive while it is kept in Firestore.
  static const archiveMaxBytes = 8 * 1024 * 1024;
}

/// A paid add-on. `slug` is stored in stations/{id}.features[].
class Feature {
  const Feature(this.slug, this.title, this.desc, this.icon);
  final String slug, title, desc;
  final IconData icon;
}

const kFeatures = <Feature>[
  Feature('finance', 'الحسابات والخزينة', 'الخزينة، كشوف العملاء والموردين، التحصيل والسداد، المصروفات والشيكات', Icons.account_balance_wallet_rounded),
  Feature('banking', 'البنوك والتسوية البنكية', 'الحسابات البنكية، الإيداع والتحويل، استيراد كشف البنك والمطابقة الآلية', Icons.account_balance_rounded),
  Feature('einvoice', 'الفاتورة الإلكترونية والضرائب', 'فواتير ضريبية، ربط منظومة مصلحة الضرائب المصرية ETA، إقرار القيمة المضافة', Icons.receipt_long_rounded),
  Feature('inventory', 'المخازن والموردون', 'المواد الخام، المشتريات، الصرف، أرصدة المخزن', Icons.inventory_2_rounded),
  Feature('fleet', 'المعدات والسائقون', 'الخلاطات والمضخات، الوقود، الصيانة', Icons.local_shipping_rounded),
  Feature('hr', 'شؤون العاملين', 'الحضور، الرواتب، السلف، الإجازات', Icons.badge_rounded),
  Feature('qc', 'المعمل والخلطات', 'فحوصات المكعبات وتصميم الخلطات', Icons.science_rounded),
  Feature('intelligence', 'التحليل واتخاذ القرار', 'تحليل التكلفة والربحية وخطة الإنتاج المثلى وسيناريوهات ماذا لو', Icons.insights_rounded),
  Feature('multiBranch', 'تعدد الفروع', 'أكثر من محطة / فرع تحت شركة واحدة مع تقارير مجمّعة', Icons.account_tree_rounded),
];

/// SaaS plans shown on the subscription screen. The platform owner sets `tier`, `features` and
/// `limits` on stations/{id}; the app only reads them.
class Plan {
  const Plan(this.tier, this.title, this.desc, this.features, {required this.maxUsers, required this.maxBranches, required this.color});
  final String tier, title, desc;
  final List<String> features;
  final int maxUsers, maxBranches; // 0 = unlimited
  final Color color;
}

const kPlans = <Plan>[
  Plan('starter', 'الأساسية', 'محطة واحدة: الإنتاج، العملاء، الخزينة', ['finance'],
      maxUsers: 5, maxBranches: 1, color: Color(0xFF0EA5E9)),
  Plan('business', 'الأعمال', 'شركات متوسطة: + البنوك، الفاتورة الإلكترونية، المخازن، الأسطول، الموارد البشرية، المعمل',
      ['finance', 'banking', 'einvoice', 'inventory', 'fleet', 'hr', 'qc'],
      maxUsers: 25, maxBranches: 3, color: Color(0xFF2F6FED)),
  Plan('enterprise', 'المؤسسات', 'شركات كبرى: كل الوحدات، تعدد الفروع بلا حد، التحليل واتخاذ القرار، دعم مخصص',
      ['finance', 'banking', 'einvoice', 'inventory', 'fleet', 'hr', 'qc', 'intelligence', 'multiBranch'],
      maxUsers: 0, maxBranches: 0, color: Color(0xFF7C3AED)),
];

Plan? planOf(String? tier) => kPlans.where((p) => p.tier == tier).firstOrNull;

/// Module key (see StationRole.can) -> paid feature slug. null = included in every plan.
const kModuleFeature = <String, String?>{
  'execution': null,
  'customers': null,
  'users': null,
  'company': null,
  'documents': null,
  'treasury': 'finance',
  'suppliers': 'finance',
  'banks': 'banking',
  'invoices': 'einvoice',
  'tax': 'einvoice',
  'warehouse': 'inventory',
  'equipment': 'fleet',
  'hr': 'hr',
  'expenses': 'finance',
  'cheques': 'finance',
  'reports': 'finance',
  'quotations': null,
  'pumps': null,
  'lab': 'qc',
  'intelligence': 'intelligence',
  'branches': 'multiBranch',
  'approvals': 'finance',
  'dailySummary': null,
  'workOrders': null,
  'stockCount': 'inventory',
  'costing': 'finance',
  'accounting': 'finance',
  'batching': null,
  'exchange': null,
};
