import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/entity_repo.dart';
import '../../core/data/write_util.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import 'domain/exchange.dart';

/// Concrete exchanged with other plants: what they took from us, what we took from them, and the balance.
const _moves = 'concreteExchange';
const _partners = 'partnerStations';

final _movesProvider = Provider<List<XMove>>((ref) => [
      for (final d in ref.watch(docsProvider(_moves)).valueOrNull ?? const <Doc>[]) XMove(d.id, d.data),
    ]);

String _m3(double v) => '${money(v)} م³';

// ======================================================================= main page

class ExchangePage extends ConsumerStatefulWidget {
  const ExchangePage({super.key});
  @override
  ConsumerState<ExchangePage> createState() => _ExchangePageState();
}

class _ExchangePageState extends ConsumerState<ExchangePage> {
  int _filter = 0; // 0 all, 1 out, 2 in

  @override
  Widget build(BuildContext context) {
    final partners = ref.watch(docsProvider(_partners)).valueOrNull ?? const <Doc>[];
    final moves = ref.watch(_movesProvider);
    final balances = exchangeBalances(moves, {for (final p in partners) p.id: numOf(p.data['openingBalance'])});
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month);
    final live = moves.where((m) => !m.voided);
    final monthOut = live.where((m) => m.isOut && !m.date.isBefore(monthStart)).fold<double>(0, (a, m) => a + m.qty);
    final monthIn = live.where((m) => !m.isOut && !m.date.isBefore(monthStart)).fold<double>(0, (a, m) => a + m.qty);
    final list = moves.where((m) => _filter == 0 || (_filter == 1 ? m.isOut : !m.isOut)).toList()..sort((a, b) => b.date.compareTo(a.date));

    return NavyScaffold(
      title: 'تبادل الخرسانة مع المحطات',
      actions: [
        IconButton(
          tooltip: 'إضافة محطة',
          icon: const Icon(Icons.add_business_rounded),
          onPressed: () => showSheet(context, const PartnerSheet()),
        ),
        ExportButton(category: 'تبادل الخرسانة', table: () => _exportAll(partners, balances, moves)),
      ],
      fab: FloatingActionButton.extended(
        onPressed: partners.isEmpty ? () => showSheet(context, const PartnerSheet()) : () => showSheet(context, const MoveSheet()),
        icon: Icon(partners.isEmpty ? Icons.add_business_rounded : Icons.swap_horiz_rounded),
        label: Text(partners.isEmpty ? 'أضف أول محطة' : 'حركة جديدة'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: SizedBox(height: 104, child: KpiTile('سلّمنا للمحطات (الشهر)', money(monthOut), 'م³', Icons.north_east_rounded, AppColors.success, AppColors.success))),
          const SizedBox(width: 10),
          Expanded(child: SizedBox(height: 104, child: KpiTile('استلمنا من المحطات (الشهر)', money(monthIn), 'م³', Icons.south_west_rounded, AppColors.danger, AppColors.danger))),
        ]),
        const SizedBox(height: 6),
        const SectionTitle('أرصدة المحطات'),
        if (partners.isEmpty)
          const EmptyState(icon: Icons.factory_outlined, text: 'أضف المحطات اللي بتتبادل معاها خرسانة من زرار "إضافة محطة" فوق'),
        for (final p in partners) _PartnerCard(p, balances[p.id] ?? 0),
        SectionTitle('الحركات', trailing: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [ButtonSegment(value: 0, label: Text('الكل')), ButtonSegment(value: 1, label: Text('سلّمنا')), ButtonSegment(value: 2, label: Text('استلمنا'))],
          selected: {_filter},
          onSelectionChanged: (v) => setState(() => _filter = v.first),
        )),
        if (list.isEmpty) const EmptyState(icon: Icons.swap_horiz_rounded, text: 'لا توجد حركات بعد'),
        for (final m in list.take(300)) MoveTile(m, showPartner: true),
        const SizedBox(height: 80),
      ]),
    );
  }

  ExportTable _exportAll(List<Doc> partners, Map<String, double> balances, List<XMove> moves) {
    final live = moves.where((m) => !m.voided);
    return ExportTable(
      title: 'أرصدة تبادل الخرسانة مع المحطات',
      columns: const [ExportColumn('المحطة'), ExportColumn('سلّمنا لهم م³', numeric: true), ExportColumn('استلمنا منهم م³', numeric: true), ExportColumn('الرصيد م³', numeric: true), ExportColumn('الحالة')],
      rows: [
        for (final p in partners)
          [
            p.s('name'),
            live.where((m) => m.partnerId == p.id && m.isOut).fold<double>(0, (a, m) => a + m.qty),
            live.where((m) => m.partnerId == p.id && !m.isOut).fold<double>(0, (a, m) => a + m.qty),
            (balances[p.id] ?? 0).abs(),
            balanceWords(balances[p.id] ?? 0),
          ],
      ],
    );
  }
}

