import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/entity_repo.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/license/license.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';

DateTime _monthStart(DateTime m) => DateTime(m.year, m.month);
DateTime _monthEnd(DateTime m) => DateTime(m.year, m.month + 1);

Widget _monthBar(DateTime m, ValueChanged<DateTime> on) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(onPressed: () => on(DateTime(m.year, m.month - 1)), icon: const Icon(Icons.chevron_right_rounded)),
      Text(monthKey(m), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      IconButton(onPressed: () => on(DateTime(m.year, m.month + 1)), icon: const Icon(Icons.chevron_left_rounded)),
    ]);

/// Balances of every customer for a month: opening, sales, collections, closing.
class CustomerBalancesPage extends ConsumerStatefulWidget {
  const CustomerBalancesPage({super.key});
  @override
  ConsumerState<CustomerBalancesPage> createState() => _CustomerBalancesPageState();
}

class _CustomerBalancesPageState extends ConsumerState<CustomerBalancesPage> {
  DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);
  bool _onlyOpen = false;

  @override
  Widget build(BuildContext context) {
    final from = _monthStart(_m), to = _monthEnd(_m);
    // movements from the month start until today only; older history is folded into the running totals
    // kept on each customer (totalSales / totalPaid), so the opening balance is rolled back from those
    List<Doc> docs(String c) => periodDocs(ref, c, from, kFarFuture);
    final customers = docs('customers');
    final tickets = docs('tickets');
    final pays = docs('customerPayments');
    final invs = ref.watch(licenseProvider).has('einvoice') ? docs('invoices').where((i) => i.s('status') == 'issued').toList() : const <Doc>[];

    // sales movements: ticket value (date = createdAt) and invoice extras (taxes, manual lines, credit notes)
    final rows = <(Doc, double, double, double, double)>[]; // customer, opening, sales, paid, closing
    for (final c in customers) {
      // today's balance from the running totals, then roll back the movements after the month
      final now = c.n('openingBalance') + c.n('totalSales') - c.n('totalPaid');
      var sales = 0.0, paid = 0.0, later = 0.0;
      void add(DateTime? d, double v, bool isSale) {
        if (d == null || d.isBefore(from)) return;
        if (d.isBefore(to)) {
          isSale ? sales += v : paid += v;
        } else {
          later += isSale ? v : -v;
        }
      }

      for (final t in tickets.where((t) => t.s('customerId') == c.id)) {
        add(t.d('createdAt'), t.n('qty') * t.n('unitPrice'), true);
      }
      for (final i in invs.where((i) => i.s('customerId') == c.id)) {
        add(i.d('date'), i.n('receivableDelta'), true);
      }
      for (final p in pays.where((p) => p.s('customerId') == c.id)) {
        add(p.d('date'), p.n('amount'), false);
      }
      final closing = now - later;
      rows.add((c, closing - sales + paid, sales, paid, closing));
    }
    final shown = rows.where((r) => !_onlyOpen || r.$5.abs() > .005).toList()..sort((a, b) => b.$5.compareTo(a.$5));
    double tot(int i) => shown.fold<double>(0, (a, r) => a + [r.$2, r.$3, r.$4, r.$5][i]);

    return NavyScaffold(
      title: 'كشوف حسابات العملاء',
      actions: [
        ExportButton(
          category: 'كشوف حساب',
          table: () => ExportTable(
            title: 'أرصدة العملاء ${monthKey(_m)}',
            company: ref.read(companyProvider)?.s('legalName') ?? '',
            columns: const [ExportColumn('العميل'), ExportColumn('المشروع'), ExportColumn('رصيد أول المدة', numeric: true),
              ExportColumn('مبيعات الشهر', numeric: true), ExportColumn('المحصّل', numeric: true), ExportColumn('رصيد آخر المدة', numeric: true)],
            rows: [for (final r in shown) [r.$1.s('name'), r.$1.s('project'), r.$2, r.$3, r.$4, r.$5]],
            totals: ['الإجمالي', '', tot(0), tot(1), tot(2), tot(3)],
          ),
        ),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _monthBar(_m, (v) => setState(() => _m = v)),
        kpiGrid(context, [
          KpiTile('مبيعات الشهر', money(tot(1)), 'ج.م', Icons.trending_up_rounded, AppColors.primaryBright, AppColors.blueTint),
          KpiTile('المحصّل', money(tot(2)), 'ج.م', Icons.call_received_rounded, AppColors.success, AppColors.greenTint),
          KpiTile('المستحق آخر الشهر', money(tot(3)), 'ج.م', Icons.account_balance_wallet_rounded, AppColors.danger, AppColors.redTint, sub: '${shown.where((r) => r.$5 > .005).length} عميل مدين'),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _onlyOpen,
          onChanged: (v) => setState(() => _onlyOpen = v),
          title: const Text('العملاء اللي عليهم رصيد فقط'),
        ),
        for (final r in shown)
          Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              onTap: () => context.push('/customers/${r.$1.id}'),
              title: Text(r.$1.s('name'), style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('أول المدة ${money(r.$2)} + مبيعات ${money(r.$3)} − تحصيل ${money(r.$4)}', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              trailing: Text(money(r.$5), style: TextStyle(fontWeight: FontWeight.w800, color: r.$5 > .005 ? AppColors.danger : AppColors.success)),
            ),
          ),
      ]),
    );
  }
}

/// Monthly financial statement: treasury and banks opening / inflows by item / outflows by item / closing.
class MonthlyStatementPage extends ConsumerStatefulWidget {
  const MonthlyStatementPage({super.key});
  @override
  ConsumerState<MonthlyStatementPage> createState() => _MonthlyStatementPageState();
}

