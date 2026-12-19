import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/entity_repo.dart';
import '../../core/data/write_util.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import 'domain/costing.dart';

// ------------------------------------------------------------ small editable cells

/// A number box bound to a value of the model; reports every change.
class NumCell extends StatefulWidget {
  const NumCell({super.key, required this.label, required this.value, required this.onChanged, this.width});
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final double? width;
  @override
  State<NumCell> createState() => _NumCellState();
}

class _NumCellState extends State<NumCell> {
  late final _c = TextEditingController(text: widget.value == 0 ? '' : _fmt(widget.value));
  static String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(NumCell old) {
    super.didUpdateWidget(old);
    // value filled from outside (e.g. "fill from today's data")
    if ((parseNum(_c.text) ?? 0) != widget.value) _c.text = widget.value == 0 ? '' : _fmt(widget.value);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widget.width ?? 110,
        child: TextField(
          controller: _c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: widget.label, isDense: true),
          onChanged: (t) => widget.onChanged(parseNum(t) ?? 0),
        ),
      );
}

class TextCell extends StatefulWidget {
  const TextCell({super.key, required this.label, required this.value, required this.onChanged, this.width});
  final String label, value;
  final ValueChanged<String> onChanged;
  final double? width;
  @override
  State<TextCell> createState() => _TextCellState();
}

class _TextCellState extends State<TextCell> {
  late final _c = TextEditingController(text: widget.value);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TextCell old) {
    super.didUpdateWidget(old);
    if (_c.text != widget.value) _c.text = widget.value;
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widget.width ?? 150,
        child: TextField(controller: _c, decoration: InputDecoration(labelText: widget.label, isDense: true), onChanged: widget.onChanged),
      );
}

/// One editable row: fields wrap on phones, a result on the end, and a delete button.
Widget editRow({required Key key, required List<Widget> fields, String? result, VoidCallback? onDelete}) => Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
      decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(10)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ...fields,
          if (result != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(result, style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.blue)),
            ),
        ])),
        if (onDelete != null) IconButton(onPressed: onDelete, icon: Icon(Icons.close_rounded, color: AppColors.muted, size: 20)),
      ]),
    );

Widget addButton(String label, VoidCallback onTap) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(onPressed: onTap, icon: const Icon(Icons.add), label: Text(label)),
    );

Widget sumLine(String label, String value, {Color? color, bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
        Text(value, style: TextStyle(fontWeight: FontWeight.w800, color: color ?? AppColors.ink)),
      ]),
    );

// ============================================================ Cost of 1 m³

final _costModelProvider = Provider<Doc?>((ref) => ref.watch(docProvider(('settings', 'costModel'))).valueOrNull);

class CostCalculatorPage extends ConsumerStatefulWidget {
  const CostCalculatorPage({super.key});
  @override
  ConsumerState<CostCalculatorPage> createState() => _CostCalculatorPageState();
}

class _CostCalculatorPageState extends ConsumerState<CostCalculatorPage> {
  CostModel? _m;
  bool _dirty = false;

  void _edit(VoidCallback f) => setState(() {
        f();
        _dirty = true;
      });

