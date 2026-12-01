import 'package:material_ui/material_ui.dart';

import '../util/fmt.dart';
import 'entity.dart';

String _s(Map<String, dynamic> d, String k) => (d[k] as String?) ?? '';
String _join(List<String> p) => p.where((e) => e.isNotEmpty).join(' - ');

final customerDef = EntityDef(
  collection: 'customers',
  icon: Icons.apartment_rounded,
  title: 'العملاء',
  singular: 'عميل',
  fields: const [
    FieldDef('name', 'اسم العميل', FT.text),
    FieldDef('phone', 'الهاتف', FT.text, required: false),
    FieldDef('project', 'المشروع / الموقع', FT.text, required: false),
    FieldDef('openingBalance', 'رصيد افتتاحي (مستحق على العميل)', FT.number, required: false, initial: 0),
    FieldDef('taxType', 'نوع العميل ضريبياً', FT.choice, required: false, options: [('B', 'شركة / منشأة'), ('P', 'فرد'), ('F', 'أجنبي')]),
    FieldDef('taxId', 'رقم التسجيل الضريبي (9 أرقام) أو الرقم القومي', FT.text, required: false),
    FieldDef('governate', 'المحافظة', FT.text, required: false),
    FieldDef('regionCity', 'المدينة / المنطقة', FT.text, required: false),
    FieldDef('street', 'الشارع', FT.text, required: false),
    FieldDef('buildingNumber', 'رقم المبنى', FT.text, required: false),
  ],
  defaults: {'totalSales': 0, 'totalPaid': 0},
  titleOf: (d) => _s(d, 'name'),
  subtitleOf: (d) => _join([_s(d, 'project'), _s(d, 'phone')]),
  trailingOf: (d) =>
      '${money(numOf(d['openingBalance']) + numOf(d['totalSales']) - numOf(d['totalPaid']))} ج.م',
);

final supplierDef = EntityDef(
  collection: 'suppliers',
  icon: Icons.store_rounded,
  title: 'الموردون',
  singular: 'مورد',
  fields: const [
    FieldDef('name', 'اسم المورد', FT.text),
    FieldDef('phone', 'الهاتف', FT.text, required: false),
    FieldDef('openingBalance', 'رصيد افتتاحي (مستحق للمورد)', FT.number, required: false, initial: 0),
  ],
  defaults: {'totalPurchases': 0, 'totalPaid': 0},
  titleOf: (d) => _s(d, 'name'),
  subtitleOf: (d) => _s(d, 'phone'),
  trailingOf: (d) =>
      '${money(numOf(d['openingBalance']) + numOf(d['totalPurchases']) - numOf(d['totalPaid']))} ج.م',
);

final materialDef = EntityDef(
  collection: 'materials',
  icon: Icons.inventory_2_rounded,
  title: 'المخازن',
  singular: 'خامة',
  fields: const [
    FieldDef('name', 'اسم الخامة', FT.text),
    FieldDef('unit', 'الوحدة', FT.choice,
        options: [('طن', 'طن'), ('م³', 'م³'), ('لتر', 'لتر'), ('كجم', 'كجم'), ('عدد', 'عدد')]),
    FieldDef('stockQty', 'الرصيد الحالي', FT.number, required: false, initial: 0),
    FieldDef('minQty', 'حد إعادة الطلب', FT.number, required: false, initial: 0),
  ],
  titleOf: (d) => _s(d, 'name'),
  subtitleOf: (d) => 'الوحدة: ${_s(d, 'unit')}',
  trailingOf: (d) {
    final low = numOf(d['stockQty']) <= numOf(d['minQty']) && numOf(d['minQty']) > 0;
    return '${money(numOf(d['stockQty']))} ${_s(d, 'unit')}${low ? ' - منخفض' : ''}';
  },
);

final equipmentDef = EntityDef(
  collection: 'equipment',
  icon: Icons.local_shipping_rounded,
  title: 'المعدات',
  singular: 'معدة',
  fields: const [
    FieldDef('name', 'اسم المعدة', FT.text),
    FieldDef('type', 'النوع', FT.choice,
        options: [('مضخة', 'مضخة'), ('خلاطة', 'خلاطة'), ('لودر', 'لودر'), ('سيارة', 'سيارة'), ('أخرى', 'أخرى')]),
    FieldDef('code', 'رقم العربية / الكود (نفس الرقم في البونات)', FT.text),
    FieldDef('driver', 'السائق (من العاملين)', FT.ref, ref: 'employees', required: false),
  ],
  titleOf: (d) => _s(d, 'name'),
  subtitleOf: (d) => _join([_s(d, 'type'), _s(d, 'code'), _s(d, 'driverName')]),
);

