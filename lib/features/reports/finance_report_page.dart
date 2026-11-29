import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/entity_repo.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';

/// Monthly financial summary computed from the station's own records.
/// Cash/estimate basis: labelled as such. It is NOT a net-profit statement.
class FinanceReportPage extends ConsumerStatefulWidget {
  const FinanceReportPage({super.key});
  @override
  ConsumerState<FinanceReportPage> createState() => _FinanceReportPageState();
}

class _FinanceReportPageState extends ConsumerState<FinanceReportPage> {
  DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);

  double _sum(List<Doc> l, String f, {String dateKey = 'date', double Function(Doc)? by}) => l
      .where((d) => sameMonth(d.d(dateKey) ?? d.d('createdAt'), _m))
      .fold<double>(0, (a, d) => a + (by != null ? by(d) : d.n(f)));

  @override
  Widget build(BuildContext context) {
    List<Doc> docs(String c) => ref.watch(docsProvider(c)).valueOrNull ?? const <Doc>[];
    final tickets = docs('tickets');
    final sales = _sum(tickets, 'qty', dateKey: 'createdAt', by: (d) => d.n('qty') * d.n('unitPrice'));
    final qty = _sum(tickets, 'qty', dateKey: 'createdAt');
    final collected = _sum(docs('customerPayments'), 'amount');
    // purchases before VAT (input VAT is recoverable and appears in the VAT return)
    final purchases = _sum(docs('purchases'), 'total', by: (d) => d.n('net') != 0 ? d.n('net') : d.n('total'));
    final paidSuppliers = _sum(docs('supplierPayments'), 'amount');
    final exp = _sum(docs('expenses'), 'amount');
    final fuel = _sum(docs('fuel'), 'amount');
    final maint = _sum(docs('maintenance'), 'amount');
    final salaries = _sum(docs('salaryPayments'), 'net', dateKey: 'createdAt');
    final opex = exp + fuel + maint + salaries;
    final estimate = sales - purchases - opex;
    final rec = docs('customers').fold<double>(0, (a, c) => a + c.n('openingBalance') + c.n('totalSales') - c.n('totalPaid'));
    final pay = docs('suppliers').fold<double>(0, (a, s) => a + s.n('openingBalance') + s.n('totalPurchases') - s.n('totalPaid'));
    final bal = ref.watch(docProvider(('meta', 'treasury'))).valueOrNull?.n('balance') ?? 0;
    final banks = docs('bankAccounts').fold<double>(0, (a, b) => a + b.n('openingBalance') + b.n('balance'));
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';
    ExportTable table() => ExportTable(
          title: 'الملخص المالي ${monthKey(_m)}',
          company: company,
          subtitle: 'تقدير على أساس تواريخ التسجيل - ليس صافي ربح محاسبي',
          columns: const [ExportColumn('البند'), ExportColumn('القيمة (ج.م)', numeric: true)],
          rows: [
            ['مبيعات الشهر', sales], ['كمية المبيعات (م³)', qty], ['المحصّل من العملاء', collected],
            ['مشتريات الخامات (قبل الضريبة)', purchases], ['مصروفات عامة', exp], ['وقود', fuel], ['صيانة', maint], ['رواتب مصروفة', salaries],
            ['إجمالي المصروفات التشغيلية', opex], ['النتيجة التقديرية', estimate],
            ['رصيد الخزينة', bal], ['أرصدة البنوك', banks], ['مستحقات على العملاء', rec], ['مستحقات للموردين', pay], ['المسدد للموردين هذا الشهر', paidSuppliers],
          ],
        );

    Widget row(String l, double v, {Color? c, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Expanded(child: Text(l, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
            Text('${money(v)} ج.م', style: TextStyle(fontWeight: FontWeight.w800, color: c ?? AppColors.ink)),
          ]),
        );

    return NavyScaffold(
      title: 'التقارير المالية',
      actions: [ExportButton(category: 'التقارير', table: table)],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(onPressed: () => setState(() => _m = DateTime(_m.year, _m.month - 1)), icon: const Icon(Icons.chevron_right)),
          Text(monthKey(_m), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          IconButton(onPressed: () => setState(() => _m = DateTime(_m.year, _m.month + 1)), icon: const Icon(Icons.chevron_left)),
        ]),
        Panel(
          child: Column(children: [
            Align(alignment: Alignment.centerRight, child: Text('الإيرادات والتحصيل', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.blue))),
            row('مبيعات الشهر (إيراد)', sales, c: AppColors.success),
            row('كمية المبيعات (م³)', qty),
            row('المحصّل من العملاء (نقدي)', collected),
          ]),
        ),
        Panel(
          child: Column(children: [
            Align(alignment: Alignment.centerRight, child: Text('التكاليف والمصروفات', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.blue))),
            row('مشتريات الخامات', purchases),
            row('مصروفات عامة', exp),
            row('وقود', fuel),
            row('صيانة', maint),
            row('رواتب مصروفة', salaries),
            const Divider(),
            row('إجمالي المصروفات التشغيلية', opex, bold: true),
          ]),
        ),
        Panel(
          child: Column(children: [
            row('نتيجة تقديرية = مبيعات - مشتريات - مصروفات', estimate, c: estimate >= 0 ? AppColors.success : AppColors.danger, bold: true),
            Text(
                'تقدير على أساس تواريخ التسجيل، وليس صافي ربح محاسبي (لا يشمل الإهلاك أو تسوية المخزون أو الاستحقاقات).',
                style: TextStyle(fontSize: 11, color: AppColors.muted)),
          ]),
        ),
        Panel(
          child: Column(children: [
            Align(alignment: Alignment.centerRight, child: Text('المراكز الحالية (حتى اليوم)', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.blue))),
            row('رصيد الخزينة', bal),
            if (banks != 0) row('أرصدة البنوك', banks),
            row('مستحقات على العملاء', rec),
            row('مستحقات للموردين', pay),
            row('المسدد للموردين هذا الشهر', paidSuppliers),
          ]),
        ),
      ]),
    );
  }
}