class _PartnerCard extends StatelessWidget {
  const _PartnerCard(this.p, this.balance);
  final Doc p;
  final double balance;
  @override
  Widget build(BuildContext context) {
    final color = balance.abs() < 0.005 ? AppColors.muted : (balance > 0 ? AppColors.success : AppColors.danger);
    return Panel(
      accent: color,
      padding: EdgeInsets.zero,
      child: ListTile(
        onTap: () => context.push('/exchange/${p.id}'),
        leading: const Icon(Icons.factory_rounded),
        title: Text(p.s('name'), style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(p.s('phone').isEmpty ? 'اضغط لكشف الحساب' : p.s('phone')),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(_m3(balance.abs()), style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 15)),
          Text(balanceWords(balance), style: TextStyle(fontSize: 11, color: color)),
        ]),
      ),
    );
  }
}

/// One movement row with edit / cancel.
class MoveTile extends ConsumerWidget {
  const MoveTile(this.m, {super.key, this.showPartner = false, this.balance});
  final XMove m;
  final bool showPartner;
  final double? balance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = m.data;
    String s(String k) => '${d[k] ?? ''}';
    final color = m.isOut ? AppColors.success : AppColors.danger;
    final dead = m.voided;
    final style = TextStyle(decoration: dead ? TextDecoration.lineThrough : null, color: dead ? AppColors.faint : null);
    final details = [
      if (s('grade').isNotEmpty) 'خلطة ${s('grade')}',
      if (s('driverName').isNotEmpty) 'السائق: ${s('driverName')}',
      if (s('truckNo').isNotEmpty) 'العربية: ${s('truckNo')}${d['partnerTruck'] == true ? ' (من المحطة الأخرى)' : ''}',
      if (s('customerName').isNotEmpty) 'العميل/الموقع: ${s('customerName')}',
      if (s('ticketNo').isNotEmpty) 'بون ${s('ticketNo')}',
    ].join(' • ');
    return Panel(
      accent: dead ? AppColors.faint : color,
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      child: Row(children: [
        Icon(m.isOut ? Icons.north_east_rounded : Icons.south_west_rounded, color: dead ? AppColors.faint : color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${m.isOut ? 'سلّمنا' : 'استلمنا'} ${_m3(m.qty)}${showPartner ? ' ${m.isOut ? 'لـ' : 'من'} ${s('partnerName')}' : ''}${dead ? ' (ملغاة)' : ''}',
                style: style.copyWith(fontWeight: FontWeight.w800)),
            if (details.isNotEmpty) Text(details, style: style.copyWith(fontSize: 12)),
            Text(
              '${dateStr(m.date)}${m.unitPrice > 0 ? ' • ${money(m.value)} ج.م' : ''}${s('createdByName').isEmpty ? '' : ' • بواسطة ${s('createdByName')}'}'
              '${s('updatedByName').isEmpty ? '' : ' • عدّل ${s('updatedByName')}'}',
              style: TextStyle(fontSize: 11, color: AppColors.muted),
            ),
            if (s('notes').isNotEmpty) Text(s('notes'), style: TextStyle(fontSize: 11, color: AppColors.muted)),
          ]),
        ),
        if (balance != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('الرصيد', style: TextStyle(fontSize: 10, color: AppColors.muted)),
              Text(money(balance!.abs()), style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(balanceWords(balance!), style: TextStyle(fontSize: 10, color: AppColors.muted)),
            ]),
          ),
        if (!dead)
          PopupMenuButton<int>(
            onSelected: (v) async {
              if (v == 0) {
                showSheet(context, MoveSheet(existing: m));
              } else {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('إلغاء الحركة'),
                    content: const Text('الحركة هتفضل ظاهرة ومشطوبة ومش هتدخل في الرصيد. متأكد؟'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('رجوع')),
                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('إلغاء الحركة')),
                    ],
                  ),
                );
                if (ok == true) {
                  final repo = ref.read(entityRepoProvider);
                  await softWait(repo.col(_moves).doc(m.id).update({
                    'voided': true,
                    'voidedAt': FieldValue.serverTimestamp(),
                    'voidedBy': repo.uid,
                    'voidedByName': repo.userName,
                  }));
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 0, child: Text('تعديل (السائق، الكمية...)')),
              PopupMenuItem(value: 1, child: Text('إلغاء الحركة')),
            ],
          ),
      ]),
    );
  }
}

