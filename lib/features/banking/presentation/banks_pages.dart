import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/data/defs.dart';
import '../../../core/data/entity_page.dart';
import '../../../core/data/entity_repo.dart';
import '../../../core/export/export_service.dart';
import '../../../core/export/export_table.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/util/fmt.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../audit/change_requests.dart';
import '../domain/reconcile.dart';

double _balance(Doc a) => a.n('openingBalance') + a.n('balance');

/// All bank accounts with balances; add account, transfer between treasury and banks.
class BanksPage extends ConsumerWidget {
  const BanksPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(docsProvider('bankAccounts')).valueOrNull ?? const <Doc>[];
    final total = accounts.where((a) => a.s('currency') == 'EGP' || a.s('currency').isEmpty).fold<double>(0, (s, a) => s + _balance(a));
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';
    return NavyScaffold(
      title: 'البنوك والحسابات',
      actions: [
        ExportButton(category: 'البنوك', table: () => entityTable(bankAccountDef, accounts, company: company)),
      ],
      bottom: Row(children: [
        Expanded(child: PFilledButton(onPressed: () => showSheet(context, EntityForm(bankAccountDef)), child: const Text('+ حساب بنكي'))),
        const SizedBox(width: 10),
        Expanded(
          child: POutlinedButton(
            onPressed: accounts.isEmpty ? null : () => showSheet(context, TransferSheet(accounts: accounts)),
            child: const Text('تحويل / إيداع'),
          ),
        ),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          accent: AppColors.teal,
          child: Row(children: [
            const IconBox(Icons.account_balance_rounded, AppColors.teal),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('إجمالي الأرصدة البنكية (جنيه)', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                Text('${money(total)} ج.م', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.ink)),
              ]),
            ),
            Text('${accounts.length} حساب', style: TextStyle(color: AppColors.muted)),
          ]),
        ),
        if (accounts.isEmpty)
          const EmptyState(icon: Icons.account_balance_outlined, text: 'لا توجد حسابات بنكية بعد.\nأضف حسابات الشركة لربط التحصيل والسداد والشيكات بالبنك.'),
        for (var i = 0; i < accounts.length; i++)
          Appear(
            index: i,
            child: Panel(
              padding: EdgeInsets.zero,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                onTap: () => context.push('/banks/${accounts[i].id}'),
                leading: const IconBox(Icons.account_balance_rounded, AppColors.teal),
                title: Text(accounts[i].s('name'), style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink)),
                subtitle: Text('${accounts[i].s('bank')} - ${accounts[i].s('accountNo')}', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                trailing: Text('${money(_balance(accounts[i]))} ${accounts[i].s('currency')}',
                    style: TextStyle(fontWeight: FontWeight.w800, color: _balance(accounts[i]) < 0 ? AppColors.danger : AppColors.blue)),
              ),
            ),
          ),
      ]),
    );
  }
}

/// One account: balance, movements, deposit / withdraw, import statement, reconcile.
class BankAccountPage extends ConsumerWidget {
  const BankAccountPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final acc = ref.watch(docProvider(('bankAccounts', id))).valueOrNull;
    final tx = ref.watch(docsWhereProvider(('bankTx', 'accountId', id))).valueOrNull ?? const <Doc>[];
    final lines = ref.watch(docsWhereProvider(('bankStatementLines', 'accountId', id))).valueOrNull ?? const <Doc>[];
    if (acc == null) return NavyScaffold(title: 'الحساب البنكي', child: const Center(child: CircularProgressIndicator()));
    final open = tx.where((t) => t.data['reconciled'] != true).length;
    final pending = lines.where((l) => l.s('status') == 'unmatched').length;
    final sorted = [...tx]..sort((a, b) => (b.d('date') ?? DateTime(2000)).compareTo(a.d('date') ?? DateTime(2000)));
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';

