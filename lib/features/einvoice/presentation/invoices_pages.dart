import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:aerqon/core/config/app_config.dart';
import '../../../core/data/entity_repo.dart';
import '../../../core/export/export_service.dart';
import '../../../core/export/export_table.dart';
import '../../../core/tenant/branch_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/util/fmt.dart';
import '../../../core/widgets/app_widgets.dart';
import '../data/invoice_repo.dart';
import '../domain/invoice_pdf.dart';
import '../domain/tax.dart';

Color etaColor(String s) => switch (s) {
      'valid' => AppColors.success,
      'submitted' => AppColors.info,
      'invalid' || 'rejected' => AppColors.danger,
      'cancelled' => AppColors.muted,
      _ => AppColors.warning,
    };

String _eta(Doc d) => '${(d.data['eta'] as Map?)?['status'] ?? 'none'}';
double _total(Doc d) => ((d.data['totals'] as Map?)?['totalAmount'] as num? ?? 0).toDouble();
double _vat(Doc d) => ((d.data['totals'] as Map?)?['vat'] as num? ?? 0).toDouble();

/// Sales invoices, credit and debit notes with their tax and ETA status.
class InvoicesPage extends ConsumerStatefulWidget {
  const InvoicesPage({super.key, this.etaFocus = false});
  final bool etaFocus;
  @override
  ConsumerState<InvoicesPage> createState() => _InvoicesPageState();
}