// ======================================================================= statement

class ExchangeStatementPage extends ConsumerStatefulWidget {
  const ExchangeStatementPage(this.partnerId, {super.key});
  final String partnerId;
  @override
  ConsumerState<ExchangeStatementPage> createState() => _ExchangeStatementPageState();
}

class _ExchangeStatementPageState extends ConsumerState<ExchangeStatementPage> {
  int _period = 2; // 0 month, 1 year, 2 all
  DateTime _day = DateTime.now();

  (DateTime?, DateTime?) get _range => switch (_period) {
        0 => (DateTime(_day.year, _day.month), DateTime(_day.year, _day.month + 1)),
        1 => (DateTime(_day.year), DateTime(_day.year + 1)),
        _ => (null, null),
      };
  String get _label => switch (_period) { 0 => 'شهر ${_day.month}/${_day.year}', 1 => 'سنة ${_day.year}', _ => 'من البداية' };

  @override
  Widget build(BuildContext context) {
    final partner = (ref.watch(docsProvider(_partners)).valueOrNull ?? const <Doc>[]).where((p) => p.id == widget.partnerId).firstOrNull;
    final moves = ref.watch(_movesProvider);
    final (from, to) = _range;
    final st = exchangeStatement(moves, widget.partnerId, opening: numOf(partner?.data['openingBalance']), from: from, to: to);
    final voided = moves.where((m) => m.partnerId == widget.partnerId && m.voided).toList();
    final name = partner?.s('name') ?? '';
    return NavyScaffold(
      title: 'كشف حساب $name',
      actions: [
        if (partner != null)
          IconButton(tooltip: 'تعديل بيانات المحطة', icon: const Icon(Icons.edit_outlined), onPressed: () => showSheet(context, PartnerSheet(existing: partner))),
        ExportButton(category: 'تبادل الخرسانة', table: () => _export(name, st)),
      ],
      fab: partner == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showSheet(context, MoveSheet(partnerId: widget.partnerId)),
              icon: const Icon(Icons.swap_horiz_rounded),
              label: const Text('حركة جديدة'),
            ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (_period != 2) IconButton(onPressed: () => setState(() => _day = _period == 0 ? DateTime(_day.year, _day.month - 1) : DateTime(_day.year - 1)), icon: const Icon(Icons.chevron_right)),
          Expanded(child: Text(_label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800))),
          if (_period != 2) IconButton(onPressed: () => setState(() => _day = _period == 0 ? DateTime(_day.year, _day.month + 1) : DateTime(_day.year + 1)), icon: const Icon(Icons.chevron_left)),
        ]),
        Center(
          child: SegmentedButton<int>(
            segments: const [ButtonSegment(value: 0, label: Text('شهري')), ButtonSegment(value: 1, label: Text('سنوي')), ButtonSegment(value: 2, label: Text('الكل'))],
            selected: {_period},
            onSelectionChanged: (v) => setState(() => _period = v.first),
          ),
        ),
        const SizedBox(height: 10),
        Panel(
          accent: st.closing.abs() < 0.005 ? AppColors.muted : (st.closing > 0 ? AppColors.success : AppColors.danger),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _kv('رصيد أول المدة', '${_m3(st.opening.abs())} ${balanceWords(st.opening)}'),
            _kv('سلّمنا لهم', _m3(st.out) + (st.outValue > 0 ? '  (${money(st.outValue)} ج.م)' : '')),
            _kv('استلمنا منهم', _m3(st.inn) + (st.inValue > 0 ? '  (${money(st.inValue)} ج.م)' : '')),
            const Divider(),
            _kv('الرصيد', '${_m3(st.closing.abs())} ${balanceWords(st.closing)}', bold: true),
          ]),
        ),
        if (st.rows.isEmpty) const EmptyState(icon: Icons.receipt_long_outlined, text: 'لا توجد حركات في هذه الفترة'),
        for (final r in st.rows.reversed) MoveTile(r.move, balance: r.balance),
        if (voided.isNotEmpty) ...[
          const SectionTitle('حركات ملغاة'),
          for (final m in voided) MoveTile(m),
        ],
        const SizedBox(height: 80),
      ]),
    );
  }

  Widget _kv(String k, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(k, style: TextStyle(color: AppColors.muted))),
          Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w900 : FontWeight.w700, fontSize: bold ? 16 : 14)),
        ]),
      );

  ExportTable _export(String name, XStatement st) => ExportTable(
        title: 'كشف تبادل الخرسانة - $name - $_label',
        subtitle: 'رصيد أول المدة: ${money(st.opening.abs())} م³ ${balanceWords(st.opening)}',
        columns: const [
          ExportColumn('التاريخ'),
          ExportColumn('الحركة'),
          ExportColumn('الكمية م³', numeric: true),
          ExportColumn('الخلطة'),
          ExportColumn('السائق'),
          ExportColumn('العربية'),
          ExportColumn('العميل / الموقع'),
          ExportColumn('رقم البون'),
          ExportColumn('القيمة', numeric: true),
          ExportColumn('الرصيد م³', numeric: true),
          ExportColumn('الحالة'),
        ],
        rows: [
          for (final r in st.rows)
            [
              r.move.date,
              r.move.isOut ? 'سلّمنا' : 'استلمنا',
              r.move.qty,
              '${r.move.data['grade'] ?? ''}',
              '${r.move.data['driverName'] ?? ''}',
              '${r.move.data['truckNo'] ?? ''}',
              '${r.move.data['customerName'] ?? ''}',
              '${r.move.data['ticketNo'] ?? ''}',
              r.move.value == 0 ? null : r.move.value,
              r.balance.abs(),
              balanceWords(r.balance),
            ],
        ],
        totals: ['', 'سلّمنا ${money(st.out)} / استلمنا ${money(st.inn)}', null, '', '', '', '', '', st.outValue - st.inValue, st.closing.abs(), balanceWords(st.closing)],
      );
}

