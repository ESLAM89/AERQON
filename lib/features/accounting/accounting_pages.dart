import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/data/entity_repo.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import 'data/server_ledger.dart';
import 'domain/ledger.dart';

/// The whole journal, rebuilt live from the station's records (complete history: the trial balance and the
/// balance sheet need every movement). Only while an accounting screen is open. For large companies the
/// server books (Cloud Functions, AppConfig.serverBooks) keep monthly totals instead.
final journalProvider = Provider.autoDispose<List<JEntry>>((ref) {
  List<Rec> r(String c) => [for (final d in ref.watch(allDocsProvider(c)).valueOrNull ?? const <Doc>[]) {...d.data, '_id': d.id}];
  return buildJournal(AccSources(
    treasury: r('treasury'),
    bankTx: r('bankTx'),
    tickets: r('tickets'),
    purchases: r('purchases'),
    invoices: r('invoices'),
    customerPayments: r('customerPayments'),
    supplierPayments: r('supplierPayments'),
    materialIssues: r('materialIssues'),
    customers: r('customers'),
    suppliers: r('suppliers'),
    manual: r('journal'),
  ));
});

const _views = ['اليومية الأمريكية', 'دفتر الأستاذ', 'ميزان المراجعة', 'قائمة الدخل', 'الميزانية العمومية'];
const _sources = {
  'treasury': 'خزينة',
  'bankTx': 'بنك',
  'tickets': 'مبيعات',
  'purchases': 'توريد',
  'invoices': 'فاتورة',
  'customerPayments': 'تحصيل',
  'supplierPayments': 'سداد',
  'materialIssues': 'استهلاك',
  'customers': 'افتتاحي',
  'suppliers': 'افتتاحي',
  'journal': 'قيد يدوي',
  'meta': 'افتتاحي',
  'month': 'إجمالي شهري',
};

class AccountingPage extends ConsumerStatefulWidget {
  const AccountingPage({super.key, this.view = 0});
  final int view;
  @override
  ConsumerState<AccountingPage> createState() => _AccountingPageState();
}

class _AccountingPageState extends ConsumerState<AccountingPage> {
  late int _view = widget.view;
  int _period = 0; // 0 month, 1 year, 2 everything
  DateTime _day = DateTime.now();
  String _account = '1100';

  (DateTime?, DateTime?) get _range => switch (_period) {
        0 => (DateTime(_day.year, _day.month), DateTime(_day.year, _day.month + 1)),
        1 => (DateTime(_day.year), DateTime(_day.year + 1)),
        _ => (null, null),
      };

  String get _label => switch (_period) { 0 => 'شهر ${_day.month}/${_day.year}', 1 => 'سنة ${_day.year}', _ => 'كل الفترات' };

  void _shift(int d) => setState(() => _day = _period == 0 ? DateTime(_day.year, _day.month + d) : DateTime(_day.year + d, _day.month));