  Future<void> _save() async {
    final msg = ScaffoldMessenger.of(context);
    await softWait(ref.read(entityRepoProvider).col('settings').doc('costModel').set({
      ..._m!.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': ref.read(entityRepoProvider).userName,
    }));
    setState(() => _dirty = false);
    msg.showSnackBar(const SnackBar(content: Text('تم حفظ تكلفة المتر')));
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(_costModelProvider);
    _m ??= saved == null ? null : CostModel.from(saved.data);
    final m = _m ?? CostModel.template();
    _m ??= m;
    return NavyScaffold(
      title: 'تكلفة المتر المكعب',
      bottom: PFilledButton(onPressed: _dirty ? _save : null, child: Text(_dirty ? 'حفظ التعديلات' : 'محفوظ')),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          accent: AppColors.success,
          child: Column(children: [
            sumLine('تكلفة الخامات للمتر', '${money(m.materialsCost)} ج.م'),
            sumLine('تكلفة التشغيل للمتر', '${money(m.runningCost)} ج.م'),
            if (m.depreciation > 0) sumLine('إهلاك المعدات', '${money(m.depreciation)} ج.م'),
            sumLine('إجمالي التكلفة', '${money(m.totalCost)} ج.م', bold: true),
            sumLine('هامش الربح', '${money(m.margin)} ج.م'),
            const Divider(),
            sumLine('سعر بيع المتر', '${money(m.sellingPrice)} ج.م', bold: true, color: AppColors.success),
            sumLine('وزن الخلطة / تحقيق المتر', '${money(m.concreteWeightKg)} كجم  •  ${m.yieldM3.toStringAsFixed(3)} م³',
                color: (m.yieldM3 - 1).abs() > 0.03 ? AppColors.warning : AppColors.muted),
          ]),
        ),
        const SectionTitle('الخلطة (لكل 1 م³)'),
        for (final l in m.mix)
          editRow(
            key: ObjectKey(l),
            fields: [
              TextCell(label: 'الخامة', value: l.name, onChanged: (v) => _edit(() => l.name = v), width: 120),
              NumCell(label: 'الوزن كجم', value: l.weightKg, onChanged: (v) => _edit(() => l.weightKg = v), width: 90),
              NumCell(label: 'الكثافة', value: l.density, onChanged: (v) => _edit(() => l.density = v), width: 80),
              NumCell(label: 'السعر', value: l.price, onChanged: (v) => _edit(() => l.price = v), width: 90),
              DropdownButton<PriceBasis>(
                value: l.basis,
                items: [for (final b in PriceBasis.values) DropdownMenuItem(value: b, child: Text('لكل ${b.labelAr}'))],
                onChanged: (v) => _edit(() => l.basis = v ?? l.basis),
              ),
            ],
            result: '${l.qty.toStringAsFixed(3)} ${l.basis.labelAr} = ${money(l.cost)}',
            onDelete: () => _edit(() => m.mix.remove(l)),
          ),
        addButton('إضافة خامة', () => _edit(() => m.mix.add(MixLine()))),
        const SectionTitle('تكلفة التشغيل (لكل 1 م³)'),
        for (final i in m.running)
          editRow(
            key: ObjectKey(i),
            fields: [
              TextCell(label: 'البند', value: i.name, onChanged: (v) => _edit(() => i.name = v)),
              NumCell(label: 'ج.م / م³', value: i.amount, onChanged: (v) => _edit(() => i.amount = v)),
            ],
            onDelete: () => _edit(() => m.running.remove(i)),
          ),
        addButton('إضافة بند تشغيل', () => _edit(() => m.running.add(CostItem()))),
        const SectionTitle('الربح والإهلاك'),
        Wrap(spacing: 10, runSpacing: 10, children: [
          NumCell(label: 'هامش الربح / م³', value: m.margin, onChanged: (v) => _edit(() => m.margin = v), width: 140),
          NumCell(label: 'إهلاك معدات / م³', value: m.depreciation, onChanged: (v) => _edit(() => m.depreciation = v), width: 140),
          NumCell(label: 'كثافة الخرسانة', value: m.concreteDensity, onChanged: (v) => _edit(() => m.concreteDensity = v), width: 140),
        ]),
        const SizedBox(height: 12),
        Text('طريقة الحساب: الرمل والسن والمياه بالمتر (الوزن ÷ الكثافة)، الأسمنت بالطن (الوزن ÷ 1000)، الإضافات باللتر.',
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 24),
      ]),
    );
  }
}

// ============================================================ Daily average cost

class DailyCostPage extends ConsumerStatefulWidget {
  const DailyCostPage({super.key});
  @override
  ConsumerState<DailyCostPage> createState() => _DailyCostPageState();
}

class _DailyCostPageState extends ConsumerState<DailyCostPage> {
  DateTime _day = DateTime.now();
  DailyCost? _d;
  bool _dirty = false, _loading = false, _isNew = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  EntityRepo get _repo => ref.read(entityRepoProvider);

  String _err = '';

  /// Reads one document / query from the server, falling back to the phone's cache when slow or offline.
  Future<T> _read<T>(Future<T> Function(GetOptions) get) async {
    try {
      return await get(const GetOptions()).timeout(const Duration(seconds: 6));
    } catch (_) {
      return get(const GetOptions(source: Source.cache));
    }
  }