class _InvoicesPageState extends ConsumerState<InvoicesPage> {
  late int _tab = widget.etaFocus ? 3 : 0;
  String _q = '';
  DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);

  static final _tabs = <(String, bool Function(Doc))>[
    ('الكل', (_) => true),
    ('مسودات', (d) => d.s('status') == 'draft'),
    ('صادرة', (d) => d.s('status') == 'issued'),
    ('لم تُرسل للضرائب', (d) => d.s('status') == 'issued' && (_eta(d) == 'none' || _eta(d) == 'invalid')),
    ('مقبولة ETA', (d) => _eta(d) == 'valid'),
  ];

  @override
  Widget build(BuildContext context) {
    // one month at a time (only that month is downloaded)
    final all = ref.watch(rangeDocsProvider(monthRange('invoices', _m))).valueOrNull ?? const <Doc>[];
    final list = all
        .where(_tabs[_tab].$2)
        .where((d) => _q.isEmpty || '${d.s('number')} ${d.s('customerName')}'.contains(_q))
        .toList()
      ..sort((a, b) => (b.d('date') ?? DateTime(2000)).compareTo(a.d('date') ?? DateTime(2000)));
    final issued = all.where((d) => d.s('status') == 'issued').toList();
    final monthIssued = issued;
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';

    ExportTable table() => ExportTable(
          title: 'فواتير المبيعات - شهر ${_m.month}/${_m.year}',
          company: company,
          subtitle: _tabs[_tab].$1,
          columns: const [
            ExportColumn('الرقم'), ExportColumn('النوع'), ExportColumn('التاريخ'), ExportColumn('العميل'),
            ExportColumn('الصافي', numeric: true), ExportColumn('ض.ق.م', numeric: true), ExportColumn('خصم منبع', numeric: true),
            ExportColumn('الإجمالي', numeric: true), ExportColumn('الحالة'), ExportColumn('ETA'), ExportColumn('UUID'),
          ],
          rows: [
            for (final d in list)
              [
                d.s('number'), docTitle(d.s('documentType')), d.d('date'), d.s('customerName'),
                ((d.data['totals'] as Map?)?['netAmount'] as num?)?.toDouble(), _vat(d),
                ((d.data['totals'] as Map?)?['withholding'] as num?)?.toDouble(), _total(d),
                invoiceStatusAr[d.s('status')] ?? '', etaStatusAr[_eta(d)] ?? '', '${(d.data['eta'] as Map?)?['uuid'] ?? ''}',
              ],
          ],
          totals: ['الإجمالي', null, null, null, null, list.fold<double>(0, (a, d) => a + _vat(d)), null, list.fold<double>(0, (a, d) => a + _total(d)), null, null, null],
        );

    return NavyScaffold(
      title: widget.etaFocus ? 'الفواتير الإلكترونية' : 'فواتير المبيعات',
      scroll: false,
      actions: [ExportButton(category: 'فواتير', table: table)],
      fab: FloatingActionButton.extended(
        onPressed: () => context.push('/invoices/new'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('فاتورة جديدة'),
      ),
      child: Column(children: [
        kpiGrid(context, [
          KpiTile('مبيعات الشهر', money(monthIssued.fold<double>(0, (a, d) => a + _total(d))), 'ج.م', Icons.receipt_long_rounded,
              AppColors.primaryBright, AppColors.blueTint, sub: '${monthIssued.length} مستند'),
          KpiTile('ضريبة القيمة المضافة', money(monthIssued.fold<double>(0, (a, d) => a + _vat(d))), 'ج.م', Icons.percent_rounded,
              AppColors.pink, AppColors.redTint, sub: 'الشهر ده'),
          KpiTile('بانتظار الإرسال', '${issued.where((d) => _eta(d) == 'none' || _eta(d) == 'invalid').length}', 'مستند',
              Icons.cloud_upload_rounded, AppColors.warning, AppColors.orangeTint, sub: 'لمنظومة الضرائب'),
        ]),
        MonthSwitcher(month: _m, onChanged: (m) => setState(() => _m = m)),
        TextField(
          onChanged: (v) => setState(() => _q = v.trim()),
          decoration: const InputDecoration(hintText: 'ابحث برقم الفاتورة أو العميل...', prefixIcon: Icon(Icons.search_rounded)),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 38,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (var i = 0; i < _tabs.length; i++)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(label: Text(_tabs[i].$1), selected: _tab == i, onSelected: (_) => setState(() => _tab = i)),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: list.isEmpty
              ? const EmptyState(icon: Icons.receipt_long_outlined, text: 'لا توجد فواتير هنا.\nأنشئ فاتورة من البونات أو ببنود يدوية.')
              : ListView.builder(
                  itemCount: list.length,
                  padding: const EdgeInsets.only(bottom: 90),
                  itemBuilder: (_, i) {
                    final d = list[i];
                    return Appear(
                      index: i,
                      child: Panel(
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          onTap: () => context.push('/invoices/${d.id}'),
                          leading: IconBox(d.s('documentType') == 'C' ? Icons.assignment_return_rounded : Icons.receipt_long_rounded,
                              d.s('documentType') == 'C' ? AppColors.danger : AppColors.primaryBright),
                          title: Text('${d.s('number')} - ${d.s('customerName')}', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink)),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Wrap(spacing: 6, runSpacing: 4, children: [
                              Text(dateStr(d.data['date']), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                              Pill(invoiceStatusAr[d.s('status')] ?? '', d.s('status') == 'issued' ? AppColors.success : AppColors.muted),
                              if (d.s('status') != 'draft') Pill('ETA: ${etaStatusAr[_eta(d)]}', etaColor(_eta(d))),
                            ]),
                          ),
                          trailing: Text(money(_total(d)), style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.blue)),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ editor

class InvoiceEditorPage extends ConsumerStatefulWidget {
  const InvoiceEditorPage({super.key, this.creditFor});
  final String? creditFor; // invoice id when creating a credit note
  @override
  ConsumerState<InvoiceEditorPage> createState() => _InvoiceEditorPageState();
}

class _InvoiceEditorPageState extends ConsumerState<InvoiceEditorPage> {
  String? _customer;
  String _type = 'I';
  String _rType = 'B';
  final _rId = TextEditingController();
  final _ref = TextEditingController();
  final _notes = TextEditingController();
  final _extra = TextEditingController(text: '0');
  DateTime _date = DateTime.now();
  final _lines = <InvoiceLine>[];
  bool _busy = false, _prefilled = false;
  String? _err;

  @override
  void dispose() {
    for (final c in [_rId, _ref, _notes, _extra]) {
      c.dispose();
    }
    super.dispose();
  }

  List<TaxRule> _defaultTaxes() {
    final c = ref.read(companyProvider);
    final rate = c?.data['defaultVat'] is num ? (c!.data['defaultVat'] as num).toDouble() : 14.0;
    return [TaxRule('T1', rate == 0 ? 'V003' : 'V009', rate, 'ضريبة القيمة المضافة')];
  }

  void _pickCustomer(Doc c) {
    setState(() {
      _customer = c.id;
      _rType = c.s('taxType').isEmpty ? 'B' : c.s('taxType');
      _rId.text = c.s('taxId');
    });
  }

  void _prefillCredit(Doc inv) {
    if (_prefilled) return;
    _prefilled = true;
    _type = 'C';
    _customer = inv.s('customerId');
    final r = (inv.data['receiver'] as Map?) ?? const {};
    _rType = '${r['type'] ?? 'B'}';
    _rId.text = '${r['id'] ?? ''}';
    _ref.text = '${(inv.data['eta'] as Map?)?['uuid'] ?? ''}';
    _notes.text = 'إشعار دائن على الفاتورة ${inv.s('number')}';
    _lines.addAll([for (final l in linesOf(inv.data)) InvoiceLine.fromJson({...l.toJson(), 'ticketId': null})]);
  }

  Future<void> _importTickets(Doc customer) async {
    final tickets = ref.read(docsWhereProvider(('tickets', 'customerId', customer.id))).valueOrNull ?? const <Doc>[];
    final used = {for (final l in _lines) l.ticketId};
    final open = tickets.where((t) => t.s('invoiceId').isEmpty && !used.contains(t.id)).toList();
    if (open.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('لا توجد بونات غير مفوترة لهذا العميل')));
      return;
    }
    final code = ref.read(companyProvider)?.s('defaultItemCode') ?? '';
    setState(() => _lines.addAll([
          for (final t in open)
            InvoiceLine(
              description: 'خرسانة جاهزة ${t.s('materialType')} جهد ${money(t.n('strength'))} - بون ${t.s('ticketNo')}',
              qty: t.n('qty'),
              unitPrice: t.n('unitPrice'),
              itemCode: code,
              internalCode: t.s('ticketNo'),
              unitType: 'MTQ',
              taxes: _defaultTaxes(),
              ticketId: t.id,
            ),
        ]));
  }

  Future<void> _save(Doc customer) async {
    if (_lines.isEmpty) {
      setState(() => _err = 'أضف بنداً واحداً على الأقل');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final company = ref.read(companyProvider);
      final id = await ref.read(invoiceRepoProvider).saveDraft(
            customer: customer,
            documentType: _type,
            date: _date,
            lines: _lines,
            extraDiscount: parseNum(_extra.text) ?? 0,
            references: _ref.text.trim().isEmpty ? const [] : [_ref.text.trim()],
            notes: _notes.text.trim(),
            prefix: company?.s('invoicePrefix').isNotEmpty == true ? company!.s('invoicePrefix') : 'INV',
            receiver: {
              'type': _rType,
              'id': _rId.text.trim(),
              'name': customer.s('name'),
              'country': _rType == 'F' ? '' : 'EG',
              'governate': customer.s('governate'),
              'regionCity': customer.s('regionCity'),
              'street': customer.s('street'),
              'buildingNumber': customer.s('buildingNumber'),
            },
          );
      if (mounted) context.pushReplacement('/invoices/$id');
    } catch (e) {
      setState(() => _err = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(docsProvider('customers')).valueOrNull ?? const <Doc>[];
    if (widget.creditFor != null) {
      final src = ref.watch(docProvider(('invoices', widget.creditFor!))).valueOrNull;
      if (src != null) _prefillCredit(src);
    }
    final customer = customers.where((c) => c.id == _customer).firstOrNull;
    final totals = computeTotals(_lines, extraDiscount: parseNum(_extra.text) ?? 0);
    return NavyScaffold(
      title: _type == 'C' ? 'إشعار دائن جديد' : (_type == 'D' ? 'إشعار مدين جديد' : 'فاتورة جديدة'),
      bottom: PFilledButton(
        onPressed: _busy || customer == null ? null : () => _save(customer),
        child: Text(_busy ? 'جاري الحفظ...' : 'حفظ كمسودة (${money(totals.totalAmount)} ج.م)'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'I', label: Text('فاتورة')),
                ButtonSegment(value: 'C', label: Text('إشعار دائن')),
                ButtonSegment(value: 'D', label: Text('إشعار مدين')),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _customer,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'العميل', prefixIcon: Icon(Icons.groups_rounded)),
              items: [for (final c in customers) DropdownMenuItem(value: c.id, child: Text(c.s('name')))],
              onChanged: (v) => _pickCustomer(customers.firstWhere((c) => c.id == v)),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('rt$_rType'),
                  initialValue: _rType,
                  decoration: const InputDecoration(labelText: 'نوع المشتري'),
                  items: const [
                    DropdownMenuItem(value: 'B', child: Text('شركة')),
                    DropdownMenuItem(value: 'P', child: Text('فرد')),
                    DropdownMenuItem(value: 'F', child: Text('أجنبي')),
                  ],
                  onChanged: (v) => setState(() => _rType = v ?? 'B'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _rId,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: _rType == 'B' ? 'رقم التسجيل الضريبي' : 'الرقم القومي / الهوية'),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            DateField(label: 'تاريخ المستند', onChanged: (d) => _date = d),
            if (_type != 'I') appField(_ref, 'UUID الفاتورة الأصلية (من منظومة الضرائب)', required: false),
          ]),
        ),
        SectionTitle('البنود (${_lines.length})',
            trailing: Wrap(spacing: 6, children: [
              if (customer != null && _type == 'I')
                TextButton.icon(onPressed: () => _importTickets(customer), icon: const Icon(Icons.receipt_rounded, size: 18), label: const Text('من البونات')),
              TextButton.icon(
                onPressed: () async {
                  final l = await showSheet<InvoiceLine>(context, _LineSheet(defaults: _defaultTaxes(), itemCode: ref.read(companyProvider)?.s('defaultItemCode') ?? ''));
                  if (l != null) setState(() => _lines.add(l));
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('بند يدوي'),
              ),
            ])),
        if (_lines.isEmpty) const Panel(child: Text('أضف البنود يدوياً، أو اختر العميل ثم (من البونات) لفوترة البونات غير المفوترة.')),
        for (var i = 0; i < _lines.length; i++)
          Panel(
            padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_lines[i].description, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                      '${money(_lines[i].qty)} ${_lines[i].unitType} × ${money(_lines[i].unitPrice)}'
                      '${_lines[i].discountRate > 0 ? ' - خصم ${money(_lines[i].discountRate)}%' : ''}'
                      ' - ${_lines[i].taxes.map((t) => t.labelAr.isEmpty ? '${t.type} ${t.rate}%' : t.labelAr).join('، ')}',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
              ),
              Text(money(_lines[i].total), style: const TextStyle(fontWeight: FontWeight.w800)),
              IconButton(onPressed: () => setState(() => _lines.removeAt(i)), icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger)),
            ]),
          ),
        Panel(
          child: Column(children: [
            _TotalRow('إجمالي المبيعات', totals.salesTotal),
            _TotalRow('الخصومات', totals.discountTotal),
            _TotalRow('ضريبة القيمة المضافة', totals.vat),
            _TotalRow('خصم من المنبع', -totals.withholding),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: TextField(
                controller: _extra,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'خصم إضافي على الفاتورة'),
              ),
            ),
            const Divider(),
            _TotalRow('الإجمالي المستحق', totals.totalAmount, strong: true),
          ]),
        ),
        appField(_notes, 'ملاحظات', required: false, lines: 2),
        if (_err != null) Text(_err!, style: const TextStyle(color: AppColors.danger)),
      ]),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow(this.label, this.value, {this.strong = false});
  final String label;
  final double value;
  final bool strong;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: strong ? AppColors.ink : AppColors.muted, fontWeight: strong ? FontWeight.w800 : FontWeight.w600))),
          Text(money(value), style: TextStyle(fontWeight: FontWeight.w800, fontSize: strong ? 18 : 14, color: AppColors.ink)),
        ]),
      );
}