final fuelDef = EntityDef(
  collection: 'fuel',
  icon: Icons.local_gas_station_rounded,
  title: 'الوقود',
  singular: 'وقود',
  fields: const [
    FieldDef('equipment', 'المعدة', FT.ref, ref: 'equipment'),
    FieldDef('liters', 'اللترات', FT.number),
    FieldDef('amount', 'إجمالي التكلفة', FT.number),
    FieldDef('date', 'التاريخ', FT.date),
    bankPaidField,
  ],
  hook: const TreasuryHook('وقود', personKey: 'equipmentName'),
  titleOf: (d) => _s(d, 'equipmentName'),
  subtitleOf: (d) => '${money(numOf(d['liters']))} لتر - ${dateStr(d['date'])}',
  trailingOf: (d) => '${money(numOf(d['amount']))} ج.م',
);

final maintDef = EntityDef(
  collection: 'maintenance',
  icon: Icons.build_rounded,
  title: 'الصيانة',
  singular: 'صيانة',
  fields: const [
    FieldDef('equipment', 'المعدة', FT.ref, ref: 'equipment'),
    FieldDef('description', 'وصف الصيانة', FT.multiline),
    FieldDef('amount', 'التكلفة', FT.number),
    FieldDef('date', 'التاريخ', FT.date),
    bankPaidField,
  ],
  hook: const TreasuryHook('صيانة', personKey: 'equipmentName'),
  titleOf: (d) => _s(d, 'equipmentName'),
  subtitleOf: (d) => '${_s(d, 'description')} - ${dateStr(d['date'])}',
  trailingOf: (d) => '${money(numOf(d['amount']))} ج.م',
);

final employeeDef = EntityDef(
  collection: 'employees',
  icon: Icons.badge_rounded,
  title: 'العاملون',
  singular: 'عامل',
  fields: const [
    FieldDef('name', 'الاسم', FT.text),
    FieldDef('jobTitle', 'الوظيفة', FT.text),
    FieldDef('phone', 'الهاتف', FT.text, required: false),
    FieldDef('baseSalary', 'الراتب الشهري', FT.number),
    FieldDef('overtimeRate', 'سعر ساعة الإضافي', FT.number, required: false, initial: 0),
    FieldDef('hireDate', 'تاريخ التعيين', FT.date),
    FieldDef('fingerprintId', 'رقم الموظف على جهاز البصمة', FT.text, required: false),
  ],
  defaults: {'active': true},
  titleOf: (d) => _s(d, 'name'),
  subtitleOf: (d) => _join([_s(d, 'jobTitle'), _s(d, 'phone')]),
  trailingOf: (d) => '${money(numOf(d['baseSalary']))} ج.م',
);

final advanceDef = EntityDef(
  collection: 'advances',
  icon: Icons.request_page_rounded,
  title: 'السلف',
  singular: 'سلفة',
  fields: const [
    FieldDef('employee', 'العامل', FT.ref, ref: 'employees'),
    FieldDef('amount', 'المبلغ', FT.number),
    FieldDef('date', 'التاريخ', FT.date),
    FieldDef('notes', 'ملاحظات', FT.text, required: false),
    bankPaidField,
  ],
  hook: const TreasuryHook('سلفة عامل', personKey: 'employeeName'),
  titleOf: (d) => _s(d, 'employeeName'),
  subtitleOf: (d) => _join([dateStr(d['date']), _s(d, 'notes')]),
  trailingOf: (d) => '${money(numOf(d['amount']))} ج.م',
);

final adjustmentDef = EntityDef(
  collection: 'adjustments',
  icon: Icons.tune_rounded,
  title: 'مكافآت وجزاءات',
  singular: 'مكافأة / جزاء',
  fields: const [
    FieldDef('employee', 'العامل', FT.ref, ref: 'employees'),
    FieldDef('kind', 'النوع', FT.choice, options: [('bonus', 'مكافأة'), ('penalty', 'جزاء')]),
    FieldDef('amount', 'المبلغ', FT.number),
    FieldDef('date', 'التاريخ', FT.date),
    FieldDef('reason', 'السبب', FT.text, required: false),
  ],
  titleOf: (d) => _s(d, 'employeeName'),
  subtitleOf: (d) => _join([_s(d, 'kind') == 'bonus' ? 'مكافأة' : 'جزاء', dateStr(d['date']), _s(d, 'reason')]),
  trailingOf: (d) => '${money(numOf(d['amount']))} ج.م',
);

