import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/defs.dart';
import '../../core/data/entity_page.dart';
import '../../core/data/entity_repo.dart';
import '../audit/change_requests.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import 'domain/punches.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';

class EmployeesPage extends StatelessWidget {
  const EmployeesPage({super.key});
  @override
  Widget build(BuildContext context) => EntityPage(
        employeeDef,
        extra: POutlinedButton(
            onPressed: () => showSheet(context, EntityForm(adjustmentDef)), child: const Text('+ مكافأة / جزاء')),
      );
}

class AdvancesPage extends ConsumerWidget {
  const AdvancesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EntityPage(advanceDef, onEdit: (d) => requestEdit(context, ref, 'advances', d), onDelete: (d) => requestVoid(context, ref, 'advances', d));
}

class LeavesPage extends ConsumerWidget {
  const LeavesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EntityPage(leaveDef, onTap: (d) async {
        final r = await showDialog<String>(
          context: context,
          builder: (_) => AlertDialog(
            title: Text('إجازة ${d.s('employeeName')}'),
            content: Text('الحالة الحالية: ${leaveStatusAr[d.s('status')] ?? ''}'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, 'rejected'), child: const Text('رفض')),
              PFilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
                  onPressed: () => Navigator.pop(context, 'approved'),
                  child: const Text('موافقة')),
            ],
          ),
        );
        if (r != null) await ref.read(entityRepoProvider).update('leaves', d.id, {'status': r});
      });
}