class _MonthlyStatementPageState extends ConsumerState<MonthlyStatementPage> {
  DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final lic = ref.watch(licenseProvider);
    final from = _monthStart(_m), to = _monthEnd(_m);
    // movements from the month start until today: enough to roll today's balances back to the opening
    List<Doc> docs(String c) => periodDocs(ref, c, from, kFarFuture);
    double signed(Doc e) => e.s('type') == 'in' ? e.n('amount') : -e.n('amount');

    // cash: opening = current balance − every movement dated from the month start onwards
    final treasury = docs('treasury');
    final cashNow = ref.watch(docProvider(('meta', 'treasury'))).valueOrNull?.n('balance') ?? 0;
    final cashOpening = cashNow - treasury.where((e) => !(e.d('date') ?? DateTime(2000)).isBefore(from)).fold<double>(0, (a, e) => a + signed(e));
    final cashMonth = treasury.where((e) {
      final d = e.d('date');
      return d != null && !d.isBefore(from) && d.isBefore(to);
    }).toList();

    final bankTx = lic.has('banking') ? docs('bankTx') : const <Doc>[];
    final bankNow = lic.has('banking') ? docs('bankAccounts').fold<double>(0, (a, b) => a + b.n('balance')) : 0.0;
    final bankOpeningBal = lic.has('banking') ? docs('bankAccounts').fold<double>(0, (a, b) => a + b.n('openingBalance')) : 0.0;
    final bankOpening = bankOpeningBal + bankNow - bankTx.where((e) => !(e.d('date') ?? DateTime(2000)).isBefore(from)).fold<double>(0, (a, e) => a + signed(e));
    final bankMonth = bankTx.where((e) {
      final d = e.d('date');
      return d != null && !d.isBefore(from) && d.isBefore(to);
    }).toList();

    // transfers between treasury and banks are internal: shown, but labelled
    Map<String, double> group(Iterable<Doc> l, bool inflow) {
      final m = <String, double>{};
      for (final e in l.where((e) => (e.s('type') == 'in') == inflow)) {
        final k = e.s('refType') == 'transfer' ? 'تحويلات داخلية' : (e.s('statement').isEmpty ? 'أخرى' : e.s('statement').split(' ').take(3).join(' '));
        m[k] = (m[k] ?? 0) + e.n('amount');
      }
      return Map.fromEntries(m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));
    }

    final all = [...cashMonth, ...bankMonth];
    final ins = group(all, true), outs = group(all, false);
    final totalIn = ins.values.fold<double>(0, (a, v) => a + v), totalOut = outs.values.fold<double>(0, (a, v) => a + v);
    final opening = cashOpening + bankOpening;
    final closing = opening + totalIn - totalOut;

    ExportTable table() => ExportTable(
          title: 'الكشف المالي الشهري ${monthKey(_m)}',
          company: ref.read(companyProvider)?.s('legalName') ?? '',
          subtitle: 'الخزينة${lic.has('banking') ? ' والبنوك' : ''}',
          columns: const [ExportColumn('القسم'), ExportColumn('البند'), ExportColumn('المبلغ', numeric: true)],
          rows: [
            ['أول المدة', 'رصيد الخزينة', cashOpening],
            if (lic.has('banking')) ['أول المدة', 'أرصدة البنوك', bankOpening],
            for (final e in ins.entries) ['المقبوضات', e.key, e.value],
            ['المقبوضات', 'إجمالي المقبوضات', totalIn],
            for (final e in outs.entries) ['المدفوعات', e.key, e.value],
            ['المدفوعات', 'إجمالي المدفوعات', totalOut],
            ['آخر المدة', 'الرصيد النقدي والبنكي', closing],
          ],
        );

    Widget line(String k, double v, {Color? c, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(k, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
            Text(money(v), style: TextStyle(fontWeight: FontWeight.w800, color: c ?? AppColors.ink)),
          ]),
        );

    return NavyScaffold(
      title: 'الكشف المالي الشهري',
      actions: [ExportButton(category: 'التقارير', table: table)],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _monthBar(_m, (v) => setState(() => _m = v)),
        kpiGrid(context, [
          KpiTile('رصيد أول الشهر', money(opening), 'ج.م', Icons.first_page_rounded, AppColors.muted, AppColors.blueTint),
          KpiTile('المقبوضات', money(totalIn), 'ج.م', Icons.south_west_rounded, AppColors.success, AppColors.greenTint),
          KpiTile('المدفوعات', money(totalOut), 'ج.م', Icons.north_east_rounded, AppColors.danger, AppColors.redTint),
          KpiTile('رصيد آخر الشهر', money(closing), 'ج.م', Icons.last_page_rounded, AppColors.primaryBright, AppColors.blueTint),
        ]),
        const SizedBox(height: 12),
        Panel(
          child: Column(children: [
            line('رصيد الخزينة أول الشهر', cashOpening),
            if (lic.has('banking')) line('أرصدة البنوك أول الشهر', bankOpening),
            const Divider(),
            const Align(alignment: AlignmentDirectional.centerStart, child: Text('المقبوضات', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.success))),
            for (final e in ins.entries) line(e.key, e.value),
            line('إجمالي المقبوضات', totalIn, c: AppColors.success, bold: true),
            const Divider(),
            const Align(alignment: AlignmentDirectional.centerStart, child: Text('المدفوعات', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.danger))),
            for (final e in outs.entries) line(e.key, e.value),
            line('إجمالي المدفوعات', totalOut, c: AppColors.danger, bold: true),
            const Divider(),
            line('الرصيد النقدي والبنكي آخر الشهر', closing, bold: true),
          ]),
        ),
        Text('التحويلات بين الخزينة والبنوك تظهر في البندين (داخلة وخارجة) ولا تغيّر الرصيد الإجمالي.', style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
      ]),
    );
  }
}
