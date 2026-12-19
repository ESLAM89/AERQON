import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/defs.dart';
import '../../../core/data/entity_repo.dart';
import '../../../core/export/export_service.dart';
import '../../../core/export/export_table.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/util/fmt.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/data/auth_repository.dart';
import '../../modules/module_pages.dart';
import '../domain/analytics.dart';
import '../domain/optimizer.dart';

/// Mixora Intelligence - decision support built ONLY on the station's own records.
/// Every number shows what it was computed from; missing inputs are listed, never guessed.
/// The maths lives in domain/ (pure Dart); this file only reads data and renders.
class IntelligencePage extends ConsumerStatefulWidget {
  const IntelligencePage({super.key});
  @override
  ConsumerState<IntelligencePage> createState() => _IntelligencePageState();
}

const _tabs = ['الملخص', 'الأرباح', 'المخزون', 'خطة الإنتاج', 'ماذا لو', 'التوصيات'];

class _Inputs {
  _Inputs(this.materials, this.purchases, this.mixDocs, this.tickets, this.pours, this.issues);
  final List<Doc> materials, purchases, mixDocs, tickets, pours, issues;

  static final _cutoff = DateTime.now().subtract(const Duration(days: 90));

  late final Map<String, String> names = {for (final m in materials) m.id: m.s('name')};
  late final Map<String, double> unitCost =
      weightedUnitCost([for (final p in purchases) PurchaseLine(p.s('materialId'), p.n('qty'), p.n('unitPrice'))]);
  late final List<Mix> mixes = [
    for (final d in mixDocs)
      Mix(d.id, d.s('name'), d.n('strength'), [
        for (final i in [1, 2, 3, 4])
          if (d.s('m${i}Id').isNotEmpty && d.n('q$i') > 0) MixComponent(d.s('m${i}Id'), d.n('q$i')),
      ]),
  ];
  late final List<SaleLine> sales = [
    for (final t in tickets)
      if (t.n('qty') > 0 && t.n('unitPrice') > 0 && (t.d('createdAt') ?? DateTime.now()).isAfter(_cutoff))
        SaleLine(t.s('customerId'), t.s('customerName'), t.n('strength'), t.n('qty'), t.n('unitPrice')),
  ];
  late final Map<double, double> costByStrength = () {
    final r = <double, double>{};
    for (final m in mixes) {
      final c = mixCost(m, unitCost, names).perM3;
      if (c != null) r.putIfAbsent(m.strength, () => c);
    }
    return r;
  }();
  late final Map<String, double> stock = {for (final m in materials) m.id: m.n('stockQty')};
}

class _IntelligencePageState extends ConsumerState<IntelligencePage> {
  int _tab = 0;
  final _lead = TextEditingController();
  final _orderCost = TextEditingController();
  final _holdCost = TextEditingController();
  final _matPct = TextEditingController(text: '0');
  final _pricePct = TextEditingController(text: '0');
  final _volPct = TextEditingController(text: '0');

