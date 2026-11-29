import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/data/entity_repo.dart';
import '../../../core/export/export_service.dart';
import '../../../core/export/export_table.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/util/fmt.dart';
import '../../../core/widgets/app_widgets.dart';
import '../domain/tax.dart';

/// Monthly VAT return worksheet: output VAT on issued sales documents minus input VAT on purchases.
class VatReturnPage extends ConsumerStatefulWidget {
  const VatReturnPage({super.key});
  @override
  ConsumerState<VatReturnPage> createState() => _VatReturnPageState();
}

class _VatReturnPageState extends ConsumerState<VatReturnPage> {
  DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final inv = (ref.watch(docsProvider('invoices')).valueOrNull ?? const <Doc>[]).where((d) => sameMonth(d.d('date'), _m)).toList();
    final pur = (ref.watch(docsProvider('purchases')).valueOrNull ?? const <Doc>[]).where((d) => sameMonth(d.d('date'), _m)).toList();
    final s = vatSummary([for (final d in inv) d.data], [for (final p in pur) p.data]);
    final company = ref.watch(companyProvider);
    final issued = inv.where((d) => d.s('status') == 'issued').toList();

    ExportTable table() => ExportTable(
          title: 'إقرار ضريبة القيمة المضافة ${monthKey(_m)}',
          company: company?.s('legalName') ?? '',
          subtitle: 'رقم التسجيل الضريبي ${company?.s('taxId') ?? '-'}',
          columns: const [ExportColumn('البيان'), ExportColumn('المستند'), ExportColumn('التاريخ'), ExportColumn('الطرف'),
            ExportColumn('القيمة قبل الضريبة', numeric: true), ExportColumn('الضريبة', numeric: true)],
          rows: [
            for (final d in issued)
              [
                d.s('documentType') == 'C' ? 'إشعار دائن (مخرجات -)' : 'مبيعات (مخرجات)', d.s('number'), d.d('date'), d.s('customerName'),
                ((d.data['totals'] as Map?)?['netAmount'] as num?)?.toDouble(), ((d.data['totals'] as Map?)?['vat'] as num?)?.toDouble(),
              ],
            for (final p in pur)
              ['مشتريات (مدخلات)', p.s('supplierInvoiceNo'), p.d('date'), p.s('supplierName'), p.n('net') == 0 ? p.n('total') : p.n('net'), p.n('vat')],
          ],
          totals: ['صافي الضريبة المستحقة', null, null, null, null, s.netPayable],
        );

    return NavyScaffold(
      title: 'إقرار القيمة المضافة',
      actions: [ExportButton(category: 'الضرائب', table: table)],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(onPressed: () => setState(() => _m = DateTime(_m.year, _m.month - 1)), icon: const Icon(Icons.chevron_right_rounded)),
          Text(monthKey(_m), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
          IconButton(onPressed: () => setState(() => _m = DateTime(_m.year, _m.month + 1)), icon: const Icon(Icons.chevron_left_rounded)),
        ]),
        kpiGrid(context, [
          KpiTile('ضريبة المخرجات (المبيعات)', money(s.outputVat), 'ج.م', Icons.north_east_rounded, AppColors.pink, AppColors.redTint,
              sub: '${s.invoices} فاتورة - ${s.creditNotes} إشعار دائن'),
          KpiTile('ضريبة المدخلات (المشتريات)', money(s.inputVat), 'ج.م', Icons.south_west_rounded, AppColors.teal, AppColors.greenTint,
              sub: '${pur.length} فاتورة مورد'),
          KpiTile(s.netPayable >= 0 ? 'صافي الضريبة المستحقة' : 'رصيد دائن مُرحّل', money(s.netPayable.abs()), 'ج.م', Icons.account_balance_rounded,
              s.netPayable >= 0 ? AppColors.danger : AppColors.success, AppColors.orangeTint),
          KpiTile('خصم من المنبع (لصالحنا)', money(s.withholdingDeducted), 'ج.م', Icons.receipt_rounded, AppColors.violet, AppColors.blueTint,
              sub: 'يُخصم من ضريبة الدخل'),
        ]),
        const SizedBox(height: 12),
        Panel(
          child: Column(children: [
            _row('صافي المبيعات الخاضعة', s.sales),
            _row('ضريبة المخرجات', s.outputVat),
            _row('صافي المشتريات', s.purchases),
            _row('ضريبة المدخلات القابلة للخصم', -s.inputVat),
            const Divider(),
            _row('الصافي', s.netPayable, strong: true),
          ]),
        ),
        Panel(
          accent: AppColors.info,
          child: Text(
            'ورقة عمل لمساعدتك في إعداد الإقرار الشهري على بوابة مصلحة الضرائب. تُحتسب الفواتير الصادرة فقط، '
            'وتُخصم إشعارات الدائن، وتُحتسب ضريبة المشتريات المسجلة مع رقم فاتورة المورد. راجع الإقرار مع المحاسب القانوني قبل تقديمه.',
            style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6),
          ),
        ),
      ]),
    );
  }

  Widget _row(String l, double v, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(l, style: TextStyle(fontWeight: strong ? FontWeight.w800 : FontWeight.w600, color: strong ? AppColors.ink : AppColors.muted))),
          Text(money(v), style: TextStyle(fontWeight: FontWeight.w800, fontSize: strong ? 18 : 14, color: AppColors.ink)),
        ]),
      );
}
