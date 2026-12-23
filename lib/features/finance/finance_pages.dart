import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/defs.dart';
import '../../core/data/entity_page.dart';
import '../../core/attachments/attachments.dart';
import '../audit/change_requests.dart';
import '../accounting/domain/ledger.dart';
import '../../core/data/entity_repo.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/license/license.dart';
import '../../core/tenant/branch_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';

const _methods = [('cash', 'نقدي'), ('cheque', 'شيك'), ('transfer', 'تحويل بنكي')];
String _methodAr(String m) => _methods.where((e) => e.$1 == m).map((e) => e.$2).firstOrNull ?? m;

class CustomersPage extends StatelessWidget {
  const CustomersPage({super.key});
  @override
  Widget build(BuildContext context) => EntityPage(customerDef, tab: 1, onTap: (d) => context.push('/customers/${d.id}'));
}

class SuppliersPage extends StatelessWidget {
  const SuppliersPage({super.key});
  @override
  Widget build(BuildContext context) => EntityPage(supplierDef, onTap: (d) => context.push('/suppliers/${d.id}'));
}

class LedgerRow {
  LedgerRow(this.date, this.label, this.debit, this.credit, {this.source});
  final DateTime date;
  final String label;
  final double debit, credit; // debit increases the balance, credit reduces it
  final (String, Doc)? source; // editable financial record behind this row
}

/// Account statement as an export table (running balance included).
ExportTable ledgerTable(String title, double opening, List<LedgerRow> rows, {String company = ''}) {
  final sorted = [...rows]..sort((a, b) => a.date.compareTo(b.date));
  var run = opening;
  return ExportTable(
    title: title,
    company: company,
    subtitle: 'رصيد افتتاحي: ${money(opening)}',
    columns: const [ExportColumn('التاريخ'), ExportColumn('البيان'), ExportColumn('مدين', numeric: true), ExportColumn('دائن', numeric: true), ExportColumn('الرصيد', numeric: true)],
    rows: [
      for (final r in sorted) [r.date, r.label, r.debit == 0 ? null : r.debit, r.credit == 0 ? null : r.credit, run += r.debit - r.credit],
    ],
    totals: ['', 'الإجمالي', sorted.fold<double>(0, (a, r) => a + r.debit), sorted.fold<double>(0, (a, r) => a + r.credit), run],
  );
}

class _Sum extends StatelessWidget {
  const _Sum(this.label, this.value, this.color);
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Panel(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: color)),
          ]),
        ),
      );
}

class _Ledger extends ConsumerWidget {
  const _Ledger(this.opening, this.rows);
  final double opening;
  final List<LedgerRow> rows;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sorted = [...rows]..sort((a, b) => a.date.compareTo(b.date));
    var run = opening;
    final tiles = <Widget>[];
    for (final r in sorted) {
      run += r.debit - r.credit;
      final src = r.source?.$2;
      final voided = src?.data['voided'] == true;
      final edits = (src?.data['editHistory'] as List?) ?? const [];
      final by = src?.s('createdByName') ?? '';
      final lastEdit = edits.isEmpty ? null : edits.last as Map;
      tiles.add(Panel(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        child: ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(voided ? '${r.label} (محذوفة)' : r.label,
              style: TextStyle(fontWeight: FontWeight.w700, decoration: voided ? TextDecoration.lineThrough : null)),
          subtitle: Text([
            dateStr(r.date),
            if (by.isNotEmpty) 'بواسطة $by',
            if (lastEdit != null) '${voided ? 'حذفها' : 'عدّلها'} ${lastEdit['byName'] ?? ''}',
          ].join(' - ')),
          onLongPress: r.source == null || voided ? null : () => requestEdit(context, ref, r.source!.$1, r.source!.$2),
          leading: r.source == null || voided
              ? null
              : PopupMenuButton<int>(
                  tooltip: 'تعديل / حذف',
                  icon: const Icon(Icons.more_vert_rounded, size: 20),
                  onSelected: (v) => v == 0
                      ? requestEdit(context, ref, r.source!.$1, r.source!.$2)
                      : requestVoid(context, ref, r.source!.$1, r.source!.$2),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 0, child: ListTile(dense: true, leading: Icon(Icons.edit_rounded), title: Text('تعديل'))),
                    PopupMenuItem(value: 1, child: ListTile(dense: true, leading: Icon(Icons.delete_outline_rounded, color: AppColors.danger), title: Text('حذف'))),
                  ],
                ),
          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(r.debit > 0 ? '+ ${money(r.debit)}' : '- ${money(r.credit)}',
                style: TextStyle(fontWeight: FontWeight.w800, color: r.debit > 0 ? AppColors.warning : AppColors.success)),
            Text('الرصيد ${money(run)}', style: TextStyle(fontSize: 11, color: AppColors.muted)),
          ]),
        ),
      ));
    }
    if (opening != 0) {
      tiles.insert(0, Panel(child: Text('رصيد افتتاحي: ${money(opening)} ج.م', style: const TextStyle(fontWeight: FontWeight.w700))));
    }
    if (tiles.isEmpty) return const Padding(padding: EdgeInsets.all(24), child: EmptyState(icon: Icons.receipt_long_outlined, text: 'لا توجد حركات بعد'));
    return Column(children: tiles.reversed.toList());
  }
}

