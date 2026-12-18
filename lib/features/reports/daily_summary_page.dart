import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/entity_repo.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/license/license.dart';
import '../../core/tenant/branch_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';

/// End-of-day summary: production, sales, collections, payments, expenses, treasury and banks for one day.
class DailySummaryPage extends ConsumerStatefulWidget {
  const DailySummaryPage({super.key});
  @override
  ConsumerState<DailySummaryPage> createState() => _DailySummaryPageState();
}

class _DailySummaryPageState extends ConsumerState<DailySummaryPage> {
  DateTime _day = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final lic = ref.watch(licenseProvider);
    final branch = ref.watch(selectedBranchProvider);
    final dayStart = DateTime(_day.year, _day.month, _day.day);
    List<Doc> docs(String c) => periodDocs(ref, c, dayStart, dayStart.add(const Duration(days: 1)));
    bool today(Doc d, [String k = 'date']) {
      final v = d.d(k) ?? d.d('createdAt');
      return v != null && dayKey(v) == dayKey(_day);
    }

    double sum(Iterable<Doc> l, [String k = 'amount']) => l.fold<double>(0, (a, d) => a + d.n(k));

    final tickets = docs('tickets').where((t) => today(t, 'createdAt')).toList();
    final qty = sum(tickets, 'qty');
    final sales = tickets.fold<double>(0, (a, t) => a + t.n('qty') * t.n('unitPrice'));
    final pays = docs('customerPayments').where(today).toList();
    final supPays = docs('supplierPayments').where(today).toList();
    final purchases = docs('purchases').where(today).toList();
    final expenses = [for (final c in ['expenses', 'fuel', 'maintenance', 'advances']) ...docs(c).where(today)];
    final treasury = docs('treasury').where(today).toList();
    final tin = sum(treasury.where((e) => e.s('type') == 'in'));
    final tout = sum(treasury.where((e) => e.s('type') == 'out'));
    final balance = ref.watch(docProvider(('meta', 'treasury'))).valueOrNull?.n('balance') ?? 0;
    final bankTx = lic.has('banking') ? docs('bankTx').where(today).toList() : const <Doc>[];
    final bin = sum(bankTx.where((e) => e.s('type') == 'in'));
    final bout = sum(bankTx.where((e) => e.s('type') == 'out'));
    final banks = lic.has('banking') ? docs('bankAccounts').fold<double>(0, (a, b) => a + b.n('openingBalance') + b.n('balance')) : 0.0;
    final tomorrow = DateTime(_day.year, _day.month, _day.day + 1);
    final cheques = docs('cheques').where((c) => c.s('status') == 'pending' && (c.d('dueDate') ?? DateTime(2100)).isBefore(tomorrow.add(const Duration(days: 1)))).toList();
    final pendingEdits = docs('changeRequests').where((r) => r.s('status') == 'pending').length;
    final byMethod = <String, double>{};
    for (final p in pays) {
      byMethod[p.s('method')] = (byMethod[p.s('method')] ?? 0) + p.n('amount');
    }
    const methodAr = {'cash': 'نقدي', 'cheque': 'شيك', 'transfer': 'تحويل'};

    final lines = <(String, String, double?)>[
      ('الإنتاج', 'عدد البونات', tickets.length.toDouble()),
      ('الإنتاج', 'الكمية م³', qty),
      ('المبيعات', 'قيمة مبيعات اليوم', sales),
      ('التحصيل', 'إجمالي التحصيل من العملاء', sum(pays)),
      for (final e in byMethod.entries) ('التحصيل', '  منها ${methodAr[e.key] ?? e.key}', e.value),
      ('المشتريات', 'توريدات اليوم (${purchases.length})', sum(purchases, 'total')),
      ('المدفوعات', 'سداد للموردين', sum(supPays)),
      ('المصروفات', 'مصروفات ووقود وصيانة وسلف', sum(expenses)),
      ('الخزينة', 'وارد الخزينة', tin),
      ('الخزينة', 'منصرف الخزينة', tout),
      ('الخزينة', 'صافي حركة اليوم', tin - tout),
      ('الخزينة', 'رصيد الخزينة الحالي', balance),
      if (lic.has('banking')) ('البنوك', 'إيداعات اليوم', bin),
      if (lic.has('banking')) ('البنوك', 'مسحوبات اليوم', bout),
      if (lic.has('banking')) ('البنوك', 'أرصدة البنوك الحالية', banks),
      ('تنبيهات', 'شيكات مستحقة حتى الغد', cheques.length.toDouble()),
      ('تنبيهات', 'طلبات تعديل بانتظار الاعتماد', pendingEdits.toDouble()),
    ];