    ExportTable table() {
      final asc = sorted.reversed.toList();
      var run = acc.n('openingBalance');
      return ExportTable(
        title: 'كشف حساب ${acc.s('name')}',
        company: company,
        subtitle: '${acc.s('bank')} - ${acc.s('accountNo')} - رصيد افتتاحي ${money(acc.n('openingBalance'))}',
        columns: const [
          ExportColumn('التاريخ'), ExportColumn('البيان'), ExportColumn('المرجع'), ExportColumn('إيداع', numeric: true),
          ExportColumn('سحب', numeric: true), ExportColumn('الرصيد', numeric: true), ExportColumn('مُسوّى'),
        ],
        rows: [
          for (final t in asc)
            [
              t.d('date'), t.s('statement'), t.s('reference'),
              t.s('type') == 'in' ? t.n('amount') : null,
              t.s('type') == 'out' ? t.n('amount') : null,
              run += t.s('type') == 'in' ? t.n('amount') : -t.n('amount'),
              t.data['reconciled'] == true ? 'نعم' : 'لا',
            ],
        ],
      );
    }

    return NavyScaffold(
      title: acc.s('name'),
      actions: [ExportButton(category: 'البنوك', table: table)],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${acc.s('bank')} - ${acc.s('accountNo')}', style: TextStyle(color: AppColors.muted)),
            if (acc.s('iban').isNotEmpty) SelectableText('IBAN ${acc.s('iban')}', textDirection: TextDirection.ltr, style: TextStyle(color: AppColors.muted, fontSize: 12)),
            const SizedBox(height: 6),
            Text('${money(_balance(acc))} ${acc.s('currency')}', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.ink)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 6, children: [
              Pill('$open حركة غير مُسوّاة', open == 0 ? AppColors.success : AppColors.warning),
              if (pending > 0) Pill('$pending سطر كشف بانتظار المطابقة', AppColors.info),
            ]),
          ]),
        ),
        Wrap(spacing: 10, runSpacing: 10, children: [
          _Action(Icons.south_west_rounded, 'إيداع', AppColors.success, () => showSheet(context, _BankTxSheet(acc, isIn: true))),
          _Action(Icons.north_east_rounded, 'سحب / مصروف', AppColors.danger, () => showSheet(context, _BankTxSheet(acc, isIn: false))),
          _Action(Icons.swap_horiz_rounded, 'تحويل', AppColors.blue, () {
            final all = ref.read(docsProvider('bankAccounts')).valueOrNull ?? [acc];
            showSheet(context, TransferSheet(accounts: all, from: acc));
          }),
          _Action(Icons.upload_file_rounded, 'استيراد كشف', AppColors.violet, () => importStatement(context, ref, acc)),
          _Action(Icons.rule_rounded, 'التسوية البنكية', AppColors.accent, () => context.push('/banks/$id/reconcile')),
        ]),
        const SectionTitle('حركات الحساب'),
        if (sorted.isEmpty) const EmptyState(icon: Icons.receipt_long_outlined, text: 'لا توجد حركات بعد'),
        for (final t in sorted.take(300))
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            accent: t.s('type') == 'in' ? AppColors.success : AppColors.danger,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              onLongPress: () => requestEdit(context, ref, 'bankTx', t),
              title: Text(t.s('statement'), style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
              subtitle: Text([dateStr(t.data['date']), if (t.s('person').isNotEmpty) t.s('person'), if (t.s('reference').isNotEmpty) 'مرجع ${t.s('reference')}'].join(' - '),
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${t.s('type') == 'in' ? '+' : '-'} ${money(t.n('amount'))}',
                    style: TextStyle(fontWeight: FontWeight.w800, color: t.s('type') == 'in' ? AppColors.success : AppColors.danger)),
                const SizedBox(width: 6),
                Icon(t.data['reconciled'] == true ? Icons.verified_rounded : Icons.schedule_rounded,
                    size: 18, color: t.data['reconciled'] == true ? AppColors.success : AppColors.faint),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action(this.icon, this.label, this.color, this.onTap);
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ActionChip(
        avatar: Icon(icon, size: 18, color: color),
        label: Text(label),
        onPressed: onTap,
      );
}