// ---------------- Customer ----------------
class CustomerDetailPage extends ConsumerWidget {
  const CustomerDetailPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(docProvider(('customers', id))).valueOrNull;
    final tickets = ref.watch(docsWhereProvider(('tickets', 'customerId', id))).valueOrNull ?? const <Doc>[];
    final pays = ref.watch(docsWhereProvider(('customerPayments', 'customerId', id))).valueOrNull ?? const <Doc>[];
    final invs = ref.watch(licenseProvider).has('einvoice')
        ? (ref.watch(docsWhereProvider(('invoices', 'customerId', id))).valueOrNull ?? const <Doc>[])
        : const <Doc>[];
    if (c == null) return const NavyScaffold(title: 'العميل', child: Center(child: CircularProgressIndicator()));
    final rows = [
      for (final t in tickets)
        LedgerRow(t.d('createdAt') ?? DateTime.now(),
            'بون ${t.s('ticketNo')} - ${money(t.n('qty'))} م³ × ${money(t.n('unitPrice'))}', t.n('qty') * t.n('unitPrice'), 0),
      for (final p in pays)
        LedgerRow(p.d('date') ?? DateTime.now(),
            'دفعة ${_methodAr(p.s('method'))}${p.s('notes').isEmpty ? '' : ' - ${p.s('notes')}'}', 0, p.n('amount'),
            source: ('customerPayments', p)),
      // issued invoices: only the part not already billed through tickets (taxes, manual lines)
      for (final i in invs)
        if (i.s('status') == 'issued' && i.n('receivableDelta') != 0)
          LedgerRow(i.d('date') ?? DateTime.now(), '${i.s('documentType') == 'C' ? 'إشعار دائن' : 'فاتورة'} ${i.s('number')} (ضرائب وبنود إضافية)',
              i.n('receivableDelta') > 0 ? i.n('receivableDelta') : 0, i.n('receivableDelta') < 0 ? -i.n('receivableDelta') : 0),
    ];
    final sales = rows.fold<double>(0, (a, r) => a + r.debit);
    final paid = rows.fold<double>(0, (a, r) => a + r.credit);
    final opening = c.n('openingBalance');
    final qty = tickets.fold<double>(0, (a, t) => a + t.n('qty'));
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';
    return NavyScaffold(
      title: c.s('name'),
      actions: [ExportButton(category: 'كشوف حساب', table: () => ledgerTable('كشف حساب ${c.s('name')}', opening, rows, company: company))],
      bottom: PFilledButton(
        onPressed: () => showSheet(context, _PaymentSheet(customer: true, partyId: id, partyName: c.s('name'))),
        child: const Text('+ تسجيل دفعة'),
      ),
      child: Column(children: [
        Row(children: [
          _Sum('إجمالي المبيعات', money(sales), AppColors.navy),
          const SizedBox(width: 10),
          _Sum('المدفوع', money(paid), AppColors.success),
          const SizedBox(width: 10),
          _Sum('المتبقي', money(opening + sales - paid), AppColors.danger),
        ]),
        Panel(child: Text('الكميات: ${money(qty)} م³ في ${tickets.length} بون${c.s('project').isEmpty ? '' : ' - ${c.s('project')}'}')),
        SectionTitle('كشف الحساب', trailing: Text('⋮ للتعديل أو الحذف (بعد الاعتماد)', style: TextStyle(fontSize: 11, color: AppColors.muted))),
        _Ledger(opening, rows),
      ]),
    );
  }
}