class _LineSheet extends StatefulWidget {
  const _LineSheet({required this.defaults, required this.itemCode});
  final List<TaxRule> defaults;
  final String itemCode;
  @override
  State<_LineSheet> createState() => _LineSheetState();
}

class _LineSheetState extends State<_LineSheet> {
  final _desc = TextEditingController(text: 'خرسانة جاهزة');
  late final _code = TextEditingController(text: widget.itemCode);
  final _qty = TextEditingController();
  final _price = TextEditingController();
  final _disc = TextEditingController(text: '0');
  String _unit = 'MTQ';
  late final _taxes = <String>{for (final t in widget.defaults) '${t.type}/${t.subType}'};
  final _key = GlobalKey<FormState>();

  @override
  void dispose() {
    for (final c in [_desc, _code, _qty, _price, _disc]) {
      c.dispose();
    }
    super.dispose();
  }

  List<TaxRule> get _rules {
    final all = {for (final t in [...widget.defaults, ...kTaxPresets]) '${t.type}/${t.subType}': t};
    return [for (final k in _taxes) if (all[k] != null) all[k]!];
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _key,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('بند جديد', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
          const SizedBox(height: 12),
          appField(_desc, 'وصف الصنف'),
          appField(_code, 'كود الصنف لدى المصلحة (EGS / GS1)', required: false, hint: 'EG-123456789-C30'),
          Row(children: [
            Expanded(child: appField(_qty, 'الكمية', number: true)),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DropdownButtonFormField<String>(
                  initialValue: _unit,
                  decoration: const InputDecoration(labelText: 'الوحدة'),
                  items: [for (final u in kUnitTypes) DropdownMenuItem(value: u.$1, child: Text(u.$2))],
                  onChanged: (v) => _unit = v ?? _unit,
                ),
              ),
            ),
          ]),
          Row(children: [
            Expanded(child: appField(_price, 'سعر الوحدة', number: true)),
            const SizedBox(width: 10),
            Expanded(child: appField(_disc, 'خصم %', number: true, required: false)),
          ]),
          Text('الضرائب', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in kTaxPresets)
              FilterChip(
                label: Text(t.labelAr),
                selected: _taxes.contains('${t.type}/${t.subType}'),
                onSelected: (v) => setState(() {
                  final k = '${t.type}/${t.subType}';
                  if (v) {
                    if (t.type == 'T1') _taxes.removeWhere((x) => x.startsWith('T1/'));
                    if (t.type == 'T4') _taxes.removeWhere((x) => x.startsWith('T4/'));
                    _taxes.add(k);
                  } else {
                    _taxes.remove(k);
                  }
                }),
              ),
          ]),
          const SizedBox(height: 14),
          PFilledButton(
            onPressed: () {
              if (!_key.currentState!.validate()) return;
              Navigator.pop(
                context,
                InvoiceLine(
                  description: _desc.text.trim(),
                  itemCode: _code.text.trim(),
                  qty: parseNum(_qty.text)!,
                  unitPrice: parseNum(_price.text)!,
                  discountRate: parseNum(_disc.text) ?? 0,
                  unitType: _unit,
                  taxes: _rules,
                ),
              );
            },
            child: const Text('إضافة البند'),
          ),
        ]),
      );
}