  @override
  void dispose() {
    for (final c in [_lead, _orderCost, _holdCost, _matPct, _pricePct, _volPct]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // the last 12 months are enough for trends, margins and consumption rates
    final since = DateTime(DateTime.now().year - 1, DateTime.now().month);
    List<Doc> docs(String c) => [...periodDocs(ref, c, since, kFarFuture)];
    final inp = _Inputs(docs('materials'), docs('purchases'), docs('mixDesigns'), docs('tickets'), docs('pours'), docs('materialIssues'));
    final owner = ref.watch(activeRoleProvider)?.isOwnerLevel ?? false;

    final body = switch (_tab) {
      0 => _summary(inp),
      1 => _profit(inp),
      2 => _inventory(inp),
      3 => _plan(inp, owner),
      4 => _whatIf(inp),
      _ => _recs(owner),
    };

    return NavyScaffold(
      title: 'التحليل واتخاذ القرار',
      actions: [
        ExportButton(
          category: 'التحليل',
          table: () => ExportTable(
            title: 'هامش العملاء فوق تكلفة الخامات',
            company: ref.read(companyProvider)?.s('legalName') ?? '',
            subtitle: 'هامش فوق الخامات فقط - ليس صافي ربح',
            columns: [const ExportColumn('العميل'), const ExportColumn('الكمية م³', numeric: true), const ExportColumn('الإيراد', numeric: true),
              const ExportColumn('الكمية المحسوبة التكلفة', numeric: true), const ExportColumn('تكلفة الخامات', numeric: true), const ExportColumn('الهامش', numeric: true), const ExportColumn('الهامش %', numeric: true)],
            rows: [
              for (final r in profitByCustomer(inp.sales, inp.costByStrength))
                [r.name, r.qty, r.revenue, r.costedQty, r.cost, r.contribution, r.contributionPct == null ? null : r.contributionPct! * 100],
            ],
          ),
        ),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (var i = 0; i < _tabs.length; i++)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(label: Text(_tabs[i]), selected: _tab == i, onSelected: (_) => setState(() => _tab = i)),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        body,
      ]),
    );
  }

  // ------------------------------------------------------------ pieces

  Widget _note(String t, {Color? color}) =>
      Padding(padding: const EdgeInsets.only(top: 6), child: Text(t, style: TextStyle(fontSize: 12, color: color ?? AppColors.muted)));