class _PaymentSheet extends ConsumerStatefulWidget {
  const _PaymentSheet({required this.customer, required this.partyId, required this.partyName});
  final bool customer;
  final String partyId, partyName;
  @override
  ConsumerState<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends ConsumerState<_PaymentSheet> {
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  final _ref = TextEditingController();
  String _method = 'cash';
  String? _bank;
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    _ref.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banks = ref.watch(licenseProvider).has('banking') ? (ref.watch(docsProvider('bankAccounts')).valueOrNull ?? const <Doc>[]) : const <Doc>[];
    return SheetForm(
        title: widget.customer ? 'دفعة من ${widget.partyName}' : 'سداد إلى ${widget.partyName}',
        onSave: () => ref.read(entityRepoProvider).addPayment(
              customer: widget.customer,
              partyId: widget.partyId,
              partyName: widget.partyName,
              amount: parseNum(_amount.text)!,
              method: _method,
              date: _date,
              notes: _notes.text.trim(),
              reference: _ref.text.trim(),
              bankAccount: _method == 'transfer' ? banks.where((b) => b.id == _bank).firstOrNull : null,
            ),
        children: [
          appField(_amount, 'المبلغ', number: true),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              initialValue: _method,
              decoration: const InputDecoration(labelText: 'طريقة الدفع'),
              items: [for (final m in _methods) DropdownMenuItem(value: m.$1, child: Text(m.$2))],
              onChanged: (v) => setState(() => _method = v ?? _method),
            ),
          ),
          if (_method == 'transfer' && banks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String>(
                initialValue: _bank,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'الحساب البنكي', prefixIcon: Icon(Icons.account_balance_rounded)),
                items: [for (final b in banks) DropdownMenuItem(value: b.id, child: Text('${b.s('name')} - ${b.s('bank')}'))],
                onChanged: (v) => setState(() => _bank = v),
                validator: (v) => v == null ? 'اختر الحساب البنكي' : null,
              ),
            ),
          if (_method != 'cash') appField(_ref, _method == 'cheque' ? 'رقم الشيك' : 'رقم التحويل / المرجع', required: false),
          DateField(label: 'التاريخ', onChanged: (d) => _date = d),
          appField(_notes, _method == 'cheque' ? 'البنك وتاريخ الاستحقاق' : 'ملاحظات', required: false),
          Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                  switch (_method) {
                    'cash' => 'الدفع النقدي يُسجّل تلقائياً في الخزينة.',
                    'transfer' => banks.isEmpty
                        ? 'أضف حساباً بنكياً من (البنوك) ليُسجَّل التحويل في رصيده.'
                        : 'يُسجَّل التحويل في حركات الحساب البنكي ويظهر في التسوية.',
                    _ => 'سجّل الشيك من (الشيكات) ليتم تحصيله لاحقاً في الخزينة أو البنك.',
                  },
                  style: TextStyle(fontSize: 12, color: AppColors.muted))),
        ],
      );
  }
}