const leaveStatusAr = {'pending': 'قيد المراجعة', 'approved': 'موافق عليها', 'rejected': 'مرفوضة'};

final leaveDef = EntityDef(
  collection: 'leaves',
  icon: Icons.beach_access_rounded,
  title: 'الإجازات',
  singular: 'إجازة',
  fields: const [
    FieldDef('employee', 'العامل', FT.ref, ref: 'employees'),
    FieldDef('type', 'نوع الإجازة', FT.choice,
        options: [('annual', 'سنوية'), ('sick', 'مرضية'), ('casual', 'عارضة'), ('unpaid', 'بدون أجر')]),
    FieldDef('from', 'من تاريخ', FT.date),
    FieldDef('to', 'إلى تاريخ', FT.date),
    FieldDef('notes', 'ملاحظات', FT.text, required: false),
  ],
  defaults: {'status': 'pending'},
  titleOf: (d) => _s(d, 'employeeName'),
  subtitleOf: (d) => '${dateStr(d['from'])} إلى ${dateStr(d['to'])}',
  trailingOf: (d) => leaveStatusAr[_s(d, 'status')] ?? '',
);

// ---------------------------------------------------------------- Expenses / cheques / quotations

final expenseDef = EntityDef(
  collection: 'expenses',
  icon: Icons.receipt_long_rounded,
  title: 'المصروفات',
  singular: 'مصروف',
  fields: const [
    FieldDef('category', 'البند', FT.choice, options: [
      ('إيجار', 'إيجار'),
      ('كهرباء ومياه', 'كهرباء ومياه'),
      ('اتصالات', 'اتصالات'),
      ('نقل وانتقالات', 'نقل وانتقالات'),
      ('ضيافة', 'ضيافة'),
      ('أدوات ومستلزمات', 'أدوات ومستلزمات'),
      ('أخرى', 'أخرى'),
    ]),
    FieldDef('description', 'البيان', FT.text, required: false),
    FieldDef('amount', 'المبلغ', FT.number),
    FieldDef('date', 'التاريخ', FT.date),
    bankPaidField,
  ],
  hook: const TreasuryHook('مصروف', personKey: 'category'),
  titleOf: (d) => _s(d, 'category'),
  subtitleOf: (d) => _join([_s(d, 'description'), dateStr(d['date'])]),
  trailingOf: (d) => '${money(numOf(d['amount']))} ج.م',
);

const chequeStatusAr = {'pending': 'معلّق', 'collected': 'تم التحصيل / الصرف', 'returned': 'مرتجع'};

final chequeDef = EntityDef(
  collection: 'cheques',
  icon: Icons.payments_outlined,
  title: 'الشيكات',
  singular: 'شيك',
  fields: const [
    FieldDef('kind', 'النوع', FT.choice, options: [('in', 'شيك وارد (من عميل)'), ('out', 'شيك صادر (لمورد)')]),
    FieldDef('number', 'رقم الشيك', FT.text),
    FieldDef('bank', 'البنك', FT.text, required: false),
    FieldDef('party', 'اسم الطرف الآخر', FT.text),
    FieldDef('amount', 'المبلغ', FT.number),
    FieldDef('dueDate', 'تاريخ الاستحقاق', FT.date),
    FieldDef('notes', 'ملاحظات', FT.multiline, required: false),
  ],
  defaults: {'status': 'pending'},
  titleOf: (d) => '${_s(d, 'kind') == 'in' ? 'وارد' : 'صادر'} ${_s(d, 'number')} - ${_s(d, 'party')}',
  subtitleOf: (d) => _join([_s(d, 'bank'), 'استحقاق ${dateStr(d['dueDate'])}', chequeStatusAr[_s(d, 'status')] ?? '']),
  trailingOf: (d) => '${money(numOf(d['amount']))} ج.م',
);

const quoteStatusAr = {'draft': 'مسودة', 'sent': 'مرسل', 'accepted': 'مقبول', 'rejected': 'مرفوض'};

final quotationDef = EntityDef(
  collection: 'quotations',
  icon: Icons.request_quote_rounded,
  title: 'عروض الأسعار',
  singular: 'عرض سعر',
  fields: const [
    FieldDef('customerName', 'اسم العميل', FT.text),
    FieldDef('project', 'المشروع / الموقع', FT.text, required: false),
    FieldDef('strength', 'الجهد (كجم/سم²)', FT.number),
    FieldDef('qty', 'الكمية (م³)', FT.number),
    FieldDef('unitPrice', 'سعر المتر (ج.م)', FT.number),
    FieldDef('validUntil', 'ساري حتى', FT.date),
  ],
  defaults: {'status': 'draft'},
  titleOf: (d) => _s(d, 'customerName'),
  subtitleOf: (d) => _join([_s(d, 'project'), '${money(numOf(d['qty']))} م³ × ${money(numOf(d['unitPrice']))}', quoteStatusAr[_s(d, 'status')] ?? '']),
  trailingOf: (d) => '${money(numOf(d['qty']) * numOf(d['unitPrice']))} ج.م',
);