  Widget _missing(List<String> items) => items.isEmpty
      ? const SizedBox.shrink()
      : Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.info_outline_rounded, color: AppColors.warning, size: 20),
              SizedBox(width: 6),
              Text('بيانات ناقصة تمنع اكتمال التحليل', style: TextStyle(fontWeight: FontWeight.w800)),
            ]),
            for (final m in items) Padding(padding: const EdgeInsets.only(top: 4), child: Text('• $m', style: const TextStyle(fontSize: 12))),
          ]),
        );

  List<String> _gaps(_Inputs i) {
    final g = <String>[];
    if (i.mixDocs.isEmpty) g.add('لم تُسجَّل أي خلطة (المعمل > الخلطات)');
    for (final m in i.mixes) {
      final c = mixCost(m, i.unitCost, i.names);
      if (!c.complete) g.add('الخلطة ${m.name}: ${c.missing.join('، ')}');
    }
    final strengths = {for (final s in i.sales) s.strength};
    for (final s in strengths) {
      if (!i.costByStrength.containsKey(s)) g.add('مبيعات بجهد ${money(s)} بدون خلطة مكتملة التكلفة');
    }
    if (i.sales.isEmpty) g.add('لا توجد بونات مسعّرة خلال آخر 90 يوماً');
    return g;
  }

  // ------------------------------------------------------------ 1. summary

  Widget _summary(_Inputs i) {
    final rev = i.sales.fold<double>(0, (a, s) => a + s.qty * s.unitPrice);
    final qty = i.sales.fold<double>(0, (a, s) => a + s.qty);
    final costed = i.sales.where((s) => i.costByStrength.containsKey(s.strength)).toList();
    final cQty = costed.fold<double>(0, (a, s) => a + s.qty);
    final cRev = costed.fold<double>(0, (a, s) => a + s.qty * s.unitPrice);
    final cCost = costed.fold<double>(0, (a, s) => a + s.qty * i.costByStrength[s.strength]!);
    final share = qty == 0 ? 0 : cQty / qty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1.45,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        children: [
          KpiTile('إيراد آخر 90 يوم', money(rev), 'ج.م', Icons.trending_up_rounded, AppColors.success, AppColors.greenTint, sub: '${money(qty)} م³'),
          KpiTile('متوسط سعر المتر', qty == 0 ? '-' : money(rev / qty), 'ج.م', Icons.sell_rounded, AppColors.blue, AppColors.blueTint),
          KpiTile('تكلفة خامات المتر', cQty == 0 ? '-' : money(cCost / cQty), 'ج.م', Icons.layers_rounded, AppColors.warning, AppColors.orangeTint,
              sub: 'على ${(share * 100).toStringAsFixed(0)}% من الكمية'),
          KpiTile('هامش فوق الخامات', cQty == 0 ? '-' : money(cRev - cCost), 'ج.م', Icons.savings_rounded, AppColors.blue, AppColors.blueTint, sub: 'ليس صافي ربح'),
        ],
      ),
      _note('المصدر: بونات التنفيذ (آخر 90 يوماً) ومتوسط أسعار الشراء المرجّح وكميات الخلطات. الهامش = سعر البيع - تكلفة الخامات فقط، ولا يشمل العمالة أو الوقود أو النقل.'),
      const SizedBox(height: 12),
      _missing(_gaps(i)),
    ]);
  }

  // ------------------------------------------------------------ 2. profit by customer

  Widget _profit(_Inputs i) {
    final rows = profitByCustomer(i.sales, i.costByStrength);
    if (rows.isEmpty) return const EmptyState(icon: Icons.people_alt_outlined, text: 'لا توجد مبيعات مسعّرة للتحليل');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final r in rows)
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              if (r.contributionPct != null)
                Pill('${(r.contributionPct! * 100).toStringAsFixed(0)}%', r.contributionPct! >= .2 ? AppColors.success : AppColors.warning),
            ]),
            Text('${money(r.qty)} م³ - إيراد ${money(r.revenue)} ج.م'),
            if (r.contribution == null)
              const Text('لا يمكن حساب الهامش: تكلفة الخلطة غير مكتملة', style: TextStyle(color: AppColors.danger, fontSize: 12))
            else ...[
              Text('هامش فوق الخامات ${money(r.contribution!)} ج.م', style: const TextStyle(fontWeight: FontWeight.w700)),
              if (r.partial) _note('محسوب على ${money(r.costedQty)} من ${money(r.qty)} م³ فقط (الباقي بدون تكلفة)', color: AppColors.warning),
            ],
          ]),
        ),
      _note('الترتيب من الأعلى هامشاً. العملاء بنسبة منخفضة أو بدون تكلفة يحتاجون مراجعة التسعير.'),
    ]);
  }

  // ------------------------------------------------------------ 3. inventory

  Widget _inventory(_Inputs i) {
    final lead = parseNum(_lead.text);
    final oc = parseNum(_orderCost.text);
    final hc = parseNum(_holdCost.text);
    final since = DateTime.now().subtract(const Duration(days: 30));
    Widget field(TextEditingController c, String l) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(controller: c, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: l)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('افتراضات تدخلها أنت (غير مسجلة في النظام)', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          field(_lead, 'مدة التوريد (أيام)'),
          field(_orderCost, 'تكلفة إصدار أمر شراء (ج.م)'),
          field(_holdCost, 'تكلفة تخزين الوحدة سنوياً (ج.م)'),
        ]),
      ),
      if (i.materials.isEmpty) const EmptyState(icon: Icons.inventory_2_outlined, text: 'لا توجد خامات مسجلة'),
      for (final m in i.materials)
        Builder(builder: (_) {
          final used = i.issues
              .where((x) => x.s('materialId') == m.id && (x.d('date') ?? x.d('createdAt') ?? DateTime(2000)).isAfter(since))
              .fold<double>(0, (a, x) => a + x.n('qty'));
          final daily = used > 0 ? used / 30 : null;
          final stock = m.n('stockQty');
          final cover = daily == null ? null : stock / daily;
          final rop = reorderPoint(dailyUse: daily, leadDays: lead);
          final annual = daily == null ? null : daily * 365;
          final q = eoq(annualDemand: annual, orderCost: oc, holdingCostPerUnit: hc);
          final low = rop != null && stock <= rop;
          return Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(m.s('name'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                if (low) const Pill('تحت نقطة إعادة الطلب', AppColors.danger),
              ]),
              Text('الرصيد ${money(stock)} ${m.s('unit')}'),
              Text(daily == null ? 'الاستهلاك اليومي: لا توجد أذون صرف خلال 30 يوم' : 'الاستهلاك اليومي ${money(daily)} - يكفي ${cover!.toStringAsFixed(1)} يوم'),
              Text(rop == null ? 'نقطة إعادة الطلب: ينقص ${daily == null ? 'الاستهلاك' : 'مدة التوريد'}' : 'نقطة إعادة الطلب ${money(rop)}'),
              Text(q == null ? 'EOQ: ينقص ${[if (annual == null) 'الاستهلاك', if (oc == null) 'تكلفة الأمر', if (hc == null) 'تكلفة التخزين'].join('، ')}' : 'كمية الطلب الاقتصادية ${money(q)} ${m.s('unit')}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          );
        }),
      _note('نقطة إعادة الطلب بدون مخزون أمان لأن سجل الاستهلاك اليومي غير كافٍ لحسابه.'),
    ]);
  }

  // ------------------------------------------------------------ 4. production plan (LP)

  Widget _plan(_Inputs i, bool owner) {
    final inputs = <PlanInput>[];
    final excluded = <String>[];
    final open = i.pours.where((p) => p.s('status') != 'finished').toList();
    for (final m in i.mixes) {
      final c = mixCost(m, i.unitCost, i.names);
      if (!c.complete) {
        excluded.add('${m.name}: ${c.missing.join('، ')}');
        continue;
      }
      final pours = open.where((p) => p.n('strength') == m.strength).toList();
      final demand = pours.fold<double>(0, (a, p) => a + (p.n('requiredQty') - p.n('deliveredQty')).clamp(0, double.infinity));
      final w = pours.fold<double>(0, (a, p) => a + p.n('requiredQty'));
      final price = w == 0 ? 0 : pours.fold<double>(0, (a, p) => a + p.n('requiredQty') * p.n('pricePerM3')) / w;
      if (demand <= 0 || price <= 0) {
        excluded.add('${m.name}: لا توجد صبات مفتوحة مسعّرة بنفس الجهد');
        continue;
      }
      inputs.add(PlanInput(mix: m, cost: c.perM3!, price: price.toDouble(), demandCap: demand));
    }
    final res = optimizeProduction(inputs: inputs, stock: i.stock);
    final lp = res.lp;
    final (label, color) = switch (lp.status) {
      LpStatus.optimal => ('حل أمثل (Optimal)', AppColors.success),
      LpStatus.unbounded => ('نموذج غير محدود', AppColors.warning),
      LpStatus.invalid => ('بيانات غير كافية', AppColors.danger),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('تعظيم الهامش بالبرمجة الخطية', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            Pill(label, color),
          ]),
          _note('القيود: أرصدة الخامات الحالية، والكميات المتبقية في الصبات المفتوحة لكل جهد. المتغيرات: متر مكعب من كل خلطة.'),
          if (lp.status == LpStatus.optimal) ...[
            const SizedBox(height: 8),
            if (res.items.isEmpty) const Text('لا يوجد إنتاج مجدٍ بالأرصدة الحالية'),
            for (final it in res.items) Text('• ${it.$1.name}: ${money(it.$2)} م³', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('إجمالي الهامش فوق الخامات: ${money(lp.objective)} ج.م', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.success)),
          ] else
            _note(lp.note, color: AppColors.danger),
        ]),
      ),
      _missing(excluded.map((e) => 'استُبعدت $e').toList()),
      if (lp.status == LpStatus.optimal && res.items.isNotEmpty && owner)
        PFilledButton(
          onPressed: () async {
            final text = res.items.map((e) => '${e.$1.name}: ${money(e.$2)} م³').join(' | ');
            await ref.read(entityRepoProvider).add('recommendations', {
              'title': 'خطة إنتاج مثلى',
              'description': '$text. الهامش المتوقع ${money(lp.objective)} ج.م (فوق الخامات). مبنية على أرصدة المخزن والصبات المفتوحة وقت الحساب.',
              'impact': '${money(lp.objective)} ج.م',
              'status': 'pending',
              'source': 'mixora-lp',
              'model': 'simplex-v1',
            });
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ التوصية بانتظار الاعتماد')));
          },
          child: const Text('حفظ كتوصية للاعتماد'),
        ),
    ]);
  }

  // ------------------------------------------------------------ 5. what-if

  Widget _whatIf(_Inputs i) {
    final mat = parseNum(_matPct.text) ?? 0;
    final price = parseNum(_pricePct.text) ?? 0;
    final vol = parseNum(_volPct.text) ?? 0;
    final sc = Scenario(
      materialPct: {for (final k in i.unitCost.keys) k: mat},
      sellingPricePct: price,
      volumePct: vol,
    );
    final r = whatIf(sales: i.sales, mixes: i.mixes, unitCost: i.unitCost, sc: sc);
    final sens = sensitivity(sales: i.sales, mixes: i.mixes, unitCost: i.unitCost, names: i.names);
    Widget f(TextEditingController c, String l) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true), onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: l)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('سيناريو افتراضي (لا يغيّر أي سجل)', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          f(_matPct, 'تغير أسعار كل الخامات %'),
          f(_pricePct, 'تغير سعر البيع %'),
          f(_volPct, 'تغير الكمية المباعة %'),
          const Divider(),
          Text('الهامش الحالي: ${money(r.baseline)} ج.م'),
          Text('الهامش في السيناريو: ${money(r.scenario)} ج.م'),
          Text('الفرق: ${r.delta >= 0 ? '+' : ''}${money(r.delta)} ج.م',
              style: TextStyle(fontWeight: FontWeight.w800, color: r.delta >= 0 ? AppColors.success : AppColors.danger)),
          _note('محسوب على مبيعات آخر 90 يوماً للأجهزة ذات التكلفة المكتملة فقط.'),
        ]),
      ),
      const SectionTitle('الحساسية: أثر زيادة 10% في سعر كل خامة'),
      if (sens.isEmpty) const EmptyState(icon: Icons.stacked_line_chart_rounded, text: 'لا توجد أسعار شراء أو خلطات كافية'),
      for (final s in sens)
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(children: [
            Expanded(child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700))),
            Text('${money(s.marginChange)} ج.م', style: TextStyle(fontWeight: FontWeight.w800, color: s.marginChange < 0 ? AppColors.danger : AppColors.ink)),
          ]),
        ),
    ]);
  }

  // ------------------------------------------------------------ 6. recommendations

  Widget _recs(bool owner) {
    final list = ref.watch(docsProvider('recommendations')).valueOrNull ?? const <Doc>[];
    if (list.isEmpty) return const EmptyState(icon: Icons.lightbulb_outline_rounded, text: 'لا توجد توصيات بعد. احفظ نتيجة خطة الإنتاج كتوصية.');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final d in list)
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: owner ? () => reviewRecommendation(context, ref, d) : null,
          child: Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(d.s('title'), style: const TextStyle(fontWeight: FontWeight.w800))),
                Pill(recStatusAr[d.s('status')] ?? '', d.s('status') == 'approved' || d.s('status') == 'executed' ? AppColors.success : AppColors.warning),
              ]),
              Text(d.s('description'), style: const TextStyle(fontSize: 12)),
              _note('${dateStr(d.data['createdAt'])}  ${d.s('model')}'),
            ]),
          ),
        ),
      if (owner) _note('اضغط على التوصية لاعتمادها أو رفضها أو تسجيل تنفيذها. لا يُنفَّذ شيء تلقائياً.'),
    ]);
  }
}