// ---------------- Supplier ----------------
class SupplierDetailPage extends ConsumerWidget {
  const SupplierDetailPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(docProvider(('suppliers', id))).valueOrNull;
    final buys = ref.watch(docsWhereProvider(('purchases', 'supplierId', id))).valueOrNull ?? const <Doc>[];
    final pays = ref.watch(docsWhereProvider(('supplierPayments', 'supplierId', id))).valueOrNull ?? const <Doc>[];
    if (s == null) return const NavyScaffold(title: 'المورد', child: Center(child: CircularProgressIndicator()));
    final rows = [
      for (final b in buys)
        LedgerRow(b.d('date') ?? DateTime.now(),
            '${b.s('materialName')} - ${money(b.n('qty'))} ${b.s('unit')} × ${money(b.n('unitPrice'))}${b.n('vat') > 0 ? ' + ض.ق.م ${money(b.n('vat'))}' : ''}',
            b.n('total'), 0, source: ('purchases', b)),
      for (final p in pays)
        LedgerRow(p.d('date') ?? DateTime.now(), 'سداد ${_methodAr(p.s('method'))}', 0, p.n('amount'), source: ('supplierPayments', p)),
    ];
    final total = rows.fold<double>(0, (a, r) => a + r.debit);
    final paid = rows.fold<double>(0, (a, r) => a + r.credit);
    final opening = s.n('openingBalance');
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';
    return NavyScaffold(
      title: s.s('name'),
      actions: [ExportButton(category: 'كشوف حساب', table: () => ledgerTable('كشف حساب المورد ${s.s('name')}', opening, rows, company: company))],
      bottom: Row(children: [
        Expanded(
            child: PFilledButton(
                onPressed: () => showSheet(context, PurchaseSheet(supplier: s)), child: const Text('+ توريد'))),
        const SizedBox(width: 10),
        Expanded(
            child: POutlinedButton(
                onPressed: () => showSheet(context, _PaymentSheet(customer: false, partyId: id, partyName: s.s('name'))),
                child: const Text('+ سداد'))),
      ]),
      child: Column(children: [
        Row(children: [
          _Sum('إجمالي التوريدات', money(total), AppColors.navy),
          const SizedBox(width: 10),
          _Sum('المسدد', money(paid), AppColors.success),
          const SizedBox(width: 10),
          _Sum('المتبقي له', money(opening + total - paid), AppColors.danger),
        ]),
        SectionTitle('كشف الحساب', trailing: Text('⋮ للتعديل أو الحذف (بعد الاعتماد)', style: TextStyle(fontSize: 11, color: AppColors.muted))),
        _Ledger(opening, rows),
      ]),
    );
  }
}

/// Supply (purchase) receipt: weighbridge weights, delivery-ticket photo, adds to the stock balance.
/// Opened from a supplier's page (supplier fixed) or from the warehouse (supplier chosen here).
class PurchaseSheet extends ConsumerStatefulWidget {
  const PurchaseSheet({super.key, this.supplier});
  final Doc? supplier;
  @override
  ConsumerState<PurchaseSheet> createState() => PurchaseSheetState();
}

class PurchaseSheetState extends ConsumerState<PurchaseSheet> {
  final _qty = TextEditingController();
  final _price = TextEditingController();
  final _invNo = TextEditingController();
  final _deliveryNo = TextEditingController();
  final _truck = TextEditingController();
  final _tare = TextEditingController();
  final _gross = TextEditingController();
  final _notes = TextEditingController();
  String? _mat;
  String? _sup;
  double _vat = 14;
  bool _scale = true; // weighed on the weighbridge
  DateTime _date = DateTime.now();
  Uint8List? _photo;