// ---------------- Attendance ----------------
class AttendancePage extends ConsumerStatefulWidget {
  const AttendancePage({super.key});
  @override
  ConsumerState<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends ConsumerState<AttendancePage> {
  DateTime _day = DateTime.now();

  Future<void> _overtime(Doc e, String key) async {
    final c = TextEditingController();
    final v = await showDialog<double>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('ساعات إضافي - ${e.s('name')}'),
        content: TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(hintText: 'عدد الساعات')),
        actions: [
          PFilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
              onPressed: () => Navigator.pop(context, parseNum(c.text)),
              child: const Text('حفظ')),
        ],
      ),
    );
    if (v != null) await ref.read(entityRepoProvider).setAttendance(e, key, {'overtimeHours': v});
  }

  @override
  Widget build(BuildContext context) {
    final key = dayKey(_day);
    final emps = (ref.watch(docsProvider('employees')).valueOrNull ?? const <Doc>[]).where((e) => e.data['active'] != false).toList();
    final att = {for (final a in ref.watch(docsWhereProvider(('attendance', 'date', key))).valueOrNull ?? const <Doc>[]) a.s('employeeId'): a};
    final repo = ref.read(entityRepoProvider);
    const names = {'present': 'حاضر', 'absent': 'غائب', 'leave': 'إجازة'};
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';
    return NavyScaffold(
      title: 'الحضور والانصراف',
      scroll: false,
      actions: [
        IconButton(tooltip: 'استيراد من جهاز البصمة', icon: const Icon(Icons.fingerprint_rounded), onPressed: () => importPunches(context, ref)),
        ExportButton(
          category: 'الموارد البشرية',
          table: () => ExportTable(
            title: 'الحضور والانصراف ${dateStr(_day)}',
            company: company,
            columns: const [ExportColumn('العامل'), ExportColumn('الوظيفة'), ExportColumn('الحالة'), ExportColumn('الحضور'), ExportColumn('الانصراف'), ExportColumn('إضافي (ساعة)', numeric: true)],
            rows: [
              for (final e in emps)
                [e.s('name'), e.s('jobTitle'), names[att[e.id]?.s('status')] ?? 'لم يُسجّل', timeStr(att[e.id]?.data['checkIn']), timeStr(att[e.id]?.data['checkOut']), att[e.id]?.n('overtimeHours') ?? 0],
            ],
          ),
        ),
      ],
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(onPressed: () => setState(() => _day = _day.subtract(const Duration(days: 1))), icon: const Icon(Icons.chevron_right)),
          TextButton(
            onPressed: () async {
              final p = await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(2020), lastDate: DateTime(2100));
              if (p != null) setState(() => _day = p);
            },
            child: Text(dateStr(_day), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          IconButton(onPressed: () => setState(() => _day = _day.add(const Duration(days: 1))), icon: const Icon(Icons.chevron_left)),
        ]),
        Expanded(
          child: emps.isEmpty
              ? const EmptyState(icon: Icons.badge_outlined, text: 'أضف العاملين أولاً من صفحة العاملون')
              : ListView.builder(
                  itemCount: emps.length,
                  itemBuilder: (_, i) {
                    final e = emps[i];
                    final a = att[e.id];
                    final st = a?.s('status') ?? '';
                    return Appear(
                      index: i,
                      child: Panel(
                        accent: st == 'present' ? AppColors.success : (st == 'absent' ? AppColors.danger : (st == 'leave' ? AppColors.warning : AppColors.faint)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(e.s('name'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                            Text(names[st] ?? 'لم يُسجّل', style: const TextStyle(fontWeight: FontWeight.w700)),
                          ]),
                          if (a != null)
                            Text('حضور ${timeStr(a.data['checkIn'])}  -  انصراف ${timeStr(a.data['checkOut'])}  -  إضافي ${money(a.n('overtimeHours'))} س',
                                style: TextStyle(fontSize: 12, color: AppColors.muted)),
                          const SizedBox(height: 8),
                          Wrap(spacing: 8, runSpacing: 4, children: [
                            ActionChip(label: const Text('حضور الآن'), onPressed: () => repo.setAttendance(e, key, {'status': 'present', 'checkIn': Timestamp.now()})),
                            ActionChip(label: const Text('انصراف الآن'), onPressed: () => repo.setAttendance(e, key, {'checkOut': Timestamp.now()})),
                            ActionChip(label: const Text('غائب'), onPressed: () => repo.setAttendance(e, key, {'status': 'absent'})),
                            ActionChip(label: const Text('إجازة'), onPressed: () => repo.setAttendance(e, key, {'status': 'leave'})),
                            ActionChip(label: const Text('إضافي'), onPressed: () => _overtime(e, key)),
                          ]),
                        ]),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

// ---------------- Payroll ----------------
int _overlapDays(DateTime a, DateTime b, DateTime m) {
  final start = DateTime(m.year, m.month);
  final end = DateTime(m.year, m.month + 1).subtract(const Duration(days: 1));
  final s = DateTime(a.year, a.month, a.day).isAfter(start) ? DateTime(a.year, a.month, a.day) : start;
  final e = DateTime(b.year, b.month, b.day).isBefore(end) ? DateTime(b.year, b.month, b.day) : end;
  return e.isBefore(s) ? 0 : e.difference(s).inDays + 1;
}

class PayrollPage extends ConsumerStatefulWidget {
  const PayrollPage({super.key});
  @override
  ConsumerState<PayrollPage> createState() => _PayrollPageState();
}

class _PayrollPageState extends ConsumerState<PayrollPage> {
  DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final mk = monthKey(_m);
    final emps = (ref.watch(docsProvider('employees')).valueOrNull ?? const <Doc>[]).where((e) => e.data['active'] != false).toList();
    final att = ref.watch(docsWhereProvider(('attendance', 'month', mk))).valueOrNull ?? const <Doc>[];
    final advs = (ref.watch(docsProvider('advances')).valueOrNull ?? const <Doc>[]).where((a) => sameMonth(a.d('date'), _m)).toList();
    final adjs = (ref.watch(docsProvider('adjustments')).valueOrNull ?? const <Doc>[]).where((a) => sameMonth(a.d('date'), _m)).toList();
    final leaves = (ref.watch(docsProvider('leaves')).valueOrNull ?? const <Doc>[]).where((l) => l.s('status') == 'approved').toList();
    final paid = {for (final p in ref.watch(docsWhereProvider(('salaryPayments', 'month', mk))).valueOrNull ?? const <Doc>[]) p.s('employeeId'): p};

    bool within(String day, Doc l) {
      final d = DateTime.tryParse(day), f = l.d('from'), t = l.d('to');
      if (d == null || f == null || t == null) return false;
      return !d.isBefore(DateTime(f.year, f.month, f.day)) && !d.isAfter(DateTime(t.year, t.month, t.day));
    }

    Map<String, dynamic> slip(Doc e) {
      final base = e.n('baseSalary');
      final mine = att.where((a) => a.s('employeeId') == e.id);
      final myLeaves = leaves.where((l) => l.s('employeeId') == e.id).toList();
      final unpaidLeaves = myLeaves.where((l) => l.s('type') == 'unpaid').toList();
      // Absences are deducted, except days covered by an approved leave: paid leaves (annual, sick, casual)
      // are never deducted, unpaid leave days are deducted on their own line below.
      final absent = mine.where((a) => a.s('status') == 'absent' && !myLeaves.any((l) => within(a.s('date'), l))).length;
      var unpaidDays = 0;
      for (final l in unpaidLeaves) {
        final f = l.d('from'), t = l.d('to');
        if (f != null && t != null) unpaidDays += _overlapDays(f, t, _m);
      }
      final otHours = mine.fold<double>(0, (a, x) => a + x.n('overtimeHours'));
      final otPay = otHours * e.n('overtimeRate');
      final bonus = adjs.where((a) => a.s('employeeId') == e.id && a.s('kind') == 'bonus').fold<double>(0, (a, x) => a + x.n('amount'));
      final pen = adjs.where((a) => a.s('employeeId') == e.id && a.s('kind') == 'penalty').fold<double>(0, (a, x) => a + x.n('amount'));
      final adv = advs.where((a) => a.s('employeeId') == e.id).fold<double>(0, (a, x) => a + x.n('amount'));
      final absDed = base / 30 * absent;
      final unpaidDed = base / 30 * unpaidDays;
      return {
        'base': base, 'absentDays': absent, 'absenceDeduction': absDed, 'unpaidLeaveDays': unpaidDays, 'unpaidLeaveDeduction': unpaidDed,
        'overtimeHours': otHours, 'overtimePay': otPay, 'bonuses': bonus, 'penalties': pen, 'advances': adv,
        'net': base - absDed - unpaidDed + otPay + bonus - pen - adv,
      };
    }

    final slips = {for (final e in emps) e.id: slip(e)};
    final totalNet = slips.values.fold<double>(0, (a, s) => a + (s['net'] as double));
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';
    double v(Doc e, String k) => ((slips[e.id]![k]) as num).toDouble();
    return NavyScaffold(
      title: 'الرواتب',
      scroll: false,
      actions: [
        ExportButton(
          category: 'الموارد البشرية',
          table: () => ExportTable(
            title: 'مسير رواتب $mk',
            company: company,
            columns: const [
              ExportColumn('العامل'), ExportColumn('الأساسي', numeric: true), ExportColumn('أيام الغياب', numeric: true), ExportColumn('خصم الغياب', numeric: true),
              ExportColumn('بدون مرتب (يوم)', numeric: true), ExportColumn('خصم بدون مرتب', numeric: true),
              ExportColumn('الإضافي', numeric: true), ExportColumn('مكافآت', numeric: true), ExportColumn('جزاءات', numeric: true), ExportColumn('سلف', numeric: true),
              ExportColumn('الصافي', numeric: true), ExportColumn('الحالة'),
            ],
            rows: [
              for (final e in emps)
                [e.s('name'), v(e, 'base'), v(e, 'absentDays'), v(e, 'absenceDeduction'), v(e, 'unpaidLeaveDays'), v(e, 'unpaidLeaveDeduction'), v(e, 'overtimePay'), v(e, 'bonuses'), v(e, 'penalties'), v(e, 'advances'), v(e, 'net'), paid[e.id] != null ? 'تم الصرف' : 'لم يُصرف'],
            ],
            totals: ['الإجمالي', null, null, null, null, null, null, null, null, null, totalNet, null],
          ),
        ),
      ],
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(onPressed: () => setState(() => _m = DateTime(_m.year, _m.month - 1)), icon: const Icon(Icons.chevron_right)),
          Text(mk, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          IconButton(onPressed: () => setState(() => _m = DateTime(_m.year, _m.month + 1)), icon: const Icon(Icons.chevron_left)),
        ]),
        Panel(child: Row(children: [
          const Expanded(child: Text('إجمالي صافي الرواتب', style: TextStyle(fontWeight: FontWeight.w700))),
          Text('${money(totalNet)} ج.م', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.blue)),
        ])),
        Expanded(
          child: emps.isEmpty
              ? const EmptyState(icon: Icons.payments_outlined, text: 'أضف العاملين أولاً')
              : ListView.builder(
                  itemCount: emps.length,
                  itemBuilder: (_, i) {
                    final e = emps[i];
                    final s = slips[e.id]!;
                    final done = paid[e.id];
                    final net = s['net'] as double;
                    return Panel(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: ExpansionTile(
                        shape: const Border(),
                        collapsedShape: const Border(),
                        title: Text(e.s('name'), style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text(done != null ? 'تم الصرف' : 'لم يُصرف', style: TextStyle(color: done != null ? AppColors.success : AppColors.warning, fontWeight: FontWeight.w700)),
                        trailing: Text('${money(done?.n('net') ?? net)} ج.م', style: const TextStyle(fontWeight: FontWeight.w800)),
                        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        children: [
                          _row('الراتب الأساسي', money(s['base'] as double)),
                          _row('أيام الغياب (${s['absentDays']})', '- ${money(s['absenceDeduction'] as double)}'),
                          _row('إجازة بدون مرتب (${s['unpaidLeaveDays']} يوم)', '- ${money(s['unpaidLeaveDeduction'] as double)}'),
                          _row('إضافي (${money(s['overtimeHours'] as double)} ساعة)', '+ ${money(s['overtimePay'] as double)}'),
                          _row('مكافآت', '+ ${money(s['bonuses'] as double)}'),
                          _row('جزاءات', '- ${money(s['penalties'] as double)}'),
                          _row('سلف الشهر', '- ${money(s['advances'] as double)}'),
                          const Divider(),
                          _row('الصافي', money(net), bold: true),
                          const SizedBox(height: 8),
                          if (done == null)
                            PFilledButton(
                              onPressed: net <= 0
                                  ? null
                                  : () async {
                                      try {
                                        await ref.read(entityRepoProvider).paySalary(e, mk, s);
                                      } catch (err) {
                                        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
                                      }
                                    },
                              child: const Text('صرف الراتب من الخزينة'),
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }

  Widget _row(String k, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(k)),
          Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
        ]),
      );
}


/// Imports the attendance log exported from a fingerprint device (CSV / Excel): first punch = check-in,
/// last punch = check-out. Employees are matched by their device number (fingerprintId), then by name.
Future<void> importPunches(BuildContext context, WidgetRef ref) async {
  final m = ScaffoldMessenger.of(context);
  final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['csv', 'xlsx', 'txt', 'dat']);
  final file = picked.firstOrNull;
  if (file == null) return;
  final bytes = await file.readAsBytes();
  final ext = (file.extension ?? '').toLowerCase();
  final text = ext == 'xlsx' ? null : utf8.decode(bytes, allowMalformed: true);
  final List<Punch> punches;
  var bad = 0;
  if (ext == 'dat') {
    punches = parseDatLog(text!); // ZKTeco attlog.dat (no header)
  } else {
    (punches, bad) = parsePunches(ext == 'xlsx' ? excelRows(bytes) : parseCsv(text!));
  }
  if (punches.isEmpty) {
    m.showSnackBar(const SnackBar(content: Text('لم يتم التعرف على سجلات في الملف. يجب أن يحتوي على رقم الموظف والتاريخ والوقت.'), backgroundColor: AppColors.danger));
    return;
  }
  final days = groupPunches(punches);
  final emps = ref.read(docsProvider('employees')).valueOrNull ?? const <Doc>[];
  Doc? match(DayAttendance d) =>
      emps.where((e) => e.s('fingerprintId').isNotEmpty && e.s('fingerprintId') == d.deviceId).firstOrNull ??
      (d.name.isEmpty ? null : emps.where((e) => e.s('name').trim() == d.name).firstOrNull);
  final matched = [for (final d in days) if (match(d) != null) (d, match(d)!)];
  final unknown = {for (final d in days) if (match(d) == null) d.name.isEmpty ? d.deviceId : '${d.deviceId} (${d.name})'};
  if (!context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text('استيراد ${file.name}'),
      content: SingleChildScrollView(
        child: Text('${punches.length} بصمة في ${days.length} يوم-موظف.\n'
            'سيتم تسجيل ${matched.length} يوم حضور لموظفين معروفين.\n'
            '${unknown.isEmpty ? '' : 'أرقام غير مربوطة بموظف (${unknown.length}): ${unknown.take(15).join('، ')}\nاكتب رقم البصمة في بيانات الموظف ثم أعد الاستيراد.\n'}'
            '${bad > 0 ? 'صفوف غير مقروءة: $bad' : ''}'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
        FilledButton(onPressed: matched.isEmpty ? null : () => Navigator.pop(context, true), child: const Text('استيراد')),
      ],
    ),
  );
  if (ok != true) return;
  final repo = ref.read(entityRepoProvider);
  for (final (d, e) in matched) {
    await repo.setAttendance(e, d.day, {
      'status': 'present',
      'checkIn': Timestamp.fromDate(d.checkIn),
      if (d.checkOut != null) 'checkOut': Timestamp.fromDate(d.checkOut!),
      'source': 'fingerprint',
    });
  }
  m.showSnackBar(SnackBar(content: Text('تم تسجيل ${matched.length} يوم حضور من جهاز البصمة')));
}