  @override
  Widget build(BuildContext context) {
    final server = ref.watch(serverBooksProvider);
    final (from, to) = _range;
    final ms = (from?.millisecondsSinceEpoch, to?.millisecondsSinceEpoch);
    // Server books: monthly totals for the statements; the period's postings for the journal / ledger detail.
    final j = !server
        ? ref.watch(journalProvider)
        : switch (_view) {
            0 => ref.watch(periodPostingsProvider(ms)).valueOrNull ?? const <JEntry>[],
            1 => [
                for (final e in ref.watch(monthTotalsProvider).valueOrNull ?? const <JEntry>[])
                  if (from != null && e.date.isBefore(from)) e,
                ...ref.watch(accountPostingsProvider((_account, ms.$1, ms.$2))).valueOrNull ?? const <JEntry>[],
              ],
            _ => ref.watch(monthTotalsProvider).valueOrNull ?? const <JEntry>[],
          };
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';
    final body = switch (_view) {
      0 => _journal(j, from, to),
      1 => _ledger(j, from, to),
      2 => _trial(j, from, to),
      3 => _income(j, from, to),
      _ => _balance(j, to),
    };
    return NavyScaffold(
      title: 'الحسابات العامة',
      actions: [ExportButton(category: 'الحسابات', table: () => _export(j, from, to, company))],
      fab: FloatingActionButton.extended(
        onPressed: () => showSheet(context, const ManualEntrySheet()),
        icon: const Icon(Icons.post_add_rounded),
        label: const Text('قيد يدوي'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (var i = 0; i < _views.length; i++)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(label: Text(_views[i]), selected: _view == i, onSelected: (_) => setState(() => _view = i)),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        Row(children: [
          if (_period != 2) IconButton(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_right)),
          Expanded(
            child: Text(_view == 4 ? 'في نهاية $_label' : _label,
                textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ),
          if (_period != 2) IconButton(onPressed: () => _shift(1), icon: const Icon(Icons.chevron_left)),
        ]),
        Center(
          child: SegmentedButton<int>(
            segments: const [ButtonSegment(value: 0, label: Text('شهري')), ButtonSegment(value: 1, label: Text('سنوي')), ButtonSegment(value: 2, label: Text('الكل'))],
            selected: {_period},
            onSelectionChanged: (v) => setState(() => _period = v.first),
          ),
        ),
        const SizedBox(height: 8),
        if (AppConfig.serverBooks) _BooksStatus(server: server),
        body,
        const SizedBox(height: 80),
      ]),
    );
  }

  // ---------------------------------------------------------------- views