    ExportTable table() => ExportTable(
          title: 'ملخص حسابات يوم ${dateStr(_day)}',
          company: ref.read(companyProvider)?.s('legalName') ?? '',
          subtitle: branch == null ? 'كل الفروع' : 'فرع ${branch.name}',
          columns: const [ExportColumn('القسم'), ExportColumn('البند'), ExportColumn('القيمة', numeric: true)],
          rows: [for (final l in lines) [l.$1, l.$2.trim(), l.$3]],
        );

    final groups = <String, List<(String, String, double?)>>{};
    for (final l in lines) {
      groups.putIfAbsent(l.$1, () => []).add(l);
    }
    return NavyScaffold(
      title: 'ملخص حسابات اليوم',
      actions: [ExportButton(category: 'الملخص اليومي', table: table)],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(onPressed: () => setState(() => _day = _day.subtract(const Duration(days: 1))), icon: const Icon(Icons.chevron_right_rounded)),
          TextButton(
            onPressed: () async {
              final p = await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(2020), lastDate: DateTime(2100));
              if (p != null) setState(() => _day = p);
            },
            child: Text(arabicDate(_day), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          IconButton(onPressed: () => setState(() => _day = _day.add(const Duration(days: 1))), icon: const Icon(Icons.chevron_left_rounded)),
        ]),
        kpiGrid(context, [
          KpiTile('مبيعات اليوم', money(sales), 'ج.م', Icons.trending_up_rounded, AppColors.success, AppColors.greenTint, sub: '${money(qty)} م³ - ${tickets.length} بون'),
          KpiTile('التحصيل', money(sum(pays)), 'ج.م', Icons.call_received_rounded, AppColors.primaryBright, AppColors.blueTint, sub: '${pays.length} دفعة'),
          KpiTile('المصروفات', money(sum(expenses)), 'ج.م', Icons.call_made_rounded, AppColors.danger, AppColors.redTint, sub: '${expenses.length} حركة'),
          KpiTile('صافي الخزينة', money(tin - tout), 'ج.م', Icons.account_balance_wallet_rounded, AppColors.accent, AppColors.orangeTint, sub: 'الرصيد ${money(balance)}'),
        ]),
        const SizedBox(height: 12),
        Panel(
          child: Column(children: [
            for (final g in groups.entries) ...[
              if (g.key != groups.keys.first) const Divider(),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(g.key, style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.blue)),
              ),
              for (final l in g.value)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Expanded(child: Text(l.$2, style: TextStyle(color: AppColors.ink))),
                    Text(l.$2.contains('عدد') || l.$1 == 'تنبيهات' ? '${l.$3?.toInt() ?? 0}' : money(l.$3 ?? 0), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ]),
                ),
            ],
          ]),
        ),
        if (cheques.isNotEmpty) ...[
          const SectionTitle('شيكات مستحقة'),
          for (final c in cheques)
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              accent: AppColors.warning,
              child: Row(children: [
                Expanded(child: Text('${c.s('kind') == 'in' ? 'وارد' : 'صادر'} ${c.s('number')} - ${c.s('party')} - ${dateStr(c.data['dueDate'])}')),
                Text(money(c.n('amount')), style: const TextStyle(fontWeight: FontWeight.w800)),
              ]),
            ),
        ],
        Text('شارك الملخص من زر التصدير (PDF على واتساب). الإشعار التلقائي على الموبايل بعد انتهاء العمل يحتاج تفعيل Cloud Functions.',
            style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
      ]),
    );
  }
}
