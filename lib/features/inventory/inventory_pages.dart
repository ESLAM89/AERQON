import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/defs.dart';
import '../../core/data/entity_page.dart';
import '../../core/data/entity_repo.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import '../finance/finance_pages.dart' show PurchaseSheet;

class WarehousePage extends StatelessWidget {
  const WarehousePage({super.key});
  @override
  Widget build(BuildContext context) => EntityPage(
        materialDef,
        extra: Row(children: [
          Expanded(child: PFilledButton(onPressed: () => showSheet(context, const PurchaseSheet()), child: const Text('توريد (بون + صورة)'))),
          const SizedBox(width: 10),
          Expanded(child: POutlinedButton(onPressed: () => showSheet(context, const _IssueSheet()), child: const Text('صرف يدوي'))),
        ]),
      );
}

class _IssueSheet extends ConsumerStatefulWidget {
  const _IssueSheet();
  @override
  ConsumerState<_IssueSheet> createState() => _IssueSheetState();
}

class _IssueSheetState extends ConsumerState<_IssueSheet> {
  final _qty = TextEditingController();
  final _note = TextEditingController();
  String? _mat;

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mats = ref.watch(docsProvider('materials')).valueOrNull ?? const <Doc>[];
    return SheetForm(
      title: 'صرف خامة',
      onSave: () => ref.read(entityRepoProvider).issueMaterial(mats.firstWhere((m) => m.id == _mat), parseNum(_qty.text)!, _note.text.trim()),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _mat,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'الخامة'),
            items: [for (final m in mats) DropdownMenuItem(value: m.id, child: Text('${m.s('name')} - الرصيد ${money(m.n('stockQty'))} ${m.s('unit')}'))],
            onChanged: (v) => setState(() => _mat = v),
            validator: (v) => v == null ? 'اختر الخامة' : null,
          ),
        ),
        appField(_qty, 'الكمية المصروفة', number: true),
        appField(_note, 'سبب الصرف / ملاحظات', required: false),
      ],
    );
  }
}

class EquipmentPage extends StatelessWidget {
  const EquipmentPage({super.key});
  @override
  Widget build(BuildContext context) => EntityPage(
        equipmentDef,
        tab: 3,
        onTap: (d) => context.push('/equipment/${d.id}'),
        tabs: [
          ('الكل', (_) => true),
          ('خلاطات', (d) => d.s('type') == 'خلاطة'),
          ('مضخات', (d) => d.s('type') == 'مضخة'),
          ('أخرى', (d) => !['خلاطة', 'مضخة'].contains(d.s('type'))),
        ],
      );
}