  Widget _journal(List<JEntry> j, DateTime? from, DateTime? to) {
    final list = j.where((e) => (from == null || !e.date.isBefore(from)) && (to == null || e.date.isBefore(to))).toList().reversed.toList();
    if (list.isEmpty) return const EmptyState(icon: Icons.menu_book_rounded, text: 'لا توجد قيود في هذه الفترة');
    final dr = list.fold<double>(0, (a, e) => a + e.debit);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(child: Text('${list.length} قيد - إجمالي المدين = إجمالي الدائن = ${money(dr)}', style: const TextStyle(fontWeight: FontWeight.w700))),
      for (final e in list.take(400)) _EntryCard(e),
      if (list.length >= 400) Text('يظهر آخر 400 قيد. اختر فترة أقصر أو صدّر الملف.', style: TextStyle(color: AppColors.muted, fontSize: 12)),
    ]);
  }

  Widget _ledger(List<JEntry> j, DateTime? from, DateTime? to) {
    final l = ledgerOf(j, _account, from: from, to: to);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DropdownButtonFormField<String>(
        initialValue: _account,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'الحساب'),
        items: [for (final a in kAccounts) DropdownMenuItem(value: a.code, child: Text('${a.code} - ${a.name}', overflow: TextOverflow.ellipsis))],
        onChanged: (v) => setState(() => _account = v ?? _account),
      ),
      const SizedBox(height: 8),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _kv('رصيد أول المدة', l.opening),
          _kv('حركة مدينة', l.debit),
          _kv('حركة دائنة', l.credit),
          const Divider(),
          _kv('رصيد آخر المدة', l.closing, bold: true),
        ]),
      ),
      if (l.lines.isEmpty) const EmptyState(icon: Icons.menu_book_rounded, text: 'لا توجد حركة على الحساب في هذه الفترة'),
      for (final x in l.lines.reversed.take(400))
        Panel(
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(x.entry.memo, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${dateStr(x.entry.date)}${x.party.isEmpty ? '' : ' - ${x.party}'}', style: TextStyle(fontSize: 11, color: AppColors.muted)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (x.debit != 0) Text('مدين ${money(x.debit)}', style: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.w700)),
              if (x.credit != 0) Text('دائن ${money(x.credit)}', style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
              Text('الرصيد ${money(x.balance)}', style: TextStyle(fontSize: 11, color: AppColors.muted)),
            ]),
          ]),
        ),
    ]);
  }

  Widget _trial(List<JEntry> j, DateTime? from, DateTime? to) {
    final tb = trialBalance(j, from: from, to: to);
    final dr = tb.fold<double>(0, (a, r) => a + r.closeDr), cr = tb.fold<double>(0, (a, r) => a + r.closeCr);
    final ok = (dr - cr).abs() < 0.01;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        accent: ok ? AppColors.success : AppColors.danger,
        child: Text(ok ? 'الميزان متزن: مدين ${money(dr)} = دائن ${money(cr)}' : 'الميزان غير متزن! الفرق ${money(dr - cr)}',
            style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      Panel(
        child: Column(children: [
          const _Row('الحساب', 'مدين', 'دائن', header: true),
          for (final r in tb)
            if (r.closeDr != 0 || r.closeCr != 0)
              InkWell(
                onTap: () => setState(() {
                  _account = r.account.code;
                  _view = 1;
                }),
                child: _Row('${r.account.code} ${r.account.name}', r.closeDr == 0 ? '' : money(r.closeDr), r.closeCr == 0 ? '' : money(r.closeCr)),
              ),
          const Divider(),
          _Row('الإجمالي', money(dr), money(cr), header: true),
        ]),
      ),
      Text('الأرصدة في نهاية الفترة. اضغط على حساب لفتح دفتر الأستاذ.', style: TextStyle(fontSize: 11, color: AppColors.muted)),
    ]);
  }

  Widget _income(List<JEntry> j, DateTime? from, DateTime? to) {
    final s = incomeStatement(j, from: from, to: to);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('الإيرادات', style: TextStyle(fontWeight: FontWeight.w800)),
        for (final e in s.revenues.entries) _kv(e.key.name, e.value),
        _kv('إجمالي الإيرادات', s.totalRevenue, bold: true),
        const Divider(),
        _kv('تكلفة الخامات المستهلكة', -s.cogs),
        _kv('مجمل الربح', s.grossProfit, bold: true),
        const Divider(),
        const Text('المصروفات', style: TextStyle(fontWeight: FontWeight.w800)),
        for (final e in s.expenses.entries)
          if (e.key.code != '5100') _kv(e.key.name, -e.value),
        const Divider(),
        _kv(s.netProfit >= 0 ? 'صافي الربح' : 'صافي الخسارة', s.netProfit, bold: true, color: s.netProfit >= 0 ? AppColors.success : AppColors.danger),
      ]),
    );
  }

  Widget _balance(List<JEntry> j, DateTime? to) {
    final b = balanceSheet(j, asOf: to);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('الأصول', style: TextStyle(fontWeight: FontWeight.w800)),
          for (final e in b.assets.entries)
            if (e.value.abs() > 0.004) _kv(e.key.name, e.value),
          _kv('إجمالي الأصول', b.totalAssets, bold: true),
        ]),
      ),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('الالتزامات', style: TextStyle(fontWeight: FontWeight.w800)),
          for (final e in b.liabilities.entries)
            if (e.value.abs() > 0.004) _kv(e.key.name, e.value),
          _kv('إجمالي الالتزامات', b.totalLiabilities, bold: true),
          const Divider(),
          const Text('حقوق الملكية', style: TextStyle(fontWeight: FontWeight.w800)),
          for (final e in b.equity.entries)
            if (e.value.abs() > 0.004) _kv(e.key.name, e.value),
          _kv('أرباح (خسائر) محتجزة', b.retained),
          _kv('إجمالي حقوق الملكية', b.totalEquity, bold: true),
          const Divider(),
          _kv('الالتزامات + حقوق الملكية', b.totalLiabilities + b.totalEquity, bold: true),
        ]),
      ),
      Panel(
        accent: b.balanced ? AppColors.success : AppColors.danger,
        child: Text(b.balanced ? 'الميزانية متزنة ✓' : 'الميزانية غير متزنة', style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    ]);
  }

  Widget _kv(String k, double v, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(k, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
          Text(money(v), style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: color)),
        ]),
      );

  // ---------------------------------------------------------------- export

  ExportTable _export(List<JEntry> j, DateTime? from, DateTime? to, String company) {
    switch (_view) {
      case 0:
        final list = j.where((e) => (from == null || !e.date.isBefore(from)) && (to == null || e.date.isBefore(to)));
        return ExportTable(
          title: 'اليومية الأمريكية - $_label',
          company: company,
          columns: const [ExportColumn('التاريخ'), ExportColumn('البيان'), ExportColumn('الحساب'), ExportColumn('مدين', numeric: true), ExportColumn('دائن', numeric: true), ExportColumn('المصدر'), ExportColumn('بواسطة')],
          rows: [
            for (final e in list)
              for (final l in e.lines)
                [e.date, e.memo, '${l.account} ${accountOf(l.account).name}${l.party.isEmpty ? '' : ' - ${l.party}'}', l.debit == 0 ? null : l.debit, l.credit == 0 ? null : l.credit, _sources[e.source] ?? e.source, e.by],
          ],
          totals: ['', 'الإجمالي', '', list.fold<double>(0, (a, e) => a + e.debit), list.fold<double>(0, (a, e) => a + e.credit), '', ''],
        );
      case 1:
        final l = ledgerOf(j, _account, from: from, to: to);
        return ExportTable(
          title: 'دفتر الأستاذ - ${l.account.name} - $_label',
          company: company,
          subtitle: 'رصيد أول المدة: ${money(l.opening)}',
          columns: const [ExportColumn('التاريخ'), ExportColumn('البيان'), ExportColumn('الطرف'), ExportColumn('مدين', numeric: true), ExportColumn('دائن', numeric: true), ExportColumn('الرصيد', numeric: true)],
          rows: [for (final x in l.lines) [x.entry.date, x.entry.memo, x.party, x.debit == 0 ? null : x.debit, x.credit == 0 ? null : x.credit, x.balance]],
          totals: ['', 'الإجمالي', '', l.debit, l.credit, l.closing],
        );
      case 2:
        final tb = trialBalance(j, from: from, to: to);
        return ExportTable(
          title: 'ميزان المراجعة - $_label',
          company: company,
          columns: const [
            ExportColumn('الكود'), ExportColumn('الحساب'),
            ExportColumn('أول المدة مدين', numeric: true), ExportColumn('أول المدة دائن', numeric: true),
            ExportColumn('حركة مدين', numeric: true), ExportColumn('حركة دائن', numeric: true),
            ExportColumn('آخر المدة مدين', numeric: true), ExportColumn('آخر المدة دائن', numeric: true),
          ],
          rows: [for (final r in tb) [r.account.code, r.account.name, r.openDr, r.openCr, r.dr, r.cr, r.closeDr, r.closeCr]],
          totals: [
            '', 'الإجمالي',
            for (final f in <double Function(TrialRow)>[(r) => r.openDr, (r) => r.openCr, (r) => r.dr, (r) => r.cr, (r) => r.closeDr, (r) => r.closeCr])
              tb.fold<double>(0, (a, r) => a + f(r)),
          ],
        );
      case 3:
        final s = incomeStatement(j, from: from, to: to);
        return ExportTable(
          title: 'قائمة الدخل - $_label',
          company: company,
          columns: const [ExportColumn('البند'), ExportColumn('المبلغ', numeric: true)],
          rows: [
            for (final e in s.revenues.entries) [e.key.name, e.value],
            ['إجمالي الإيرادات', s.totalRevenue],
            ['تكلفة الخامات المستهلكة', -s.cogs],
            ['مجمل الربح', s.grossProfit],
            for (final e in s.expenses.entries)
              if (e.key.code != '5100') [e.key.name, -e.value],
          ],
          totals: ['صافي الربح', s.netProfit],
        );
      default:
        final b = balanceSheet(j, asOf: to);
        return ExportTable(
          title: 'الميزانية العمومية - $_label',
          company: company,
          columns: const [ExportColumn('البند'), ExportColumn('المبلغ', numeric: true)],
          rows: [
            ['الأصول', null],
            for (final e in b.assets.entries) [e.key.name, e.value],
            ['إجمالي الأصول', b.totalAssets],
            ['الالتزامات', null],
            for (final e in b.liabilities.entries) [e.key.name, e.value],
            ['حقوق الملكية', null],
            for (final e in b.equity.entries) [e.key.name, e.value],
            ['أرباح (خسائر) محتجزة', b.retained],
          ],
          totals: ['الالتزامات + حقوق الملكية', b.totalLiabilities + b.totalEquity],
        );
    }
  }
}