  @override
  void dispose() {
    for (final c in [_qty, _price, _invNo, _deliveryNo, _truck, _tare, _gross, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _netKg => (parseNum(_gross.text) ?? 0) - (parseNum(_tare.text) ?? 0);

  /// Net weight converted to the material's unit (ton / kg); other units are typed by hand.
  void _syncQty(Doc? m) {
    if (!_scale || m == null || _netKg <= 0) return;
    final unit = m.s('unit');
    if (unit == 'طن') _qty.text = (_netKg / 1000).toStringAsFixed(3);
    if (unit == 'كجم') _qty.text = _netKg.toStringAsFixed(0);
  }

  Future<void> _save(List<Doc> mats, List<Doc> sups) async {
    if (_scale && _netKg <= 0) throw 'الوزن المحمّل لازم يكون أكبر من الوزن الفارغ';
    final supplier = widget.supplier ?? sups.firstWhere((x) => x.id == _sup);
    final repo = ref.read(entityRepoProvider);
    final id = await repo.addPurchase(
      supplier: supplier,
      material: mats.firstWhere((m) => m.id == _mat),
      qty: parseNum(_qty.text)!,
      unitPrice: parseNum(_price.text)!,
      date: _date,
      vatRate: _vat,
      supplierInvoiceNo: _invNo.text.trim(),
      extra: {
        'deliveryNo': _deliveryNo.text.trim(),
        'truckNo': _truck.text.trim(),
        'notes': _notes.text.trim(),
        if (_scale) 'tareKg': parseNum(_tare.text) ?? 0,
        if (_scale) 'grossKg': parseNum(_gross.text) ?? 0,
        if (_scale) 'netKg': _netKg,
      },
    );
    if (_photo != null) await ref.read(attachmentsRepoProvider).add('purchases', id, _photo!, note: 'بون التوريد ${_deliveryNo.text.trim()}', kind: 'deliveryTicket');
  }

  @override
  Widget build(BuildContext context) {
    final mats = ref.watch(docsProvider('materials')).valueOrNull ?? const <Doc>[];
    final sups = widget.supplier == null ? (ref.watch(docsProvider('suppliers')).valueOrNull ?? const <Doc>[]) : const <Doc>[];
    final mat = mats.where((m) => m.id == _mat).firstOrNull;
    final net = (parseNum(_qty.text) ?? 0) * (parseNum(_price.text) ?? 0);
    final total = net * (1 + _vat / 100);
    Widget num(TextEditingController c, String label) => Expanded(
          child: TextFormField(
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: label, isDense: true),
            onChanged: (_) => setState(() => _syncQty(mat)),
            validator: (v) => _scale && (parseNum(v ?? '') ?? 0) <= 0 ? 'مطلوب' : null,
          ),
        );
    return SheetForm(
      title: widget.supplier == null ? 'توريد خامة للمخزن' : 'توريد من ${widget.supplier!.s('name')}',
      onSave: () => _save(mats, sups),
      children: [
        if (widget.supplier == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              initialValue: _sup,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'المورد'),
              items: [for (final x in sups) DropdownMenuItem(value: x.id, child: Text(x.s('name')))],
              onChanged: (v) => setState(() => _sup = v),
              validator: (v) => v == null ? 'اختر المورد (أضفه من شاشة الموردين أولاً)' : null,
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _mat,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'نوع الخامة (من المخزن)'),
            items: [for (final m in mats) DropdownMenuItem(value: m.id, child: Text('${m.s('name')} (${m.s('unit')})'))],
            onChanged: (v) => setState(() {
              _mat = v;
              _syncQty(mats.where((m) => m.id == v).firstOrNull);
            }),
            validator: (v) => v == null ? 'أضف الخامة من المخازن أولاً ثم اخترها' : null,
          ),
        ),
        Row(children: [
          Expanded(child: appField(_deliveryNo, 'رقم بون التوريد', required: false)),
          const SizedBox(width: 10),
          Expanded(child: appField(_truck, 'رقم السيارة', required: false)),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _scale,
          onChanged: (v) => setState(() => _scale = v),
          title: const Text('وزن بالميزان'),
          subtitle: Text('الصافي = الوزن المحمّل − الوزن الفارغ', style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ),
        if (_scale) ...[
          Row(children: [num(_tare, 'الوزن فارغ (كجم)'), const SizedBox(width: 10), num(_gross, 'الوزن محمّل (كجم)')]),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text('صافي النقلة: ${money(_netKg)} كجم${mat?.s('unit') == 'طن' ? ' = ${(_netKg / 1000).toStringAsFixed(3)} طن' : ''}',
                style: TextStyle(fontWeight: FontWeight.w800, color: _netKg > 0 ? AppColors.success : AppColors.danger)),
          ),
        ],
        Focus(onFocusChange: (_) => setState(() {}), child: appField(_qty, 'الكمية ${mat == null ? '' : '(${mat.s('unit')})'}', number: true)),
        Focus(onFocusChange: (_) => setState(() {}), child: appField(_price, 'سعر الوحدة', number: true)),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SegmentedButton<double>(
            segments: const [ButtonSegment(value: 14, label: Text('ض.ق.م 14%')), ButtonSegment(value: 0, label: Text('بدون ضريبة'))],
            selected: {_vat},
            onSelectionChanged: (v) => setState(() => _vat = v.first),
          ),
        ),
        appField(_invNo, 'رقم فاتورة المورد (للإقرار الضريبي)', required: false),
        DateField(label: 'التاريخ', onChanged: (d) => _date = d),
        appField(_notes, 'ملاحظات', required: false),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(children: [
            if (_photo != null)
              ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(_photo!, width: 64, height: 64, fit: BoxFit.cover)),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final b = await pickPhoto(context);
                  if (b != null) setState(() => _photo = b);
                },
                icon: const Icon(Icons.add_a_photo_rounded),
                label: Text(_photo == null ? 'صورة بون التوريد' : 'تغيير الصورة'),
              ),
            ),
          ]),
        ),
        Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text('الإجمالي شامل الضريبة: ${money(total)} ج.م - الكمية تُضاف لرصيد المخزن',
                style: const TextStyle(fontWeight: FontWeight.w700))),
      ],
    );
  }
}

