import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:aerqon/core/config/app_config.dart';
import '../../core/data/entity_repo.dart';
import '../../core/export/branded_pdf.dart';
import '../../core/export/branding_provider.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import 'domain/cube.dart';

const reportStatus = {'draft': 'مسودة', 'approved': 'معتمد', 'sent': 'مرسل للعميل'};

List<CubeSample> cubesOf(Map<String, dynamic> d) => [for (final c in (d['cubes'] as List? ?? const [])) CubeSample.fromJson(c as Map)];

/// Average shown on a stored report (manual override wins).
double reportAverage(Map<String, dynamic> d) {
  final o = d['averageOverride'];
  if (o is num) return o.toDouble();
  return CubeCalc(sideCm: numOf(d['sideCm']) == 0 ? 15 : numOf(d['sideCm'])).average(cubesOf(d));
}

class CubeReportsPage extends ConsumerWidget {
  const CubeReportsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = [...ref.watch(docsProvider('cubeReports')).valueOrNull ?? const <Doc>[]]
      ..sort((a, b) => (b.d('testDate') ?? DateTime(2000)).compareTo(a.d('testDate') ?? DateTime(2000)));
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';
    return NavyScaffold(
      title: 'تقارير التكسير',
      actions: [
        ExportButton(
          category: 'المعمل',
          table: () => ExportTable(
            title: 'تقارير تكسير المكعبات',
            company: company,
            columns: const [
              ExportColumn('الرقم'), ExportColumn('تاريخ الصب'), ExportColumn('تاريخ الاختبار'), ExportColumn('العميل / المشروع'), ExportColumn('العنصر'),
              ExportColumn('الرتبة', numeric: true), ExportColumn('المتوسط', numeric: true), ExportColumn('النسبة %', numeric: true), ExportColumn('الحالة'),
            ],
            rows: [
              for (final d in list)
                [
                  d.s('number'), d.d('castDate'), d.d('testDate'), d.s('project'), d.s('element'), d.n('grade'), reportAverage(d.data),
                  const CubeCalc().percentage(reportAverage(d.data), d.n('grade')), reportStatus[d.s('status')] ?? '',
                ],
            ],
          ),
        ),
      ],
      fab: FloatingActionButton.extended(
        onPressed: () => context.push('/lab/reports/new'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('تقرير جديد'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (list.isEmpty) const EmptyState(icon: Icons.science_outlined, text: 'لا توجد تقارير تكسير بعد.\nأدخل قراءات المكعبات ويُحسب الإجهاد تلقائياً.'),
        for (var i = 0; i < list.length; i++)
          Builder(builder: (_) {
            final d = list[i];
            final avg = reportAverage(d.data);
            final pass = d.n('grade') > 0 && avg >= d.n('grade');
            return Appear(
              index: i,
              child: Panel(
                padding: EdgeInsets.zero,
                child: ListTile(
                  onTap: () => context.push('/lab/reports/${d.id}'),
                  leading: IconBox(Icons.science_rounded, pass ? AppColors.success : AppColors.danger),
                  title: Text(d.s('project').isEmpty ? d.s('number') : d.s('project'), style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink)),
                  subtitle: Text('${d.s('element')} - ${labDate(d.d('testDate') ?? DateTime.now())} - رتبة ${money(d.n('grade'))}',
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(avg.toStringAsFixed(1), style: TextStyle(fontWeight: FontWeight.w800, color: pass ? AppColors.success : AppColors.danger)),
                    Text(reportStatus[d.s('status')] ?? '', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                  ]),
                ),
              ),
            );
          }),
        const SizedBox(height: 80),
      ]),
    );
  }
}