// ---------------------------------------------------------------- Laboratory

final concreteTestDef = EntityDef(
  collection: 'concreteTests',
  icon: Icons.science_rounded,
  title: 'فحوصات المكعبات',
  singular: 'فحص',
  fields: const [
    FieldDef('sampleCode', 'كود العينة / رقم البون', FT.text),
    FieldDef('customerName', 'العميل', FT.text, required: false),
    FieldDef('designStrength', 'الجهد التصميمي (كجم/سم²)', FT.number),
    FieldDef('ageDays', 'عمر الفحص', FT.choice, options: [('3', '3 أيام'), ('7', '7 أيام'), ('28', '28 يوم')]),
    FieldDef('result', 'نتيجة الكسر (كجم/سم²)', FT.number),
    FieldDef('testDate', 'تاريخ الفحص', FT.date),
    FieldDef('notes', 'ملاحظات', FT.text, required: false),
  ],
  titleOf: (d) => 'عينة ${_s(d, 'sampleCode')}',
  subtitleOf: (d) => _join([_s(d, 'customerName'), '${_s(d, 'ageDays')} يوم', dateStr(d['testDate'])]),
  trailingOf: (d) {
    final design = numOf(d['designStrength']), res = numOf(d['result']);
    if (design <= 0) return null;
    // Only the 28-day result is judged against the design strength; earlier ages show the ratio only.
    if (_s(d, 'ageDays') == '28') return res >= design ? 'ناجحة ${money(res)}' : 'راسبة ${money(res)}';
    return '${(res / design * 100).toStringAsFixed(0)}% من التصميم';
  },
);

final mixDesignDef = EntityDef(
  collection: 'mixDesigns',
  icon: Icons.layers_rounded,
  title: 'الخلطات',
  singular: 'خلطة',
  fields: const [
    FieldDef('name', 'اسم الخلطة', FT.text),
    FieldDef('strength', 'الجهد (كجم/سم²)', FT.number),
    FieldDef('m1', 'المكوّن 1 (الأسمنت)', FT.ref, ref: 'materials'),
    FieldDef('q1', 'كمية المكوّن 1 للمتر المكعب', FT.number),
    FieldDef('m2', 'المكوّن 2', FT.ref, ref: 'materials', required: false),
    FieldDef('q2', 'كمية المكوّن 2 للمتر المكعب', FT.number, required: false),
    FieldDef('m3', 'المكوّن 3', FT.ref, ref: 'materials', required: false),
    FieldDef('q3', 'كمية المكوّن 3 للمتر المكعب', FT.number, required: false),
    FieldDef('m4', 'المكوّن 4', FT.ref, ref: 'materials', required: false),
    FieldDef('q4', 'كمية المكوّن 4 للمتر المكعب', FT.number, required: false),
  ],
  titleOf: (d) => _s(d, 'name'),
  subtitleOf: (d) => _join([
        '${money(numOf(d['strength']))} كجم/سم²',
        for (final i in [1, 2, 3, 4])
          if (_s(d, 'm${i}Name').isNotEmpty) '${_s(d, 'm${i}Name')} ${money(numOf(d['q$i']))}',
      ]),
);

// ---------------------------------------------------------------- Pump bookings / recommendations

const pumpStatusAr = {'scheduled': 'محجوزة', 'done': 'تمت', 'cancelled': 'ملغاة'};

final pumpBookingDef = EntityDef(
  collection: 'pumpBookings',
  icon: Icons.water_rounded,
  title: 'حجوزات المضخات',
  singular: 'حجز',
  fields: const [
    FieldDef('customer', 'العميل', FT.ref, ref: 'customers'),
    FieldDef('site', 'الموقع', FT.text),
    FieldDef('date', 'تاريخ الصب', FT.date),
    FieldDef('time', 'الوقت (مثال 07:30)', FT.text, required: false),
    FieldDef('qty', 'الكمية المتوقعة (م³)', FT.number),
    FieldDef('pump', 'المضخة', FT.ref, ref: 'equipment', required: false),
  ],
  defaults: {'status': 'scheduled'},
  titleOf: (d) => _s(d, 'customerName'),
  subtitleOf: (d) => _join([_s(d, 'site'), dateStr(d['date']), _s(d, 'time'), _s(d, 'pumpName')]),
  trailingOf: (d) => pumpStatusAr[_s(d, 'status')] ?? '',
);