class _BankTxSheet extends ConsumerStatefulWidget {
  const _BankTxSheet(this.account, {required this.isIn});
  final Doc account;
  final bool isIn;
  @override
  ConsumerState<_BankTxSheet> createState() => _BankTxSheetState();
}

class _BankTxSheetState extends ConsumerState<_BankTxSheet> {
  final _statement = TextEditingController();
  final _amount = TextEditingController();
  final _person = TextEditingController();
  final _ref = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    for (final c in [_statement, _amount, _person, _ref]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetForm(
        title: '${widget.isIn ? 'إيداع في' : 'سحب من'} ${widget.account.s('name')}',
        onSave: () => ref.read(entityRepoProvider).addBankTx(
              accountId: widget.account.id,
              accountName: widget.account.s('name'),
              isIn: widget.isIn,
              statement: _statement.text.trim(),
              amount: parseNum(_amount.text)!,
              person: _person.text.trim(),
              reference: _ref.text.trim(),
              date: _date,
            ),
        children: [
          appField(_statement, 'البيان', hint: widget.isIn ? 'إيداع نقدي / فوائد / تحويل وارد' : 'مصاريف بنكية / سحب / تحويل صادر'),
          appField(_amount, 'المبلغ', number: true),
          appField(_person, 'الطرف الآخر', required: false),
          appField(_ref, 'رقم المرجع (كما يظهر في كشف البنك)', required: false),
          DateField(label: 'التاريخ', onChanged: (d) => _date = d),
        ],
      );
}

/// Treasury <-> bank or bank <-> bank. A null side means the cash treasury.
class TransferSheet extends ConsumerStatefulWidget {
  const TransferSheet({super.key, required this.accounts, this.from});
  final List<Doc> accounts;
  final Doc? from;
  @override
  ConsumerState<TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends ConsumerState<TransferSheet> {
  late String _from = widget.from?.id ?? '';
  String _to = '';
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  Doc? _acc(String id) => widget.accounts.where((a) => a.id == id).firstOrNull;

  Widget _pick(String label, String value, ValueChanged<String> on) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            const DropdownMenuItem(value: '', child: Text('الخزينة النقدية')),
            for (final a in widget.accounts) DropdownMenuItem(value: a.id, child: Text('${a.s('name')} (${money(_balance(a))})')),
          ],
          onChanged: (v) => setState(() => on(v ?? '')),
        ),
      );

  @override
  Widget build(BuildContext context) => SheetForm(
        title: 'تحويل أموال',
        button: 'تنفيذ التحويل',
        onSave: () => ref.read(entityRepoProvider).transfer(
              from: _acc(_from),
              to: _acc(_to),
              amount: parseNum(_amount.text)!,
              date: _date,
              notes: _notes.text.trim(),
            ),
        children: [
          _pick('من', _from, (v) => _from = v),
          _pick('إلى', _to, (v) => _to = v),
          appField(_amount, 'المبلغ', number: true),
          DateField(label: 'التاريخ', onChanged: (d) => _date = d),
          appField(_notes, 'ملاحظات', required: false),
          if (_from == _to)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('اختر طرفين مختلفين', style: TextStyle(color: AppColors.danger, fontSize: 12)),
            ),
        ],
      );
}

