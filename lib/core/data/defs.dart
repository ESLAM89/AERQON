import 'package:flutter/material.dart';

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