  Future<void> _load() async {
    // first call comes from initState: no setState before the first frame
    if (mounted && _d != null) {
      setState(() {
        _loading = true;
        _d = null;
      });
    } else {
      _loading = true;
    }
    final key = dayKey(_day);
    DailyCost d;
    var err = '';
    try {
      final col = _repo.col('dailyCosts');
      DocumentSnapshot<Map<String, dynamic>>? snap;
      try {
        snap = await _read((o) => col.doc(key).get(o));
      } catch (_) {
        snap = null; // not cached yet and no connection
      }
      if (snap != null && snap.exists && snap.data() != null) {
        d = DailyCost.from(snap.data()!);
        _isNew = false;
      } else {
        // carry prices and fixed costs from the last saved day before this one
        DailyCost? last;
        try {
          final prev = await _read((o) => col.where(FieldPath.documentId, isLessThan: key).orderBy(FieldPath.documentId, descending: true).limit(1).get(o));
          if (prev.docs.isNotEmpty) last = DailyCost.from(prev.docs.first.data());
        } catch (_) {}
        d = DailyCost.newDay(last);
        _isNew = true;
      }
    } catch (e) {
      // never leave the page spinning: start from the workbook's defaults and say why
      d = DailyCost.newDay();
      _isNew = true;
      err = '$e'.contains('permission') ? 'ليس لديك صلاحية قراءة بيانات التكاليف المحفوظة' : 'تعذّر تحميل اليوم المحفوظ: $e';
    }
    if (!mounted) return;
    setState(() {
      _d = d;
      _err = err;
      _dirty = false;
      _loading = false;
    });
  }