// ---------------- Treasury ----------------
class TreasuryPage extends ConsumerStatefulWidget {
  const TreasuryPage({super.key});
  @override
  ConsumerState<TreasuryPage> createState() => _TreasuryPageState();
}

class _TreasuryPageState extends ConsumerState<TreasuryPage> {
  DateTime _day = DateTime.now();
  int _period = 0; // 0 day, 1 week (Saturday to Friday), 2 month

  /// First day and the day after the last day of the selected period.
  (DateTime, DateTime) get _range {
    final d = DateTime(_day.year, _day.month, _day.day);
    switch (_period) {
      case 1:
        final start = d.subtract(Duration(days: (d.weekday - DateTime.saturday) % 7));
        return (start, start.add(const Duration(days: 7)));
      case 2:
        return (DateTime(d.year, d.month), DateTime(d.year, d.month + 1));
      default:
        return (d, d.add(const Duration(days: 1)));
    }
  }

  String get _periodLabel {
    final (a, b) = _range;
    return switch (_period) {
      1 => 'من ${dateStr(a)} إلى ${dateStr(b.subtract(const Duration(days: 1)))}',
      2 => 'شهر ${a.month}/${a.year}',
      _ => dateStr(a),
    };
  }

  void _shift(int dir) => setState(() {
        _day = switch (_period) {
          1 => _day.add(Duration(days: 7 * dir)),
          2 => DateTime(_day.year, _day.month + dir, 1),
          _ => _day.add(Duration(days: dir)),
        };
      });