class _CubeCtl {
  _CubeCtl(CubeSample c)
      : id = TextEditingController(text: c.id),
        weight = TextEditingController(text: c.weightG == 0 ? '' : _t(c.weightG)),
        reading = TextEditingController(text: c.readingKn == 0 ? '' : _t(c.readingKn));
  final TextEditingController id, weight, reading;
  static String _t(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
  CubeSample get sample => CubeSample(id: id.text.trim(), weightG: parseNum(weight.text) ?? 0, readingKn: parseNum(reading.text) ?? 0);
  void dispose() {
    id.dispose();
    weight.dispose();
    reading.dispose();
  }
}

/// Editable cube compression test report with live calculations and the lab stamp.
class CubeReportEditorPage extends ConsumerStatefulWidget {
  const CubeReportEditorPage({super.key, this.id});
  final String? id;
  @override
  ConsumerState<CubeReportEditorPage> createState() => _CubeReportEditorPageState();
}

class _CubeReportEditorPageState extends ConsumerState<CubeReportEditorPage> {
  String? _id, _customerId;
  String _number = '', _status = 'draft';
  final _t = {
    for (final k in ['project', 'consultant', 'castBy', 'element', 'curingBy', 'curingType', 'managerTitle', 'managerName', 'remarks', 'grade', 'mixStrength', 'sideCm', 'averageOverride'])
      k: TextEditingController(),
  };
  final _cubes = <_CubeCtl>[];
  DateTime _cast = DateTime.now().subtract(const Duration(days: 28));
  DateTime _test = DateTime.now();
  bool _stamp = true, _loaded = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _id = widget.id;
  }

  @override
  void dispose() {
    for (final c in _t.values) {
      c.dispose();
    }
    for (final c in _cubes) {
      c.dispose();
    }
    super.dispose();
  }

  void _load() {
    if (_loaded) return;
    if (_id == null) {
      _loaded = true;
      final c = ref.read(companyProvider);
      _t['castBy']!.text = c?.s('nameEn').isNotEmpty == true ? c!.s('nameEn').toUpperCase() : (c?.s('legalName') ?? '');
      _t['curingBy']!.text = 'THE OWNER';
      _t['curingType']!.text = 'Submerged In Water';
      _t['managerTitle']!.text = 'QC/ Manager';
      _t['managerName']!.text = c?.s('qcManagerName') ?? '';
      _t['sideCm']!.text = '15';
      for (var i = 1; i <= 3; i++) {
        _cubes.add(_CubeCtl(CubeSample(id: '$i', weightG: 0, readingKn: 0)));
      }
      return;
    }
    final d = ref.watch(docProvider(('cubeReports', _id!))).valueOrNull;
    if (d == null) return;
    _loaded = true;
    _number = d.s('number');
    _status = d.s('status').isEmpty ? 'draft' : d.s('status');
    _customerId = d.data['customerId'] as String?;
    for (final k in _t.keys) {
      final v = d.data[k];
      _t[k]!.text = v == null ? '' : (v is num ? (v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v') : '$v');
    }
    _cast = d.d('castDate') ?? _cast;
    _test = d.d('testDate') ?? _test;
    _stamp = d.data['stamp'] != false;
    _cubes.addAll(cubesOf(d.data).map(_CubeCtl.new));
  }

  double _n(String k) => parseNum(_t[k]!.text) ?? 0;
  CubeCalc get _calc => CubeCalc(sideCm: _n('sideCm') == 0 ? 15 : _n('sideCm'));
  List<CubeSample> get _samples => [for (final c in _cubes) c.sample];
  double? get _override => _t['averageOverride']!.text.trim().isEmpty ? null : parseNum(_t['averageOverride']!.text);

  CubeReportDoc _doc() => CubeReportDoc(
        number: _number,
        testDate: _test,
        castDate: _cast,
        cubes: _samples,
        sideCm: _calc.sideCm,
        grade: _n('grade'),
        mixStrength: _n('mixStrength') == 0 ? _n('grade') : _n('mixStrength'),
        project: _t['project']!.text.trim(),
        consultant: _t['consultant']!.text.trim(),
        castBy: _t['castBy']!.text.trim(),
        element: _t['element']!.text.trim(),
        curingBy: _t['curingBy']!.text.trim(),
        curingType: _t['curingType']!.text.trim(),
        managerTitle: _t['managerTitle']!.text.trim(),
        managerName: _t['managerName']!.text.trim(),
        averageOverride: _override,
        stamp: _stamp,
        remarks: _t['remarks']!.text.trim(),
      );

  Future<void> _save({bool quiet = false}) async {
    final repo = ref.read(entityRepoProvider);
    if (_number.isEmpty) _number = repo.newNumber('CR');
    final r = _doc();
    _id = await repo.save('cubeReports', _id, {
      'number': _number,
      'status': _status,
      'customerId': _customerId,
      for (final k in ['project', 'consultant', 'castBy', 'element', 'curingBy', 'curingType', 'managerTitle', 'managerName', 'remarks']) k: _t[k]!.text.trim(),
      'grade': r.grade,
      'mixStrength': r.mixStrength,
      'sideCm': r.sideCm,
      'averageOverride': _override,
      'castDate': Timestamp.fromDate(_cast),
      'testDate': Timestamp.fromDate(_test),
      'ageDays': r.age,
      'cubes': [for (final c in r.cubes) c.toJson()],
      'average': r.average,
      'percentage': r.percentage,
      'stamp': _stamp,
    });
    if (!quiet && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ التقرير')));
    setState(() {});
  }

  Future<void> _send(ExportTarget target) async {
    final m = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await _save(quiet: true);
      final (reg, bold) = await ExportService.fonts();
      final bytes = await cubeReportPdf(_doc(), ref.read(brandingProvider), regular: reg, bold: bold);
      final f = ExportFile('Cube_Test_${_number}_${labDate(_test)}.pdf', bytes, 'application/pdf');
      final msg = await ref.read(exportServiceProvider).send(f, target, category: 'تقارير التكسير');
      if (_status != 'sent' && target == ExportTarget.share) {
        _status = 'sent';
        await ref.read(entityRepoProvider).update('cubeReports', _id!, {'status': 'sent', 'sentAt': FieldValue.serverTimestamp()});
      }
      m.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('تعذر التجهيز: $e'), backgroundColor: AppColors.danger));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String k, String label, {bool number = false, bool ltr = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: _t[k],
          textDirection: ltr ? TextDirection.ltr : null,
          keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
          onChanged: number ? (_) => setState(() {}) : null,
          decoration: InputDecoration(labelText: label),
        ),
      );

  Widget _cell(TextEditingController c, String label, {bool number = true}) => Expanded(
        child: TextField(
          controller: c,
          textAlign: TextAlign.center,
          keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: label, isDense: true),
        ),
      );