  /// Sales and trucks from the day's tickets, materials from the day's production issues.
  Future<void> _fillFromData() async {
    final d = _d!;
    final from = DateTime(_day.year, _day.month, _day.day);
    final to = from.add(const Duration(days: 1));
    final msg = ScaffoldMessenger.of(context);
    try {
      final tickets = await _repo
          .col('tickets')
          .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(from))
          .where('createdAt', isLessThan: Timestamp.fromDate(to))
          .get();
      final sales = <String, SaleRow>{};
      final mixers = <String, MixerRow>{};
      for (final t in tickets.docs) {
        final m = t.data();
        final qty = numOf(m['qty']), price = numOf(m['unitPrice']);
        final c = '${m['customerName'] ?? ''}';
        final s = sales.putIfAbsent('$c|$price', () => SaleRow(customer: c, price: price));
        s.qty += qty;
        final truck = '${m['truckNo'] ?? ''}';
        final old = d.mixers.where((x) => x.driver == '${m['driverName'] ?? ''}').firstOrNull;
        final x = mixers.putIfAbsent(truck, () => MixerRow(driver: '${m['driverName'] ?? ''}', rent: old?.rent ?? 0, dieselL: old?.dieselL ?? 0));
        x.trips += 1;
        x.m3 += qty;
      }
      final issues = await _repo
          .col('materialIssues')
          .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(from))
          .where('date', isLessThan: Timestamp.fromDate(to))
          .get();
      final used = <String, double>{};
      for (final i in issues.docs) {
        final name = '${i.data()['materialName'] ?? ''}';
        used[name] = (used[name] ?? 0) + numOf(i.data()['qty']);
      }
      setState(() {
        if (sales.isNotEmpty) d.sales = sales.values.toList();
        if (mixers.isNotEmpty) d.mixers = mixers.values.toList();
        for (final e in used.entries) {
          final row = d.materials.where((r) => r.name == e.key).firstOrNull;
          if (row != null) {
            row.qty = e.value;
          } else {
            d.materials.add(MaterialRow(name: e.key, qty: e.value));
          }
        }
        _dirty = true;
      });
      msg.showSnackBar(SnackBar(content: Text('تم سحب ${tickets.size} بون و ${issues.size} حركة صرف خامات')));
    } catch (e) {
      msg.showSnackBar(SnackBar(content: Text('تعذر سحب البيانات: $e'), backgroundColor: AppColors.danger));
    }
  }

  Future<void> _save() async {
    final msg = ScaffoldMessenger.of(context);
    await softWait(_repo.col('dailyCosts').doc(dayKey(_day)).set({
      ..._d!.toMap(),
      'date': Timestamp.fromDate(DateTime(_day.year, _day.month, _day.day)),
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': _repo.userName,
    }));
    setState(() {
      _dirty = false;
      _isNew = false;
    });
    msg.showSnackBar(const SnackBar(content: Text('تم حفظ تكلفة اليوم')));
  }

  void _edit(VoidCallback f) => setState(() {
        f();
        _dirty = true;
      });

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return NavyScaffold(
      title: 'متوسط تكلفة المتر اليومي',
      bottom: PFilledButton(onPressed: d != null && _dirty ? _save : null, child: Text(_dirty ? 'حفظ اليوم' : (_isNew ? 'يوم جديد (غير محفوظ)' : 'محفوظ'))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
              onPressed: () {
                _day = _day.subtract(const Duration(days: 1));
                _load();
              },
              icon: const Icon(Icons.chevron_right)),
          TextButton(
            onPressed: () async {
              final p = await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(2020), lastDate: DateTime(2100));
              if (p != null) {
                _day = p;
                _load();
              }
            },
            child: Text(dateStr(_day), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          IconButton(
              onPressed: () {
                _day = _day.add(const Duration(days: 1));
                _load();
              },
              icon: const Icon(Icons.chevron_left)),
        ]),
        if (_err.isNotEmpty) Panel(accent: AppColors.danger, child: Text(_err, style: const TextStyle(fontWeight: FontWeight.w700))),
        if (_loading || d == null)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
        else ...[
          _summary(d),
          POutlinedButton(onPressed: _fillFromData, child: const Text('سحب المبيعات والخلاطات والخامات من بيانات اليوم')),
          const SizedBox(height: 8),
          Wrap(spacing: 10, children: [
            NumCell(label: 'سعر لتر السولار', value: d.dieselPrice, onChanged: (v) => _edit(() => d.dieselPrice = v), width: 140),
            NumCell(label: 'أيام الشهر', value: d.daysPerMonth, onChanged: (v) => _edit(() => d.daysPerMonth = v), width: 110),
          ]),
          SectionTitle('الخلاطات', trailing: Text('${money(d.mixersPerM3)} / م³', style: TextStyle(color: AppColors.blue, fontWeight: FontWeight.w800))),
          for (final r in d.mixers)
            editRow(
              key: ObjectKey(r),
              fields: [
                TextCell(label: 'السائق', value: r.driver, onChanged: (v) => _edit(() => r.driver = v), width: 120),
                NumCell(label: 'سولار لتر', value: r.dieselL, onChanged: (v) => _edit(() => r.dieselL = v), width: 85),
                NumCell(label: 'يومية الإيجار', value: r.rent, onChanged: (v) => _edit(() => r.rent = v), width: 100),
                TextCell(label: 'ساعات العمل', value: r.hours, onChanged: (v) => _edit(() => r.hours = v), width: 90),
                NumCell(label: 'التربات', value: r.trips, onChanged: (v) => _edit(() => r.trips = v), width: 70),
                NumCell(label: 'الإنتاج م³', value: r.m3, onChanged: (v) => _edit(() => r.m3 = v), width: 85),
              ],
              result: '${money(r.cost(d.dieselPrice))}${r.m3 > 0 ? '  (${money(r.cost(d.dieselPrice) / r.m3)}/م³)' : ''}',
              onDelete: () => _edit(() => d.mixers.remove(r)),
            ),
          addButton('إضافة خلاطة', () => _edit(() => d.mixers.add(MixerRow()))),
          SectionTitle('المضخات', trailing: Text('${money(d.pumpsPerM3)} / م³', style: TextStyle(color: AppColors.blue, fontWeight: FontWeight.w800))),
          for (final r in d.pumps)
            editRow(
              key: ObjectKey(r),
              fields: [
                TextCell(label: 'المضخة', value: r.name, onChanged: (v) => _edit(() => r.name = v), width: 110),
                NumCell(label: 'سولار لتر', value: r.dieselL, onChanged: (v) => _edit(() => r.dieselL = v), width: 85),
                NumCell(label: 'الإنتاج م³', value: r.m3, onChanged: (v) => _edit(() => r.m3 = v), width: 85),
                NumCell(label: 'الإيجار', value: r.rent, onChanged: (v) => _edit(() => r.rent = v), width: 90),
              ],
              result: money(r.cost(d.dieselPrice)),
              onDelete: () => _edit(() => d.pumps.remove(r)),
            ),
          addButton('إضافة مضخة', () => _edit(() => d.pumps.add(PumpRow()))),
          const SectionTitle('معدات أخرى (سولار)'),
          for (final r in d.equipment)
            editRow(
              key: ObjectKey(r),
              fields: [
                TextCell(label: 'المعدة', value: r.name, onChanged: (v) => _edit(() => r.name = v), width: 120),
                TextCell(label: 'الساعات', value: r.hours, onChanged: (v) => _edit(() => r.hours = v), width: 80),
                NumCell(label: 'سولار لتر', value: r.dieselL, onChanged: (v) => _edit(() => r.dieselL = v), width: 85),
              ],
              result: money(r.dieselL * d.dieselPrice),
              onDelete: () => _edit(() => d.equipment.remove(r)),
            ),
          addButton('إضافة معدة', () => _edit(() => d.equipment.add(EquipRow()))),
          SectionTitle('مصروفات شهرية (تُقسم على ${d.daysPerMonth.toStringAsFixed(0)} يوم)'),
          for (final i in d.monthly)
            editRow(
              key: ObjectKey(i),
              fields: [
                TextCell(label: 'البند', value: i.name, onChanged: (v) => _edit(() => i.name = v)),
                NumCell(label: 'المبلغ الشهري', value: i.amount, onChanged: (v) => _edit(() => i.amount = v), width: 120),
              ],
              result: '${money(d.daysPerMonth == 0 ? 0 : i.amount / d.daysPerMonth)} / يوم',
              onDelete: () => _edit(() => d.monthly.remove(i)),
            ),
          addButton('إضافة مصروف شهري', () => _edit(() => d.monthly.add(CostItem()))),
          const SectionTitle('مصروفات اليوم'),
          for (final i in d.daily)
            editRow(
              key: ObjectKey(i),
              fields: [
                TextCell(label: 'البند', value: i.name, onChanged: (v) => _edit(() => i.name = v)),
                NumCell(label: 'المبلغ', value: i.amount, onChanged: (v) => _edit(() => i.amount = v), width: 120),
              ],
              onDelete: () => _edit(() => d.daily.remove(i)),
            ),
          addButton('إضافة مصروف', () => _edit(() => d.daily.add(CostItem()))),
          SectionTitle('الخامات المستهلكة', trailing: Text('${money(d.materialsPerM3)} / م³', style: TextStyle(color: AppColors.blue, fontWeight: FontWeight.w800))),
          for (final r in d.materials)
            editRow(
              key: ObjectKey(r),
              fields: [
                TextCell(label: 'الخامة', value: r.name, onChanged: (v) => _edit(() => r.name = v), width: 110),
                NumCell(label: 'السعر', value: r.price, onChanged: (v) => _edit(() => r.price = v), width: 90),
                NumCell(label: 'الاستهلاك', value: r.qty, onChanged: (v) => _edit(() => r.qty = v), width: 90),
              ],
              result: money(r.total),
              onDelete: () => _edit(() => d.materials.remove(r)),
            ),
          addButton('إضافة خامة', () => _edit(() => d.materials.add(MaterialRow()))),
          const SectionTitle('مبيعات اليوم'),
          for (final r in d.sales)
            editRow(
              key: ObjectKey(r),
              fields: [
                TextCell(label: 'العميل', value: r.customer, onChanged: (v) => _edit(() => r.customer = v), width: 140),
                NumCell(label: 'الكمية م³', value: r.qty, onChanged: (v) => _edit(() => r.qty = v), width: 90),
                NumCell(label: 'السعر', value: r.price, onChanged: (v) => _edit(() => r.price = v), width: 90),
              ],
              result: money(r.total),
              onDelete: () => _edit(() => d.sales.remove(r)),
            ),
          addButton('إضافة عميل', () => _edit(() => d.sales.add(SaleRow()))),
          const SizedBox(height: 24),
        ],
      ]),
    );
  }

  Widget _summary(DailyCost d) => Panel(
        accent: d.netProfit >= 0 ? AppColors.success : AppColors.danger,
        child: Column(children: [
          sumLine('إنتاجية اليوم', '${money(d.production)} م³  •  ${d.mixersTrips.toStringAsFixed(0)} نقلة'),
          sumLine('الخامات للمتر', money(d.materialsPerM3)),
          sumLine('الضخ للمتر', money(d.pumpsPerM3)),
          sumLine('الخلاطات والسولار للمتر', money(d.mixersPerM3)),
          sumLine('مصروفات أخرى للمتر', money(d.otherPerM3)),
          const Divider(),
          sumLine('تكلفة المتر', '${money(d.costPerM3)} ج.م', bold: true),
          sumLine('متوسط سعر بيع المتر', '${money(d.avgPrice)} ج.م', bold: true),
          const Divider(),
          sumLine('المبيعات', money(d.salesValue)),
          sumLine('المصروفات', money(d.totalExpenses)),
          sumLine('صافي ربح اليوم', '${money(d.netProfit)} ج.م', bold: true, color: d.netProfit >= 0 ? AppColors.success : AppColors.danger),
        ]),
      );
}