class _Row extends StatelessWidget {
  const _Row(this.a, this.b, this.c, {this.header = false});
  final String a, b, c;
  final bool header;
  @override
  Widget build(BuildContext context) {
    final st = TextStyle(fontWeight: header ? FontWeight.w800 : FontWeight.w500, fontSize: 13);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(flex: 5, child: Text(a, style: st)),
        Expanded(flex: 3, child: Text(b, style: st, textAlign: TextAlign.end)),
        Expanded(flex: 3, child: Text(c, style: st, textAlign: TextAlign.end)),
      ]),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard(this.e);
  final JEntry e;
  @override
  Widget build(BuildContext context) => Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(e.memo, style: const TextStyle(fontWeight: FontWeight.w800))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: AppColors.navy.withValues(alpha: .08), borderRadius: BorderRadius.circular(8)),
              child: Text(_sources[e.source] ?? e.source, style: const TextStyle(fontSize: 11)),
            ),
          ]),
          Text('${e.date.year < 2001 ? 'أرصدة افتتاحية' : dateStr(e.date)}${e.by.isEmpty ? '' : ' - بواسطة ${e.by}'}',
              style: TextStyle(fontSize: 11, color: AppColors.muted)),
          const SizedBox(height: 4),
          for (final l in e.lines)
            Padding(
              padding: EdgeInsetsDirectional.only(start: l.credit != 0 ? 24 : 0, top: 2),
              child: Row(children: [
                Expanded(
                  child: Text('${l.debit != 0 ? 'من ح/' : 'إلى ح/'} ${accountOf(l.account).name}${l.party.isEmpty ? '' : ' (${l.party})'}',
                      style: const TextStyle(fontSize: 13)),
                ),
                Text(money(l.debit != 0 ? l.debit : l.credit),
                    style: TextStyle(fontWeight: FontWeight.w700, color: l.debit != 0 ? AppColors.navy : AppColors.danger)),
              ]),
            ),
        ]),
      );
}