const recStatusAr = {
  'pending': 'بانتظار الاعتماد',
  'approved': 'معتمدة',
  'rejected': 'مرفوضة',
  'executed': 'تم التنفيذ',
  'expired': 'منتهية',
};

final recommendationDef = EntityDef(
  collection: 'recommendations',
  icon: Icons.lightbulb_rounded,
  title: 'التوصيات',
  singular: 'توصية',
  fields: const [
    FieldDef('title', 'العنوان', FT.text),
    FieldDef('description', 'التفاصيل والافتراضات', FT.multiline),
    FieldDef('impact', 'الأثر المتوقع', FT.text, required: false),
  ],
  defaults: {'status': 'pending', 'source': 'manual'},
  titleOf: (d) => _s(d, 'title'),
  subtitleOf: (d) => _join([_s(d, 'description'), dateStr(d['createdAt'])]),
  trailingOf: (d) => recStatusAr[_s(d, 'status')] ?? '',
);

// ---------------------------------------------------------------- Banking / branches

final bankAccountDef = EntityDef(
  collection: 'bankAccounts',
  icon: Icons.account_balance_rounded,
  title: 'الحسابات البنكية',
  singular: 'حساب بنكي',
  fields: const [
    FieldDef('name', 'اسم الحساب (مثال: البنك الأهلي - جاري)', FT.text),
    FieldDef('bank', 'البنك', FT.choice, options: [
      ('البنك الأهلي المصري', 'البنك الأهلي المصري'),
      ('بنك مصر', 'بنك مصر'),
      ('البنك التجاري الدولي CIB', 'البنك التجاري الدولي CIB'),
      ('بنك القاهرة', 'بنك القاهرة'),
      ('بنك الإسكندرية', 'بنك الإسكندرية'),
      ('QNB الأهلي', 'QNB الأهلي'),
      ('بنك فيصل الإسلامي', 'بنك فيصل الإسلامي'),
      ('بنك أبوظبي الأول', 'بنك أبوظبي الأول'),
      ('HSBC', 'HSBC'),
      ('أخرى', 'أخرى'),
    ]),
    FieldDef('accountNo', 'رقم الحساب', FT.text),
    FieldDef('iban', 'IBAN', FT.text, required: false),
    FieldDef('currency', 'العملة', FT.choice, options: [('EGP', 'جنيه مصري'), ('USD', 'دولار أمريكي'), ('EUR', 'يورو'), ('SAR', 'ريال سعودي')]),
    FieldDef('openingBalance', 'الرصيد الافتتاحي', FT.number, required: false, initial: 0),
  ],
  defaults: {'balance': 0, 'active': true},
  titleOf: (d) => _s(d, 'name'),
  subtitleOf: (d) => _join([_s(d, 'bank'), _s(d, 'accountNo')]),
  trailingOf: (d) => '${money(numOf(d['openingBalance']) + numOf(d['balance']))} ${_s(d, 'currency')}',
);

final branchDef = EntityDef(
  collection: 'branches',
  icon: Icons.account_tree_rounded,
  title: 'الفروع',
  singular: 'فرع',
  fields: const [
    FieldDef('name', 'اسم الفرع / المحطة', FT.text),
    FieldDef('code', 'كود الفرع', FT.text, required: false),
    FieldDef('etaBranchId', 'كود الفرع لدى مصلحة الضرائب (0 للمركز الرئيسي)', FT.text, required: false, initial: '0'),
    FieldDef('governate', 'المحافظة', FT.text, required: false),
    FieldDef('regionCity', 'المدينة / المنطقة', FT.text, required: false),
    FieldDef('street', 'الشارع', FT.text, required: false),
    FieldDef('buildingNumber', 'رقم المبنى', FT.text, required: false),
    FieldDef('manager', 'مدير الفرع', FT.text, required: false),
  ],
  defaults: {'active': true},
  titleOf: (d) => _s(d, 'name'),
  subtitleOf: (d) => _join([_s(d, 'code'), _s(d, 'regionCity'), _s(d, 'manager')]),
);

/// Optional "paid from bank" field added to cash-out entities (expense, fuel, maintenance, advance).
const bankPaidField = FieldDef('bankAccount', 'الدفع من حساب بنكي (اتركه فارغاً للدفع من الخزينة)', FT.ref, ref: 'bankAccounts', required: false);