// ======================================================================= forms

class PartnerSheet extends ConsumerStatefulWidget {
  const PartnerSheet({super.key, this.existing});
  final Doc? existing;
  @override
  ConsumerState<PartnerSheet> createState() => _PartnerSheetState();
}

class _PartnerSheetState extends ConsumerState<PartnerSheet> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.s('name'));
  late final _phone = TextEditingController(text: widget.existing?.s('phone'));
  late final _contact = TextEditingController(text: widget.existing?.s('contact'));
  late final double _open = numOf(widget.existing?.data['openingBalance']);
  late final _openQty = TextEditingController(text: _open == 0 ? '' : money(_open.abs()));
  late bool _theyOwe = _open >= 0;
  bool _busy = false;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final q = parseNum(_openQty.text) ?? 0;
    final data = {
      'name': _name.text.trim(),
      'phone': _phone.text.trim(),
      'contact': _contact.text.trim(),
      'openingBalance': _theyOwe ? q : -q,
    };
    final repo = ref.read(entityRepoProvider);
    if (widget.existing == null) {
      await repo.add(_partners, data);
    } else {
      await softWait(repo.col(_partners).doc(widget.existing!.id).update({...data, 'updatedAt': FieldValue.serverTimestamp(), 'updatedBy': repo.uid}));
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.existing == null ? 'إضافة محطة' : 'تعديل بيانات المحطة', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'اسم المحطة'), validator: (v) => (v ?? '').trim().isEmpty ? 'مطلوب' : null),
          const SizedBox(height: 10),
          TextFormField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'الهاتف (اختياري)')),
          const SizedBox(height: 10),
          TextFormField(controller: _contact, decoration: const InputDecoration(labelText: 'اسم المسؤول (اختياري)')),
          const SizedBox(height: 14),
          const Text('رصيد افتتاحي بالمتر (لو فيه حساب قديم قبل البرنامج)', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          SegmentedButton<bool>(
            segments: const [ButtonSegment(value: true, label: Text('لنا عندهم')), ButtonSegment(value: false, label: Text('لهم عندنا'))],
            selected: {_theyOwe},
            onSelectionChanged: (v) => setState(() => _theyOwe = v.first),
          ),
          const SizedBox(height: 8),
          TextFormField(controller: _openQty, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الكمية م³ (اتركها فاضية لو مفيش)')),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('حفظ')),
        ]),
      );
}