  @override
  Widget build(BuildContext context) {
    final (from, to) = _range;
    // only the chosen period, plus the movements after it (to rebuild "balance after each movement");
    // for the current day / week / month that second list is empty
    final today = ref.watch(rangeDocsProvider(('treasury', from.millisecondsSinceEpoch, to.millisecondsSinceEpoch))).valueOrNull ?? const <Doc>[];
    final later = ref.watch(rangeDocsProvider(('treasury', to.millisecondsSinceEpoch, DateTime(2100).millisecondsSinceEpoch))).valueOrNull ?? const <Doc>[];
    final branch = ref.watch(selectedBranchProvider);
    final bal = ref.watch(docProvider(('meta', 'treasury'))).valueOrNull?.n('balance') ?? 0;
    double net(Doc e) => e.s('type') == 'in' ? e.n('amount') : -e.n('amount');
    // "remaining" after each entry, derived from the current balance (newest first)
    final after = <String, double>{};
    var run = bal - later.fold<double>(0, (a, e) => a + net(e));
    final far = DateTime(2000);
    for (final e in [...today]..sort((a, b) => (b.d('date') ?? far).compareTo(a.d('date') ?? far))) {
      after[e.id] = run;
      run -= net(e);
    }
    final word = const ['اليوم', 'الأسبوع', 'الشهر'][_period];
    final inn = today.where((e) => e.s('type') == 'in').fold<double>(0, (a, e) => a + e.n('amount'));
    final out = today.where((e) => e.s('type') == 'out').fold<double>(0, (a, e) => a + e.n('amount'));
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';
    // fallback for entries made before the creator's name was stored on them
    final names = {for (final m in ref.watch(docsProvider('members')).valueOrNull ?? const <Doc>[]) m.id: m.s('name').isNotEmpty ? m.s('name') : m.s('email')};
    ExportTable table() => ExportTable(
          title: 'حركة الخزينة - $_periodLabel',
          company: company,
          subtitle: branch == null ? 'كل الفروع' : 'فرع ${branch.name}',
          columns: const [
            ExportColumn('التاريخ'), ExportColumn('البيان'), ExportColumn('الطرف'), ExportColumn('وارد', numeric: true),
            ExportColumn('منصرف', numeric: true), ExportColumn('الرصيد بعد الحركة', numeric: true), ExportColumn('ملاحظات'),
          ],
          rows: [
            for (final e in today)
              [e.d('date'), e.s('statement'), e.s('person'), e.s('type') == 'in' ? e.n('amount') : null, e.s('type') == 'out' ? e.n('amount') : null, after[e.id], e.s('notes')],
          ],
          totals: ['', 'الإجمالي', '', inn, out, null, ''],
        );
    return NavyScaffold(
      title: 'الخزينة اليومية',
      scroll: false,
      actions: [
        IconButton(tooltip: 'استيراد من Excel', icon: const Icon(Icons.upload_file_rounded), onPressed: () => context.push('/import/treasury')),
        ExportButton(category: 'الخزينة', table: table),
      ],
      bottom: PFilledButton(onPressed: () => showSheet(context, const _TreasurySheet()), child: const Text('+ حركة جديدة')),
      child: ListView(children: [
        Panel(
          accent: AppColors.gold,
          child: Column(children: [
            Text(branch == null ? 'رصيد الخزينة الحالي' : 'صافي حركة خزينة فرع ${branch.name}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('${money(bal)} ج.م', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.blue)),
          ]),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_right)),
          TextButton(
            onPressed: () async {
              final p = await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(2020), lastDate: DateTime(2100));
              if (p != null) setState(() => _day = p);
            },
            child: Text(_periodLabel, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ),
          IconButton(onPressed: () => _shift(1), icon: const Icon(Icons.chevron_left)),
        ]),
        Center(
          child: SegmentedButton<int>(
            segments: const [ButtonSegment(value: 0, label: Text('يومي')), ButtonSegment(value: 1, label: Text('أسبوعي')), ButtonSegment(value: 2, label: Text('شهري'))],
            selected: {_period},
            onSelectionChanged: (v) => setState(() => _period = v.first),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          _Sum('وارد $word', money(inn), AppColors.success),
          const SizedBox(width: 10),
          _Sum('منصرف $word', money(out), AppColors.danger),
          const SizedBox(width: 10),
          _Sum('صافي $word', money(inn - out), AppColors.navy),
        ]),
        if (today.isEmpty) EmptyState(icon: Icons.savings_outlined, text: 'لا توجد حركات في $word'),
        for (var i = 0; i < today.length; i++)
          Appear(
            index: i,
            child: Panel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              accent: today[i].s('type') == 'in' ? AppColors.success : AppColors.danger,
              child: _TreasuryRow(e: today[i], remaining: after[today[i].id] ?? 0, byName: names[today[i].s('createdBy')] ?? ''),
            ),
          ),
      ]),
    );
  }
}

