import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/defs.dart';
import '../../core/data/entity_page.dart';
import '../../core/data/entity_repo.dart';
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
  LedgerRow(this.date, this.label, this.debit, this.credit);
  final DateTime date;
  final String label;
  final double debit, credit; // debit increases the balance, credit reduces it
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

class _Ledger extends StatelessWidget {
  const _Ledger(this.opening, this.rows);
  final double opening;
  final List<LedgerRow> rows;
  @override
  Widget build(BuildContext context) {
    final sorted = [...rows]..sort((a, b) => a.date.compareTo(b.date));
    var run = opening;
    final tiles = <Widget>[];
    for (final r in sorted) {
      run += r.debit - r.credit;
      tiles.add(Panel(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        child: ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(r.label, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(dateStr(r.date)),
          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(r.debit > 0 ? '+ ${money(r.debit)}' : '- ${money(r.credit)}',
                style: TextStyle(fontWeight: FontWeight.w800, color: r.debit > 0 ? AppColors.warning : AppColors.success)),
            Text('الرصيد ${money(run)}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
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
    if (c == null) return const NavyScaffold(title: 'العميل', child: Center(child: CircularProgressIndicator()));
    final rows = [
      for (final t in tickets)
        LedgerRow(t.d('createdAt') ?? DateTime.now(),
            'بون ${t.s('ticketNo')} - ${money(t.n('qty'))} م³ × ${money(t.n('unitPrice'))}', t.n('qty') * t.n('unitPrice'), 0),
      for (final p in pays)
        LedgerRow(p.d('date') ?? DateTime.now(),
            'دفعة ${_methodAr(p.s('method'))}${p.s('notes').isEmpty ? '' : ' - ${p.s('notes')}'}', 0, p.n('amount')),
    ];
    final sales = rows.fold<double>(0, (a, r) => a + r.debit);
    final paid = rows.fold<double>(0, (a, r) => a + r.credit);
    final opening = c.n('openingBalance');
    final qty = tickets.fold<double>(0, (a, t) => a + t.n('qty'));
    return NavyScaffold(
      title: c.s('name'),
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
        const SectionTitle('كشف الحساب'),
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
  String _method = 'cash';
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetForm(
        title: widget.customer ? 'دفعة من ${widget.partyName}' : 'سداد إلى ${widget.partyName}',
        onSave: () => ref.read(entityRepoProvider).addPayment(
              customer: widget.customer,
              partyId: widget.partyId,
              partyName: widget.partyName,
              amount: parseNum(_amount.text)!,
              method: _method,
              date: _date,
              notes: _notes.text.trim(),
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
          DateField(label: 'التاريخ', onChanged: (d) => _date = d),
          appField(_notes, _method == 'cheque' ? 'رقم الشيك وتاريخ الاستحقاق' : 'ملاحظات', required: false),
          if (_method == 'cash')
            const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text('الدفع النقدي يُسجّل تلقائياً في الخزينة اليومية.',
                    style: TextStyle(fontSize: 12, color: Colors.black54))),
        ],
      );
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
            '${b.s('materialName')} - ${money(b.n('qty'))} ${b.s('unit')} × ${money(b.n('unitPrice'))}', b.n('total'), 0),
      for (final p in pays)
        LedgerRow(p.d('date') ?? DateTime.now(), 'سداد ${_methodAr(p.s('method'))}', 0, p.n('amount')),
    ];
    final total = rows.fold<double>(0, (a, r) => a + r.debit);
    final paid = rows.fold<double>(0, (a, r) => a + r.credit);
    final opening = s.n('openingBalance');
    return NavyScaffold(
      title: s.s('name'),
      bottom: Row(children: [
        Expanded(
            child: PFilledButton(
                onPressed: () => showSheet(context, _PurchaseSheet(supplier: s)), child: const Text('+ توريد'))),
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
        const SectionTitle('كشف الحساب'),
        _Ledger(opening, rows),
      ]),
    );
  }
}

class _PurchaseSheet extends ConsumerStatefulWidget {
  const _PurchaseSheet({required this.supplier});
  final Doc supplier;
  @override
  ConsumerState<_PurchaseSheet> createState() => _PurchaseSheetState();
}

class _PurchaseSheetState extends ConsumerState<_PurchaseSheet> {
  final _qty = TextEditingController();
  final _price = TextEditingController();
  String? _mat;
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _qty.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mats = ref.watch(docsProvider('materials')).valueOrNull ?? const <Doc>[];
    final total = (parseNum(_qty.text) ?? 0) * (parseNum(_price.text) ?? 0);
    return SheetForm(
      title: 'توريد من ${widget.supplier.s('name')}',
      onSave: () => ref.read(entityRepoProvider).addPurchase(
            supplier: widget.supplier,
            material: mats.firstWhere((m) => m.id == _mat),
            qty: parseNum(_qty.text)!,
            unitPrice: parseNum(_price.text)!,
            date: _date,
          ),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _mat,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'نوع الخامة (من المخزن)'),
            items: [for (final m in mats) DropdownMenuItem(value: m.id, child: Text('${m.s('name')} (${m.s('unit')})'))],
            onChanged: (v) => setState(() => _mat = v),
            validator: (v) => v == null ? 'أضف الخامة من المخازن أولاً ثم اخترها' : null,
          ),
        ),
        Focus(onFocusChange: (_) => setState(() {}), child: appField(_qty, 'الكمية', number: true)),
        Focus(onFocusChange: (_) => setState(() {}), child: appField(_price, 'سعر الوحدة', number: true)),
        DateField(label: 'التاريخ', onChanged: (d) => _date = d),
        Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text('الإجمالي: ${money(total)} ج.م - يُضاف تلقائياً لرصيد المخزن',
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

  @override
  Widget build(BuildContext context) {
    final bal = ref.watch(docProvider(('meta', 'treasury'))).valueOrNull?.n('balance') ?? 0;
    final all = ref.watch(docsProvider('treasury')).valueOrNull ?? const <Doc>[];
    // "remaining" after each entry, derived from the current balance (newest first)
    final after = <String, double>{};
    var run = bal;
    for (final e in all) {
      after[e.id] = run;
      run += e.s('type') == 'in' ? -e.n('amount') : e.n('amount');
    }
    final today = all.where((e) => dayKey(e.d('date') ?? DateTime(2000)) == dayKey(_day)).toList();
    final inn = today.where((e) => e.s('type') == 'in').fold<double>(0, (a, e) => a + e.n('amount'));
    final out = today.where((e) => e.s('type') == 'out').fold<double>(0, (a, e) => a + e.n('amount'));
    return NavyScaffold(
      title: 'الخزينة اليومية',
      scroll: false,
      bottom: PFilledButton(onPressed: () => showSheet(context, const _TreasurySheet()), child: const Text('+ حركة جديدة')),
      child: ListView(children: [
        Panel(
          accent: AppColors.gold,
          child: Column(children: [
            const Text('رصيد الخزينة الحالي', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('${money(bal)} ج.م', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.navy)),
          ]),
        ),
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
        Row(children: [
          _Sum('وارد اليوم', money(inn), AppColors.success),
          const SizedBox(width: 10),
          _Sum('منصرف اليوم', money(out), AppColors.danger),
          const SizedBox(width: 10),
          _Sum('صافي اليوم', money(inn - out), AppColors.navy),
        ]),
        if (today.isEmpty) const EmptyState(icon: Icons.savings_outlined, text: 'لا توجد حركات في هذا اليوم'),
        for (var i = 0; i < today.length; i++)
          Appear(
            index: i,
            child: Panel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              accent: today[i].s('type') == 'in' ? AppColors.success : AppColors.danger,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(today[i].s('statement'), style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text([
                  if (today[i].s('person').isNotEmpty) '${today[i].s('type') == 'in' ? 'الدافع' : 'المستلم'}: ${today[i].s('person')}',
                  if (today[i].s('notes').isNotEmpty) today[i].s('notes'),
                ].join(' - ')),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${today[i].s('type') == 'in' ? '+' : '-'} ${money(today[i].n('amount'))}',
                      style: TextStyle(fontWeight: FontWeight.w800, color: today[i].s('type') == 'in' ? AppColors.success : AppColors.danger)),
                  Text('الباقي ${money(after[today[i].id] ?? 0)}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                ]),
              ),
            ),
          ),
      ]),
    );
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
              onSelectionChanged: (s) => setState(() => _in = s.first),
            ),
          ),
          appField(_statement, 'البيان (نوع الحركة)'),
          appField(_amount, 'المبلغ', number: true),
          appField(_person, _in ? 'اسم الدافع' : 'اسم المستلم'),
          DateField(label: 'التاريخ', onChanged: (d) => _date = d),
          appField(_notes, 'ملاحظات', required: false),
        ],
      );
}
