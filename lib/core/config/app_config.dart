import 'package:flutter/material.dart';

class AppConfig {
  static const appName = 'AERQON';
  /// Support number for activation requests, international format without "+", e.g. 201001234567
  static const supportWhatsapp = '';
  static const trialDays = 7;
  static const trialMaxTickets = 50;
}

/// A paid add-on. `slug` is stored in stations/{id}.features[].
class Feature {
  const Feature(this.slug, this.title, this.desc, this.icon);
  final String slug, title, desc;
  final IconData icon;
}

const kFeatures = <Feature>[
  Feature('finance', 'الحسابات والخزينة', 'الخزينة اليومية، كشوف العملاء والموردين، التحصيل والسداد', Icons.account_balance_wallet_rounded),
  Feature('inventory', 'المخازن والموردون', 'المواد الخام، المشتريات، الصرف، أرصدة المخزن', Icons.inventory_2_rounded),
  Feature('fleet', 'المعدات والسائقون', 'الخلاطات والمضخات، المصروفات، حسابات السائقين', Icons.local_shipping_rounded),
  Feature('hr', 'شؤون العاملين', 'الحضور، الرواتب، السلف، الإجازات', Icons.badge_rounded),
  Feature('qc', 'المعمل والخلطات', 'فحوصات المكعبات وتصميم الخلطات', Icons.science_rounded),
  Feature('intelligence', 'التحليل واتخاذ القرار', 'تحليل التكلفة والربحية وخطة الإنتاج المثلى وسيناريوهات ماذا لو', Icons.insights_rounded),
];

/// Module key (see StationRole.can) -> paid feature slug. null = included in every plan.
const kModuleFeature = <String, String?>{
  'execution': null,
  'customers': null,
  'users': null,
  'treasury': 'finance',
  'suppliers': 'finance',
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
};