class MoveSheet extends ConsumerStatefulWidget {
  const MoveSheet({super.key, this.existing, this.partnerId});
  final XMove? existing;
  final String? partnerId;
  @override
  ConsumerState<MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends ConsumerState<MoveSheet> {
  final _form = GlobalKey<FormState>();
  XRec get _d => widget.existing?.data ?? const {};
  String _s(String k) => '${_d[k] ?? ''}';

  late bool _out = widget.existing?.isOut ?? true;
  late String? _partner = widget.existing?.partnerId ?? widget.partnerId;
  late DateTime _date = widget.existing?.date ?? DateTime.now();
  late bool _partnerTruck = _d['partnerTruck'] == true;
  late final _qty = TextEditingController(text: widget.existing == null ? '' : money(widget.existing!.qty));
  late final _grade = TextEditingController(text: _s('grade'));
  late final _driver = TextEditingController(text: _s('driverName'));
  late final _truck = TextEditingController(text: _s('truckNo'));
  late final _customer = TextEditingController(text: _s('customerName'));
  late final _ticket = TextEditingController(text: _s('ticketNo'));
  late final _price = TextEditingController(text: numOf(_d['unitPrice']) == 0 ? '' : money(numOf(_d['unitPrice'])));
  late final _notes = TextEditingController(text: _s('notes'));
  final _gradeFocus = FocusNode(), _driverFocus = FocusNode(), _truckFocus = FocusNode();
  bool _busy = false;

  @override
  void dispose() {
    for (final f in [_gradeFocus, _driverFocus, _truckFocus]) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _save(List<Doc> partners) async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final repo = ref.read(entityRepoProvider);
    final data = <String, dynamic>{
      'direction': _out ? 'out' : 'in',
      'partnerId': _partner,
      'partnerName': partners.where((p) => p.id == _partner).map((p) => p.s('name')).firstOrNull ?? '',
      'date': Timestamp.fromDate(_date),
      'qty': parseNum(_qty.text) ?? 0,
      'grade': _grade.text.trim(),
      'driverName': _driver.text.trim(),
      'truckNo': _truck.text.trim(),
      'partnerTruck': _partnerTruck,
      'customerName': _customer.text.trim(),
      'ticketNo': _ticket.text.trim(),
      'unitPrice': parseNum(_price.text) ?? 0,
      'notes': _notes.text.trim(),
    };
    final old = widget.existing;
    if (old == null) {
      await repo.add(_moves, data);
    } else {
      // keep what changed, who changed it and when (shown in the audit log)
      final changes = <String, dynamic>{
        for (final e in data.entries)
          if (e.key != 'date' && '${old.data[e.key] ?? ''}' != '${e.value}') e.key: {'from': old.data[e.key], 'to': e.value},
        if (!_sameDay(old.date, _date)) 'date': {'from': dateStr(old.date), 'to': dateStr(_date)},
      };
      await softWait(repo.col(_moves).doc(old.id).update({
        ...data,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': repo.uid,
        'updatedByName': repo.userName,
        if (changes.isNotEmpty)
          'editHistory': FieldValue.arrayUnion([
            {'at': Timestamp.now(), 'by': repo.uid, 'byName': repo.userName, 'changes': changes},
          ]),
      }));
    }
    if (mounted) Navigator.pop(context);
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// Text field with suggestions (drivers, trucks, grades used before) that still accepts any new text.
  Widget _suggest(TextEditingController c, FocusNode focusNode, String label, Iterable<String> options, {IconData? icon}) {
    final opts = {for (final o in options) if (o.trim().isNotEmpty) o.trim()}.toList()..sort();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: RawAutocomplete<String>(
        textEditingController: c,
        focusNode: focusNode,
        optionsBuilder: (v) => v.text.isEmpty ? opts.take(20) : opts.where((o) => o.contains(v.text.trim())).take(20),
        fieldViewBuilder: (ctx, ctrl, focus, onSubmit) => TextFormField(
          controller: ctrl,
          focusNode: focus,
          decoration: InputDecoration(labelText: label, prefixIcon: icon == null ? null : Icon(icon)),
        ),
        optionsViewBuilder: (ctx, onSelected, options) => Align(
          alignment: AlignmentDirectional.topStart,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220, maxWidth: 420),
              child: ListView(padding: EdgeInsets.zero, shrinkWrap: true, children: [
                for (final o in options) ListTile(dense: true, title: Text(o), onTap: () => onSelected(o)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final partners = ref.watch(docsProvider(_partners)).valueOrNull ?? const <Doc>[];
    final moves = ref.watch(_movesProvider);
    final employees = ref.watch(docsProvider('employees')).valueOrNull ?? const <Doc>[];
    final equipment = ref.watch(docsProvider('equipment')).valueOrNull ?? const <Doc>[];
    final mixes = ref.watch(docsProvider('mixDesigns')).valueOrNull ?? const <Doc>[];
    final drivers = [
      if (!_partnerTruck) ...[for (final e in employees) if (e.data['active'] != false) e.s('name'), for (final q in equipment) q.s('driverName')],
      for (final m in moves) if (m.partnerId == _partner || _partnerTruck == (m.data['partnerTruck'] == true)) '${m.data['driverName'] ?? ''}',
    ];
    final trucks = [
      if (!_partnerTruck) for (final q in equipment) if (q.s('type') == 'خلاطة' || q.s('type').isEmpty) q.s('code').isEmpty ? q.s('name') : q.s('code'),
      for (final m in moves) '${m.data['truckNo'] ?? ''}',
    ];
    final grades = [for (final x in mixes) x.s('name'), for (final m in moves) '${m.data['grade'] ?? ''}'];

    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.existing == null ? 'حركة خرسانة مع محطة' : 'تعديل الحركة', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, icon: Icon(Icons.north_east_rounded), label: Text('المحطة خدت مننا')),
            ButtonSegment(value: false, icon: Icon(Icons.south_west_rounded), label: Text('إحنا خدنا منها')),
          ],
          selected: {_out},
          onSelectionChanged: (v) => setState(() => _out = v.first),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: partners.any((p) => p.id == _partner) ? _partner : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'المحطة'),
              items: [for (final p in partners) DropdownMenuItem(value: p.id, child: Text(p.s('name'), overflow: TextOverflow.ellipsis))],
              onChanged: (v) => setState(() => _partner = v),
              validator: (v) => v == null ? 'اختر المحطة' : null,
            ),
          ),
          IconButton(tooltip: 'محطة جديدة', icon: const Icon(Icons.add_business_rounded), onPressed: () => showSheet(context, const PartnerSheet())),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: TextFormField(
              controller: _qty,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'الكمية م³'),
              validator: (v) => (parseNum(v ?? '') ?? 0) <= 0 ? 'اكتب الكمية' : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.event_rounded),
              label: Text(dateStr(_date)),
              onPressed: () async {
                final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)));
                if (d != null) setState(() => _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute));
              },
            ),
          ),
        ]),
        const SizedBox(height: 10),
        _suggest(_grade, _gradeFocus, 'الخلطة / الإجهاد (اختياري)', grades, icon: Icons.layers_rounded),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _partnerTruck,
          onChanged: (v) => setState(() => _partnerTruck = v),
          title: const Text('الخلاطة والسواق من المحطة التانية'),
          subtitle: const Text('اكتب اسم السواق ورقم العربية بإيدك، مش لازم يكونوا عندك في المعدات'),
        ),
        _suggest(_driver, _driverFocus, 'اسم السواق', drivers, icon: Icons.person_rounded),
        _suggest(_truck, _truckFocus, 'رقم العربية / الخلاطة', trucks, icon: Icons.local_shipping_rounded),
        TextFormField(controller: _customer, decoration: InputDecoration(labelText: _out ? 'رايحة لعميل/موقع (اختياري)' : 'اتصبت عند عميل/موقع (اختياري)')),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: TextFormField(controller: _ticket, decoration: const InputDecoration(labelText: 'رقم البون (اختياري)'))),
          const SizedBox(width: 10),
          Expanded(
            child: TextFormField(
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'سعر المتر (اختياري)'),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        TextFormField(controller: _notes, maxLines: 2, decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)')),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : () => _save(partners), child: Text(widget.existing == null ? 'حفظ' : 'حفظ التعديل')),
      ]),
    );
  }
}