// ------------------------------------------------------------------ detail

class InvoiceDetailPage extends ConsumerStatefulWidget {
  const InvoiceDetailPage(this.id, {super.key});
  final String id;
  @override
  ConsumerState<InvoiceDetailPage> createState() => _InvoiceDetailPageState();
}

class _InvoiceDetailPageState extends ConsumerState<InvoiceDetailPage> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() f, String ok) async {
    final m = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await f();
      m.showSnackBar(SnackBar(content: Text(ok)));
    } catch (e) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('تعذر التنفيذ'),
            content: SingleChildScrollView(child: Text('$e')),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('حسناً'))],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Doc? _branchDoc(Doc inv) {
    final id = inv.s('branchId');
    if (id.isEmpty) return null;
    return (ref.read(docsProvider('branches')).valueOrNull ?? const <Doc>[]).where((b) => b.id == id).firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final inv = ref.watch(docProvider(('invoices', widget.id))).valueOrNull;
    final company = ref.watch(companyProvider);
    ref.watch(selectedBranchProvider);
    if (inv == null) return const NavyScaffold(title: 'الفاتورة', child: Center(child: CircularProgressIndicator()));
    final repo = ref.read(invoiceRepoProvider);
    final lines = linesOf(inv.data);
    final totals = computeTotals(lines, extraDiscount: inv.n('extraDiscount'));
    final eta = (inv.data['eta'] as Map?) ?? const {};
    final etaSt = '${eta['status'] ?? 'none'}';
    final status = inv.s('status');
    final problems = validateEtaDocument(repo.etaDocument(inv, company, branch: _branchDoc(inv)));
    final r = (inv.data['receiver'] as Map?) ?? const {};

    return NavyScaffold(
      title: '${docTitle(inv.s('documentType'))} ${inv.s('number')}',
      actions: [
        IconButton(
          tooltip: 'PDF',
          icon: const Icon(Icons.picture_as_pdf_outlined),
          onPressed: () => _run(() async => ExportService.share(await repo.pdfFile(inv, company)), 'تم تجهيز PDF'),
        ),
        PopupMenuButton<String>(
          onSelected: (v) async {
            final svc = ref.read(exportServiceProvider);
            switch (v) {
              case 'drive':
                await _run(() async => svc.uploadToDrive(await repo.pdfFile(inv, company)), 'تم الحفظ على Google Drive');
              case 'cloud':
                await _run(() async => svc.uploadToCloud(await repo.pdfFile(inv, company), category: 'فواتير'), 'تم الحفظ في أرشيف الشركة');
              case 'json':
                await _run(() => ExportService.share(repo.etaJsonFile(inv, company, branch: _branchDoc(inv))), 'تم تصدير ملف ETA');
              case 'credit':
                context.push('/invoices/new?credit=${inv.id}');
              case 'etaCancel':
                final reason = await _askReason(context);
                if (reason != null && company != null) {
                  await _run(() => repo.cancelAtEta(inv, company, reason), 'تم إلغاء المستند في المنظومة وعكسه من حساب العميل');
                }
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'drive', child: Text('حفظ PDF على Google Drive')),
            if (AppConfig.documentsArchive) const PopupMenuItem(value: 'cloud', child: Text('حفظ PDF في سحابة الشركة')),
            const PopupMenuItem(value: 'json', child: Text('تصدير JSON لأداة التوقيع (ETA)')),
            if (status == 'issued' && inv.s('documentType') == 'I') const PopupMenuItem(value: 'credit', child: Text('إصدار إشعار دائن')),
            if (etaSt == 'valid' || etaSt == 'submitted') const PopupMenuItem(value: 'etaCancel', child: Text('إلغاء من منظومة الضرائب')),
          ],
        ),
      ],
      bottom: switch (status) {
        'draft' => Row(children: [
            Expanded(child: PFilledButton(onPressed: _busy ? null : () => _run(() => repo.issue(inv), 'تم إصدار المستند وترحيله لحساب العميل'), child: const Text('إصدار'))),
            const SizedBox(width: 10),
            Expanded(child: POutlinedButton(onPressed: _busy ? null : () => _run(() => repo.cancel(inv), 'تم الإلغاء'), child: const Text('إلغاء المسودة'))),
          ]),
        'issued' when etaSt == 'none' || etaSt == 'invalid' => PFilledButton(
            onPressed: _busy || company == null ? null : () => _run(() => repo.submit(inv, company, branch: _branchDoc(inv)), 'تم الإرسال لمنظومة الفاتورة الإلكترونية'),
            child: Text(_busy ? 'جاري الإرسال...' : 'إرسال لمنظومة الضرائب (ETA)'),
          ),
        'issued' when etaSt == 'submitted' => POutlinedButton(
            onPressed: _busy || company == null ? null : () => _run(() async => repo.refresh(inv, company), 'تم تحديث الحالة'),
            child: const Text('تحديث حالة المستند من المنظومة'),
          ),
        _ => null,
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 6, children: [
              Pill(invoiceStatusAr[status] ?? status, status == 'issued' ? AppColors.success : AppColors.muted),
              Pill('ETA: ${etaStatusAr[etaSt] ?? etaSt}', etaColor(etaSt)),
              if (inv.s('branchName').isNotEmpty) Pill(inv.s('branchName'), AppColors.teal),
            ]),
            const SizedBox(height: 10),
            Text('${r['name'] ?? inv.s('customerName')}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
            Text('${r['type'] == 'B' ? 'رقم التسجيل' : 'الهوية'}: ${r['id'] ?? '-'}  -  التاريخ ${dateStr(inv.data['date'])}',
                style: TextStyle(color: AppColors.muted, fontSize: 12)),
            if ('${eta['uuid'] ?? ''}'.isNotEmpty) SelectableText('UUID: ${eta['uuid']}', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 11, color: AppColors.muted)),
            if ('${eta['errors'] ?? ''}'.isNotEmpty) Text('${eta['errors']}', style: const TextStyle(color: AppColors.danger, fontSize: 12)),
          ]),
        ),
        if (status != 'cancelled' && problems.isNotEmpty && (etaSt == 'none' || etaSt == 'invalid'))
          Panel(
            accent: AppColors.warning,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('مطلوب قبل الإرسال لمنظومة الضرائب', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.warning)),
              const SizedBox(height: 6),
              for (final p in problems) Text('• $p', style: const TextStyle(fontSize: 12.5)),
              TextButton(onPressed: () => context.push('/company'), child: const Text('استكمال بيانات الشركة والضرائب')),
            ]),
          ),
        const SectionTitle('البنود'),
        for (final l in lines)
          Panel(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.description, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('${l.itemCode.isEmpty ? 'بدون كود' : l.itemCode} - ${money(l.qty)} ${l.unitType} × ${money(l.unitPrice)}',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
              ),
              Text(money(l.total), style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
          ),
        Panel(
          child: Column(children: [
            _TotalRow('إجمالي المبيعات', totals.salesTotal),
            _TotalRow('الخصومات', totals.discountTotal),
            _TotalRow('ضريبة القيمة المضافة', totals.vat),
            if (totals.withholding > 0) _TotalRow('خصم من المنبع', -totals.withholding),
            if (totals.extraDiscount > 0) _TotalRow('خصم إضافي', -totals.extraDiscount),
            const Divider(),
            _TotalRow('الإجمالي المستحق', totals.totalAmount, strong: true),
          ]),
        ),
        if (inv.s('notes').isNotEmpty) Panel(child: Text(inv.s('notes'))),
      ]),
    );
  }
}

Future<String?> _askReason(BuildContext context) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('إلغاء المستند من المنظومة'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('يسمح بالإلغاء خلال المدة التي تحددها المصلحة بعد قبول المستند. بعدها أصدر إشعار دائن.',
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 10),
        TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'سبب الإلغاء')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('رجوع')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger, minimumSize: const Size(110, 44)),
          onPressed: () => c.text.trim().length >= 3 ? Navigator.pop(context, c.text.trim()) : null,
          child: const Text('إلغاء المستند'),
        ),
      ],
    ),
  );
}