/// Pick a CSV / Excel bank statement, parse it and save its lines for reconciliation.
Future<void> importStatement(BuildContext context, WidgetRef ref, Doc account) async {
  final messenger = ScaffoldMessenger.of(context);
  final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['csv', 'xlsx', 'txt']);
  final file = picked.firstOrNull;
  if (file == null) return;
  final bytes = await file.readAsBytes();
  final ext = (file.extension ?? '').toLowerCase().replaceAll('.', '');
  final rows = ext == 'xlsx' ? excelRows(bytes) : parseCsv(utf8.decode(bytes, allowMalformed: true));
  final parsed = parseStatement(rows);
  if (parsed.error != null) {
    messenger.showSnackBar(SnackBar(content: Text(parsed.error!), backgroundColor: AppColors.danger));
    return;
  }
  if (!context.mounted) return;
  final inSum = parsed.lines.where((l) => l.amount > 0).fold<double>(0, (a, l) => a + l.amount);
  final outSum = parsed.lines.where((l) => l.amount < 0).fold<double>(0, (a, l) => a - l.amount);
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text('استيراد ${file.name}'),
      content: Text('عدد الحركات: ${parsed.lines.length}\n'
          'إيداعات: ${money(inSum)}\nمسحوبات: ${money(outSum)}\n'
          '${parsed.skipped > 0 ? 'صفوف تم تجاهلها (بدون تاريخ أو مبلغ): ${parsed.skipped}' : ''}'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('استيراد')),
      ],
    ),
  );
  if (ok != true) return;
  final n = await ref.read(entityRepoProvider).importStatementLines(account.id, [
    for (final l in parsed.lines)
      {'date': Timestamp.fromDate(l.date), 'amount': l.amount, 'description': l.description, 'reference': l.reference, 'file': file.name},
  ]);
  messenger.showSnackBar(SnackBar(content: Text('تم استيراد $n حركة. افتح التسوية البنكية للمطابقة.')));
}

/// Automatic matching of imported statement lines with the book movements of one account.
class ReconcilePage extends ConsumerStatefulWidget {
  const ReconcilePage(this.id, {super.key});
  final String id;
  @override
  ConsumerState<ReconcilePage> createState() => _ReconcilePageState();
}

class _ReconcilePageState extends ConsumerState<ReconcilePage> {
  final _skip = <String>{}; // suggested matches the user unticked
  int _tolerance = 5;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final acc = ref.watch(docProvider(('bankAccounts', widget.id))).valueOrNull;
    final lineDocs = (ref.watch(docsWhereProvider(('bankStatementLines', 'accountId', widget.id))).valueOrNull ?? const <Doc>[])
        .where((l) => l.s('status') == 'unmatched')
        .toList();
    final txDocs = (ref.watch(docsWhereProvider(('bankTx', 'accountId', widget.id))).valueOrNull ?? const <Doc>[])
        .where((t) => t.data['reconciled'] != true)
        .toList();
    if (acc == null) return NavyScaffold(title: 'التسوية البنكية', child: const Center(child: CircularProgressIndicator()));
    final r = autoReconcile(
      [for (final l in lineDocs) StatementLine(id: l.id, date: l.d('date') ?? DateTime.now(), amount: l.n('amount'), description: l.s('description'), reference: l.s('reference'))],
      [for (final t in txDocs) BookEntry(id: t.id, date: t.d('date') ?? DateTime.now(), amount: t.s('type') == 'in' ? t.n('amount') : -t.n('amount'), reference: t.s('reference'), statement: t.s('statement'))],
      dayTolerance: _tolerance,
    );
    final chosen = r.matches.where((m) => !_skip.contains(m.line.id)).toList();
    final lineById = {for (final l in lineDocs) l.id: l};
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';

    ExportTable table() => ExportTable(
          title: 'تسوية ${acc.s('name')}',
          company: company,
          subtitle: 'رصيد الدفاتر ${money(_balance(acc))}',
          columns: const [ExportColumn('النوع'), ExportColumn('التاريخ'), ExportColumn('البيان'), ExportColumn('المرجع'), ExportColumn('المبلغ', numeric: true)],
          rows: [
            for (final m in r.matches) ['مطابقة', m.line.date, '${m.line.description} = ${m.entry.statement}', m.line.reference, m.line.amount],
            for (final l in r.unmatchedLines) ['في كشف البنك فقط', l.date, l.description, l.reference, l.amount],
            for (final e in r.unmatchedEntries) ['في الدفاتر فقط', e.date, e.statement, e.reference, e.amount],
          ],
        );