/// Manual journal entry (opening balances, depreciation, reclassification...). Must balance.
class ManualEntrySheet extends ConsumerStatefulWidget {
  const ManualEntrySheet({super.key});
  @override
  ConsumerState<ManualEntrySheet> createState() => _ManualEntrySheetState();
}

class _ManualEntrySheetState extends ConsumerState<ManualEntrySheet> {
  final _memo = TextEditingController();
  DateTime _date = DateTime.now();
  final _lines = <({String account, TextEditingController dr, TextEditingController cr})>[];

  @override
  void initState() {
    super.initState();
    _addLine('1100');
    _addLine('3100');
  }

  void _addLine(String acc) => _lines.add((account: acc, dr: TextEditingController(), cr: TextEditingController()));

  @override
  void dispose() {
    _memo.dispose();
    for (final l in _lines) {
      l.dr.dispose();
      l.cr.dispose();
    }
    super.dispose();
  }

  double _sum(bool dr) => _lines.fold(0.0, (a, l) => a + (parseNum((dr ? l.dr : l.cr).text) ?? 0));

  @override
  Widget build(BuildContext context) {
    final dr = _sum(true), cr = _sum(false);
    return SheetForm(
      title: 'قيد يومية يدوي',
      onSave: () async {
        if (dr == 0 || (dr - cr).abs() > 0.004) throw 'القيد غير متزن: المدين ${money(dr)} والدائن ${money(cr)}';
        await ref.read(entityRepoProvider).add('journal', {
          'memo': _memo.text.trim(),
          'date': _date,
          'lines': [
            for (final l in _lines)
              if ((parseNum(l.dr.text) ?? 0) != 0 || (parseNum(l.cr.text) ?? 0) != 0)
                {'account': l.account, 'debit': parseNum(l.dr.text) ?? 0, 'credit': parseNum(l.cr.text) ?? 0},
          ],
        });
      },
      children: [
        appField(_memo, 'البيان (مثلاً: رصيد افتتاحي / إهلاك / تسوية)'),
        DateField(label: 'التاريخ', onChanged: (d) => _date = d),
        for (var i = 0; i < _lines.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Expanded(
                flex: 5,
                child: DropdownButtonFormField<String>(
                  initialValue: _lines[i].account,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الحساب', isDense: true),
                  items: [for (final a in kAccounts) DropdownMenuItem(value: a.code, child: Text('${a.code} ${a.name}', overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setState(() => _lines[i] = (account: v ?? _lines[i].account, dr: _lines[i].dr, cr: _lines[i].cr)),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 3,
                child: TextField(
                    controller: _lines[i].dr,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'مدين', isDense: true),
                    onChanged: (_) => setState(() {})),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 3,
                child: TextField(
                    controller: _lines[i].cr,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'دائن', isDense: true),
                    onChanged: (_) => setState(() {})),
              ),
            ]),
          ),
        TextButton.icon(onPressed: () => setState(() => _addLine('5290')), icon: const Icon(Icons.add), label: const Text('سطر جديد')),
        Text('مدين ${money(dr)} - دائن ${money(cr)}${(dr - cr).abs() < 0.005 ? ' ✓ متزن' : ' (غير متزن)'}',
            style: TextStyle(fontWeight: FontWeight.w800, color: (dr - cr).abs() < 0.005 ? AppColors.success : AppColors.danger)),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Where the numbers come from + the "rebuild books" action.
class _BooksStatus extends ConsumerWidget {
  const _BooksStatus({required this.server});
  final bool server;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(ledgerRebuildProvider);
    final status = r?.s('status') ?? '';
    final busy = status == 'requested' || status == 'running';
    final text = switch (status) {
      'requested' || 'running' => 'جاري بناء الدفاتر على السيرفر...',
      'failed' => 'فشل بناء الدفاتر: ${r?.s('error')}',
      'done' => server ? 'الأرقام من دفاتر السيرفر (تتحدث تلقائياً مع كل حركة)' : 'فرع محدد: الحساب مباشر من حركات الفرع',
      _ => 'الحساب مباشر من الحركات. لتقارير سريعة ودقيقة لأي حجم بيانات اضغط "بناء الدفاتر" مرة واحدة.',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Icon(server ? Icons.cloud_done_rounded : Icons.calculate_rounded, size: 18, color: status == 'failed' ? AppColors.danger : AppColors.muted),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: TextStyle(fontSize: 12, color: AppColors.muted))),
        TextButton(
          onPressed: busy
              ? null
              : () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('بناء الدفاتر'),
                      content: const Text('سيعيد السيرفر ترحيل كل الحركات من البداية. قد يستغرق دقائق للمحطات الكبيرة. متابعة؟'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
                        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ابدأ')),
                      ],
                    ),
                  );
                  if (ok == true) await requestLedgerRebuild(ref);
                },
          child: Text(busy ? 'جاري...' : (status == 'done' ? 'إعادة البناء' : 'بناء الدفاتر')),
        ),
      ]),
    );
  }
}