class EquipmentDetailPage extends ConsumerWidget {
  const EquipmentDetailPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eq = ref.watch(docProvider(('equipment', id))).valueOrNull;
    if (eq == null) return const NavyScaffold(title: 'المعدة', child: Center(child: CircularProgressIndicator()));
    final now = DateTime.now();
    final trips = (ref.watch(docsWhereProvider(('tickets', 'truckNo', eq.s('code')))).valueOrNull ?? const <Doc>[])
        .where((t) => sameMonth(t.d('createdAt'), now))
        .toList();
    final fuel = (ref.watch(docsWhereProvider(('fuel', 'equipmentId', id))).valueOrNull ?? const <Doc>[]);
    final maint = (ref.watch(docsWhereProvider(('maintenance', 'equipmentId', id))).valueOrNull ?? const <Doc>[]);
    final fuelM = fuel.where((e) => sameMonth(e.d('date'), now)).fold<double>(0, (a, e) => a + e.n('amount'));
    final maintM = maint.where((e) => sameMonth(e.d('date'), now)).fold<double>(0, (a, e) => a + e.n('amount'));
    final role = ref.watch(activeRoleProvider);
    final driverId = eq.s('driverId');
    return NavyScaffold(
      title: eq.s('name'),
      actions: [
        ExportButton(
          category: 'الأسطول',
          table: () => ExportTable(
            title: 'مصروفات ${eq.s('name')} (${eq.s('code')})',
            company: ref.read(companyProvider)?.s('legalName') ?? '',
            columns: const [ExportColumn('النوع'), ExportColumn('التاريخ'), ExportColumn('البيان'), ExportColumn('لترات', numeric: true), ExportColumn('المبلغ', numeric: true)],
            rows: [
              for (final f in fuel) ['وقود', f.d('date'), '', f.n('liters'), f.n('amount')],
              for (final m in maint) ['صيانة', m.d('date'), m.s('description'), null, m.n('amount')],
            ],
            totals: ['الإجمالي', null, null, fuel.fold<double>(0, (a, f) => a + f.n('liters')), [...fuel, ...maint].fold<double>(0, (a, e) => a + e.n('amount'))],
          ),
        ),
      ],
      bottom: Row(children: [
        Expanded(child: PFilledButton(onPressed: () => showSheet(context, EntityForm(fuelDef)), child: const Text('+ وقود'))),
        const SizedBox(width: 10),
        Expanded(child: POutlinedButton(onPressed: () => showSheet(context, EntityForm(maintDef)), child: const Text('+ صيانة'))),
      ]),
      child: Column(children: [
        Panel(
          accent: AppColors.gold,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${eq.s('type')} - ${eq.s('code')}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            if (eq.s('driverName').isNotEmpty) Text('السائق: ${eq.s('driverName')}'),
          ]),
        ),
        const SectionTitle('هذا الشهر'),
        Row(children: [
          _Mini('الرحلات', '${trips.length}'),
          const SizedBox(width: 10),
          _Mini('الكمية م³', money(trips.fold<double>(0, (a, t) => a + t.n('qty')))),
          const SizedBox(width: 10),
          _Mini('وقود + صيانة', money(fuelM + maintM)),
        ]),
        if (driverId.isNotEmpty && (role?.can('hr') ?? false)) _DriverAccount(driverId: driverId, month: now),
        const SectionTitle('آخر عمليات الوقود'),
        if (fuel.isEmpty) const Panel(child: Text('لا توجد عمليات وقود')),
        for (final f in fuel.take(5))
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(children: [
              Expanded(child: Text('${money(f.n('liters'))} لتر - ${dateStr(f.data['date'])}')),
              Text('${money(f.n('amount'))} ج.م', style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
          ),
        const SectionTitle('آخر الصيانات'),
        if (maint.isEmpty) const Panel(child: Text('لا توجد صيانات')),
        for (final m in maint.take(5))
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(children: [
              Expanded(child: Text('${m.s('description')} - ${dateStr(m.data['date'])}')),
              Text('${money(m.n('amount'))} ج.م', style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
          ),
      ]),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Panel(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.blue)),
          ]),
        ),
      );
}

/// Driver's monthly account (only for roles allowed to see HR data).
class _DriverAccount extends ConsumerWidget {
  const _DriverAccount({required this.driverId, required this.month});
  final String driverId;
  final DateTime month;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final emp = ref.watch(docProvider(('employees', driverId))).valueOrNull;
    final adv = (ref.watch(docsWhereProvider(('advances', 'employeeId', driverId))).valueOrNull ?? const <Doc>[])
        .where((a) => sameMonth(a.d('date'), month))
        .fold<double>(0, (a, e) => a + e.n('amount'));
    final att = ref.watch(docsWhereProvider(('attendance', 'employeeId', driverId))).valueOrNull ?? const <Doc>[];
    final ot = att.where((a) => a.s('month') == monthKey(month)).fold<double>(0, (a, e) => a + e.n('overtimeHours'));
    if (emp == null) return const SizedBox.shrink();
    final otPay = ot * emp.n('overtimeRate');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('حساب السائق هذا الشهر'),
      Panel(
        child: Column(children: [
          _line('الراتب الأساسي', money(emp.n('baseSalary'))),
          _line('ساعات الإضافي', '${money(ot)} ساعة = ${money(otPay)}'),
          _line('السلف', money(adv)),
          const Divider(),
          _line('الصافي التقديري', money(emp.n('baseSalary') + otPay - adv), bold: true),
        ]),
      ),
    ]);
  }

  Widget _line(String k, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(k)),
          Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
        ]),
      );
}