    return NavyScaffold(
      title: 'التسوية البنكية - ${acc.s('name')}',
      actions: [ExportButton(category: 'البنوك', table: table)],
      bottom: PFilledButton(
        onPressed: chosen.isEmpty || _busy
            ? null
            : () async {
                setState(() => _busy = true);
                await ref.read(entityRepoProvider).reconcile([for (final m in chosen) (m.line.id, m.entry.id)]);
                if (mounted) setState(() => _busy = false);
              },
        child: Text('اعتماد ${chosen.length} مطابقة'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        kpiGrid(context, [
          KpiTile('مطابقات مقترحة', '${r.matches.length}', 'حركة', Icons.link_rounded, AppColors.success, AppColors.greenTint),
          KpiTile('في الكشف فقط', '${r.unmatchedLines.length}', 'سطر', Icons.receipt_rounded, AppColors.warning, AppColors.orangeTint,
              sub: money(r.statementTotal)),
          KpiTile('في الدفاتر فقط', '${r.unmatchedEntries.length}', 'حركة', Icons.menu_book_rounded, AppColors.info, AppColors.blueTint,
              sub: money(r.bookTotal)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Text('فرق التاريخ المسموح', style: TextStyle(color: AppColors.muted)),
          Expanded(
            child: Slider(
              value: _tolerance.toDouble(),
              min: 0,
              max: 15,
              divisions: 15,
              label: '$_tolerance يوم',
              onChanged: (v) => setState(() => _tolerance = v.round()),
            ),
          ),
          Text('$_tolerance يوم'),
        ]),
        if (lineDocs.isEmpty)
          const Panel(child: Text('لا توجد أسطر كشف بانتظار المطابقة. استورد كشف البنك (CSV أو Excel) من صفحة الحساب.')),
        if (r.matches.isNotEmpty) const SectionTitle('المطابقات المقترحة'),
        for (final m in r.matches)
          Panel(
            padding: EdgeInsets.zero,
            child: CheckboxListTile(
              value: !_skip.contains(m.line.id),
              onChanged: (v) => setState(() => v! ? _skip.remove(m.line.id) : _skip.add(m.line.id)),
              title: Text('${money(m.line.amount)} - ${dateStr(m.line.date)}', style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('الكشف: ${m.line.description}\nالدفاتر: ${m.entry.statement}', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              secondary: Pill(m.score >= 150 ? 'مرجع مطابق' : 'مبلغ وتاريخ', m.score >= 150 ? AppColors.success : AppColors.info),
            ),
          ),
        if (r.unmatchedLines.isNotEmpty) const SectionTitle('في كشف البنك وغير مسجلة في الدفاتر'),
        for (final l in r.unmatchedLines)
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            accent: l.amount > 0 ? AppColors.success : AppColors.danger,
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.description.isEmpty ? '(بدون بيان)' : l.description, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('${dateStr(l.date)}${l.reference.isEmpty ? '' : ' - ${l.reference}'} - ${money(l.amount)}',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
              ),
              TextButton(
                onPressed: () => ref.read(entityRepoProvider).bookStatementLine(
                    acc, lineById[l.id]!, l.amount < 0 ? 'مصروفات بنكية: ${l.description}' : 'إيداع بنكي: ${l.description}'),
                child: const Text('تسجيل'),
              ),
              TextButton(
                onPressed: () => ref.read(entityRepoProvider).update('bankStatementLines', l.id, {'status': 'ignored'}),
                child: Text('تجاهل', style: TextStyle(color: AppColors.muted)),
              ),
            ]),
          ),
        if (r.unmatchedEntries.isNotEmpty) const SectionTitle('في الدفاتر ولم تظهر في الكشف بعد'),
        for (final e in r.unmatchedEntries)
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(children: [
              Expanded(child: Text('${e.statement} - ${dateStr(e.date)}', style: const TextStyle(fontWeight: FontWeight.w600))),
              Text(money(e.amount), style: TextStyle(fontWeight: FontWeight.w800, color: e.amount >= 0 ? AppColors.success : AppColors.danger)),
            ]),
          ),
        const SizedBox(height: 12),
      ]),
    );
  }
}