  @override
  Widget build(BuildContext context) {
    _load();
    if (!_loaded) return const NavyScaffold(title: 'تقرير تكسير', child: Center(child: CircularProgressIndicator()));
    final customers = ref.watch(docsProvider('customers')).valueOrNull ?? const <Doc>[];
    final brand = ref.watch(brandingProvider);
    final r = _doc();
    final calcAvg = _calc.average(r.cubes);
    final pass = r.grade > 0 && r.average >= r.grade;
    return NavyScaffold(
      title: _number.isEmpty ? 'تقرير تكسير جديد' : 'تقرير $_number',
      actions: [
        PopupMenuButton<String>(
          onSelected: (v) async {
            switch (v) {
              case 'drive':
                await _send(ExportTarget.drive);
              case 'cloud':
                await _send(ExportTarget.cloud);
              case 'brand':
                if (context.mounted) context.push('/company');
              default:
                _status = v;
                if (_id != null) await ref.read(entityRepoProvider).update('cubeReports', _id!, {'status': v});
                setState(() {});
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'drive', child: Text('حفظ PDF على Google Drive')),
            if (AppConfig.documentsArchive) const PopupMenuItem(value: 'cloud', child: Text('حفظ PDF في سحابة الشركة')),
            const PopupMenuItem(value: 'brand', child: Text('الشعار وختم المعمل')),
            const PopupMenuDivider(),
            for (final e in reportStatus.entries) PopupMenuItem(value: e.key, child: Text('الحالة: ${e.value}')),
          ],
        ),
      ],
      bottom: Row(children: [
        Expanded(child: POutlinedButton(onPressed: _busy ? null : _save, child: const Text('حفظ'))),
        const SizedBox(width: 10),
        Expanded(flex: 2, child: PFilledButton(onPressed: _busy ? null : () => _send(ExportTarget.share), child: Text(_busy ? 'جاري التجهيز...' : 'PDF بختم المعمل وإرسال'))),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          accent: r.grade == 0 ? AppColors.muted : (pass ? AppColors.success : AppColors.danger),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('متوسط الإجهاد', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                Text('${r.average.toStringAsFixed(1)} كجم/سم²', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.ink)),
                Text('عمر المكعبات ${r.age} يوم', style: TextStyle(color: AppColors.muted, fontSize: 12)),
              ]),
            ),
            if (r.grade > 0) Pill('${r.percentage.toStringAsFixed(1)}% ${pass ? 'مطابق' : 'غير مطابق'}', pass ? AppColors.success : AppColors.danger),
          ]),
        ),
        const SectionTitle('بيانات العينة'),
        Panel(
          child: Column(children: [
            DropdownButtonFormField<String>(
              initialValue: customers.any((c) => c.id == _customerId) ? _customerId : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'العميل (اختياري)', prefixIcon: Icon(Icons.groups_rounded)),
              items: [for (final c in customers) DropdownMenuItem(value: c.id, child: Text(c.s('name')))],
              onChanged: (v) => setState(() {
                _customerId = v;
                final c = customers.firstWhere((x) => x.id == v);
                if (_t['project']!.text.isEmpty) _t['project']!.text = c.s('project').isEmpty ? c.s('name') : c.s('project');
              }),
            ),
            const SizedBox(height: 10),
            _field('project', 'الموقع / المشروع (Site / Project)'),
            _field('consultant', 'الاستشاري (Consultant)'),
            _field('element', 'العنصر (Element)'),
            Row(children: [
              Expanded(child: _field('grade', 'رتبة الخرسانة كجم/سم²', number: true)),
              const SizedBox(width: 10),
              Expanded(child: _field('mixStrength', 'إجهاد الخلطة', number: true)),
              const SizedBox(width: 10),
              Expanded(child: _field('sideCm', 'ضلع المكعب سم', number: true)),
            ]),
            DateField(key: ValueKey('c$_cast'), label: 'تاريخ الصب (Date Of Casting)', initial: _cast, onChanged: (d) => setState(() => _cast = d)),
            DateField(key: ValueKey('t$_test'), label: 'تاريخ الاختبار (Test Date)', initial: _test, onChanged: (d) => setState(() => _test = d)),
            _field('castBy', 'Cast by', ltr: true),
            Row(children: [
              Expanded(child: _field('curingBy', 'Curing by', ltr: true)),
              const SizedBox(width: 10),
              Expanded(child: _field('curingType', 'Type of Curing', ltr: true)),
            ]),
          ]),
        ),
        SectionTitle('المكعبات (${_cubes.length}) - مساحة التحميل ${money(_calc.area)} سم²',
            trailing: TextButton.icon(
              onPressed: () => setState(() => _cubes.add(_CubeCtl(CubeSample(id: '${_cubes.length + 1}', weightG: 0, readingKn: 0)))),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('مكعب'),
            )),
        Panel(
          child: Column(children: [
            for (var i = 0; i < _cubes.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  SizedBox(width: 64, child: TextField(controller: _cubes[i].id, textAlign: TextAlign.center, decoration: const InputDecoration(labelText: 'رقم', isDense: true))),
                  const SizedBox(width: 6),
                  _cell(_cubes[i].weight, 'الوزن جم'),
                  const SizedBox(width: 6),
                  _cell(_cubes[i].reading, 'القراءة KN'),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 74,
                    child: Column(children: [
                      Text(_calc.strength(_cubes[i].sample.readingKn).toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${_calc.unitWeight(_cubes[i].sample.weightG).toStringAsFixed(2)} جم/سم³', style: TextStyle(fontSize: 10.5, color: AppColors.muted)),
                    ]),
                  ),
                  IconButton(onPressed: () => setState(() => _cubes.removeAt(i).dispose()), icon: const Icon(Icons.remove_circle_outline_rounded, color: AppColors.danger)),
                ]),
              ),
            _field('averageOverride', 'متوسط يدوي (اتركه فارغاً لاستخدام المحسوب ${calcAvg.toStringAsFixed(1)})', number: true),
            Text('الإجهاد = القراءة (KN) × 1000 ÷ 9.81 ÷ مساحة التحميل، مقرّب لأسفل لرقم عشري واحد.', style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
          ]),
        ),
        const SectionTitle('الاعتماد والختم'),
        Panel(
          child: Column(children: [
            _field('managerTitle', 'الصفة', ltr: true),
            _field('managerName', 'اسم مدير الجودة', ltr: true),
            _field('remarks', 'ملاحظات (Remarks)'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _stamp,
              onChanged: (v) => setState(() => _stamp = v),
              title: const Text('إضافة ختم المعمل'),
              subtitle: Text(
                  brand.labStamp != null ? 'سيُستخدم ختم المعمل المرفوع' : 'لا توجد صورة ختم: سيُرسم ختم "${brand.labStampText.isEmpty ? brand.name : brand.labStampText} - معمل".',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
            if (brand.labStamp != null) Image.memory(brand.labStamp!, height: 70),
          ]),
        ),
        const SizedBox(height: 12),
      ]),
    );
  }
}