class _TreasuryRow extends ConsumerWidget {
  const _TreasuryRow({required this.e, required this.remaining, required this.byName});
  final Doc e;
  final double remaining;
  final String byName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isIn = e.s('type') == 'in';
    final voided = e.data['voided'] == true;
    final by = e.s('createdByName').isNotEmpty ? e.s('createdByName') : byName;
    final edits = (e.data['editHistory'] as List?)?.length ?? 0;
    final strike = voided ? const TextStyle(decoration: TextDecoration.lineThrough) : const TextStyle();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        onLongPress: voided ? null : () => requestEdit(context, ref, 'treasury', e),
        title: Text(e.s('statement'), style: strike.copyWith(fontWeight: FontWeight.w800)),
        subtitle: Text([
          if (e.s('person').isNotEmpty) '${isIn ? 'الدافع' : 'المستلم'}: ${e.s('person')}',
          if (e.s('notes').isNotEmpty) e.s('notes'),
        ].join(' - ')),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${isIn ? '+' : '-'} ${money(e.n('amount'))}',
              style: strike.copyWith(fontWeight: FontWeight.w800, color: voided ? AppColors.muted : (isIn ? AppColors.success : AppColors.danger))),
          Text('الباقي ${money(remaining)}', style: TextStyle(fontSize: 11, color: AppColors.muted)),
        ]),
      ),
      Row(children: [
        Icon(Icons.person_outline, size: 14, color: AppColors.muted),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            [
              'بواسطة: ${by.isEmpty ? 'غير معروف' : by}',
              if (e.d('createdAt') != null) timeStr(e.d('createdAt')!),
              if (edits > 0) 'معدلة $edits مرة',
              if (voided) 'محذوفة',
            ].join(' • '),
            style: TextStyle(fontSize: 11, color: voided ? AppColors.danger : AppColors.muted),
          ),
        ),
        if (!voided) ...[
          IconButton(
            tooltip: 'تعديل',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.edit_outlined, size: 18, color: AppColors.blue),
            onPressed: () => requestEdit(context, ref, 'treasury', e),
          ),
          IconButton(
            tooltip: 'حذف',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.danger),
            onPressed: () => requestVoid(context, ref, 'treasury', e),
          ),
        ],
      ]),
    ]);
  }
}

class _TreasurySheet extends ConsumerStatefulWidget {
  const _TreasurySheet();
  @override
  ConsumerState<_TreasurySheet> createState() => _TreasurySheetState();
}

class _TreasurySheetState extends ConsumerState<_TreasurySheet> {
  final _statement = TextEditingController();
  final _amount = TextEditingController();
  final _person = TextEditingController();
  final _notes = TextEditingController();
  bool _in = false;
  String _account = '';
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    for (final c in [_statement, _amount, _person, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetForm(
        title: 'حركة خزينة',
        onSave: () => ref.read(entityRepoProvider).addTreasury(
              isIn: _in,
              statement: _statement.text.trim(),
              amount: parseNum(_amount.text)!,
              person: _person.text.trim(),
              notes: _notes.text.trim(),
              account: _account,
              date: _date,
            ),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('منصرف')),
                ButtonSegment(value: true, label: Text('وارد')),
              ],
              selected: {_in},
              onSelectionChanged: (s) => setState(() {
                _in = s.first;
                _account = '';
              }),
            ),
          ),
          appField(_statement, 'البيان (نوع الحركة)'),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              key: ValueKey(_in),
              initialValue: _account,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'الحساب المقابل (لليومية الأمريكية)', prefixIcon: Icon(Icons.account_tree_outlined)),
              items: [
                DropdownMenuItem(value: '', child: Text(_in ? 'إيرادات أخرى (تلقائي)' : 'مصروفات متنوعة (تلقائي)')),
                for (final c in _in ? kTreasuryInAccounts : kTreasuryOutAccounts)
                  DropdownMenuItem(value: c, child: Text('${accountOf(c).code} - ${accountOf(c).name}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _account = v ?? ''),
            ),
          ),
          appField(_amount, 'المبلغ', number: true),
          appField(_person, _in ? 'اسم الدافع' : 'اسم المستلم'),
          DateField(label: 'التاريخ', onChanged: (d) => _date = d),
          appField(_notes, 'ملاحظات', required: false),
        ],
      );
}
