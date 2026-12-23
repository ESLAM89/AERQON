import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:aerqon/core/config/app_config.dart';
import '../../core/data/entity_repo.dart';
import '../../core/data/write_util.dart';
import '../../core/export/branded_pdf.dart';
import '../../core/export/branding_provider.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';

const quoteStatus = {'draft': 'مسودة', 'sent': 'مرسل للعميل', 'accepted': 'مقبول', 'rejected': 'مرفوض'};
Color quoteColor(String s) => switch (s) {
      'sent' => AppColors.info,
      'accepted' => AppColors.success,
      'rejected' => AppColors.danger,
      _ => AppColors.muted,
    };

/// Rows of a stored quotation; older single-line quotations are converted on the fly.
List<QuotationRow> quoteRows(Map<String, dynamic> d) {
  final rows = d['rows'] as List?;
  if (rows != null) return [for (final r in rows) QuotationRow.fromJson(r as Map)];
  if (d['strength'] != null) return [QuotationRow(numOf(d['strength']), numOf(d['cement']), numOf(d['unitPrice']))];
  return const [];
}

class QuotationsPage extends ConsumerWidget {
  const QuotationsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = [...ref.watch(docsProvider('quotations')).valueOrNull ?? const <Doc>[]]
      ..sort((a, b) => (b.d('date') ?? b.d('createdAt') ?? DateTime(2000)).compareTo(a.d('date') ?? a.d('createdAt') ?? DateTime(2000)));
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';
    return NavyScaffold(
      title: 'عروض الأسعار',
      actions: [
        ExportButton(
          category: 'عروض الأسعار',
          table: () => ExportTable(
            title: 'عروض الأسعار',
            company: company,
            columns: const [ExportColumn('الرقم'), ExportColumn('التاريخ'), ExportColumn('العميل'), ExportColumn('المشروع'), ExportColumn('البنود'), ExportColumn('الحالة')],
            rows: [
              for (final d in list)
                [
                  d.s('number'), d.d('date') ?? d.d('createdAt'), d.s('customerName'), d.s('project'),
                  quoteRows(d.data).map((r) => '${money(r.strength)}: ${money(r.price)}').join(' | '), quoteStatus[d.s('status')] ?? '',
                ],
            ],
          ),
        ),
      ],
      fab: FloatingActionButton.extended(
        onPressed: () => context.push('/quotations/new'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('عرض سعر جديد'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (list.isEmpty) const EmptyState(icon: Icons.request_quote_outlined, text: 'لا توجد عروض أسعار بعد.\nأنشئ عرضاً بأسعارك وملاحظاتك وختم الشركة.'),
        for (var i = 0; i < list.length; i++)
          Appear(
            index: i,
            child: Panel(
              padding: EdgeInsets.zero,
              child: ListTile(
                onTap: () => context.push('/quotations/${list[i].id}'),
                leading: const IconBox(Icons.request_quote_rounded, AppColors.primaryBright),
                title: Text(list[i].s('customerName').isEmpty ? 'عرض سعر عام' : list[i].s('customerName'),
                    style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink)),
                subtitle: Text(
                    [list[i].s('number'), list[i].s('project'), dateStr(list[i].data['date'] ?? list[i].data['createdAt']), '${quoteRows(list[i].data).length} بند']
                        .where((e) => e.isNotEmpty)
                        .join(' - '),
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
                trailing: Pill(quoteStatus[list[i].s('status')] ?? 'مسودة', quoteColor(list[i].s('status'))),
              ),
            ),
          ),
        const SizedBox(height: 80),
      ]),
    );
  }
}

class _RowCtl {
  _RowCtl(QuotationRow r)
      : strength = TextEditingController(text: _t(r.strength)),
        cement = TextEditingController(text: _t(r.cement)),
        price = TextEditingController(text: _t(r.price));
  final TextEditingController strength, cement, price;
  static String _t(double v) => v == 0 ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v');
  QuotationRow get row => QuotationRow(parseNum(strength.text) ?? 0, parseNum(cement.text) ?? 0, parseNum(price.text) ?? 0);
  void dispose() {
    strength.dispose();
    cement.dispose();
    price.dispose();
  }
}

/// Fully editable quotation: prices, wording, notes, signer and the electronic stamp; PDF to share / Drive / cloud.
class QuotationEditorPage extends ConsumerStatefulWidget {
  const QuotationEditorPage({super.key, this.id});
  final String? id;
  @override
  ConsumerState<QuotationEditorPage> createState() => _QuotationEditorPageState();
}

class _QuotationEditorPageState extends ConsumerState<QuotationEditorPage> {
  String? _id;
  String _number = '', _status = 'draft';
  String? _customerId;
  final _customer = TextEditingController();
  final _project = TextEditingController();
  final _title = TextEditingController(text: 'عرض أسعار توريد خرسانة');
  final _intro = TextEditingController(text: kQuotationIntro);
  final _signerTitle = TextEditingController(text: 'مدير عام الشركة');
  final _signerName = TextEditingController();
  final _validity = TextEditingController(text: '0');
  final _rows = <_RowCtl>[];
  final _notes = <TextEditingController>[];
  DateTime _date = DateTime.now();
  bool _vat = false, _stamp = true, _loaded = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _id = widget.id;
  }

  @override
  void dispose() {
    for (final c in [_customer, _project, _title, _intro, _signerTitle, _signerName, _validity, ..._notes]) {
      c.dispose();
    }
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  void _fill(Map<String, dynamic> d, {bool template = false}) {
    if (!template) {
      _number = '${d['number'] ?? ''}';
      _status = '${d['status'] ?? 'draft'}';
      _customerId = d['customerId'] as String?;
      _customer.text = '${d['customerName'] ?? ''}';
      _project.text = '${d['project'] ?? ''}';
      _date = dateOf(d['date']) ?? dateOf(d['createdAt']) ?? DateTime.now();
    }
    if (d['title'] != null) _title.text = '${d['title']}';
    if (d['intro'] != null) _intro.text = '${d['intro']}';
    if (d['signerTitle'] != null) _signerTitle.text = '${d['signerTitle']}';
    if (d['signerName'] != null) _signerName.text = '${d['signerName']}';
    _validity.text = '${(d['validityDays'] as num?)?.toInt() ?? 0}';
    _vat = d['vatIncluded'] == true;
    _stamp = d['stamp'] != false;
    final rows = quoteRows(d);
    if (rows.isNotEmpty) {
      for (final r in _rows) {
        r.dispose();
      }
      _rows
        ..clear()
        ..addAll(rows.map(_RowCtl.new));
    }
    final notes = d['notes'] as List?;
    if (notes != null) {
      _notes
        ..clear()
        ..addAll([for (final n in notes) TextEditingController(text: '$n')]);
    }
  }

  void _load() {
    if (_loaded) return;
    if (_id != null) {
      final d = ref.watch(docProvider(('quotations', _id!))).valueOrNull;
      if (d == null) return;
      _loaded = true;
      _fill(d.data);
      if (_notes.isEmpty && d.data['notes'] == null) _notes.addAll(kQuotationNotes.map((n) => TextEditingController(text: n)));
      return;
    }
    final tpl = ref.watch(docProvider(('settings', 'quotationTemplate')));
    if (tpl.isLoading && !tpl.hasValue) return;
    _loaded = true;
    _rows.addAll(const [QuotationRow(180, 250, 0), QuotationRow(200, 300, 0), QuotationRow(250, 350, 0), QuotationRow(300, 400, 0)].map(_RowCtl.new));
    _notes.addAll(kQuotationNotes.map((n) => TextEditingController(text: n)));
    _signerName.text = ref.read(companyProvider)?.s('gmName') ?? '';
    if (tpl.valueOrNull != null) _fill(tpl.valueOrNull!.data, template: true);
  }

  Map<String, dynamic> _data() {
    final rows = [for (final r in _rows) r.row].where((r) => r.strength > 0 || r.price > 0).toList();
    return {
      'number': _number,
      'status': _status,
      'customerId': _customerId,
      'customerName': _customer.text.trim(),
      'project': _project.text.trim(),
      'title': _title.text.trim(),
      'intro': _intro.text.trim(),
      'rows': [for (final r in rows) r.toJson()],
      'notes': [for (final n in _notes) if (n.text.trim().isNotEmpty) n.text.trim()],
      'vatIncluded': _vat,
      'stamp': _stamp,
      'validityDays': int.tryParse(_validity.text.trim()) ?? 0,
      'signerTitle': _signerTitle.text.trim(),
      'signerName': _signerName.text.trim(),
      'date': Timestamp.fromDate(_date),
      // summary fields used by lists / analytics
      if (rows.isNotEmpty) 'strength': rows.first.strength,
      if (rows.isNotEmpty) 'unitPrice': rows.first.price,
    };
  }

  QuotationDoc _doc() {
    final d = _data();
    return QuotationDoc(
      number: _number,
      date: _date,
      title: d['title'] as String,
      customer: d['customerName'] as String,
      project: d['project'] as String,
      intro: d['intro'] as String,
      rows: quoteRows(d),
      notes: [for (final n in d['notes'] as List) '$n'],
      vatIncluded: _vat,
      stamp: _stamp,
      validityDays: d['validityDays'] as int,
      signerTitle: d['signerTitle'] as String,
      signerName: d['signerName'] as String,
    );
  }

  Future<void> _save({bool quiet = false}) async {
    final repo = ref.read(entityRepoProvider);
    if (_number.isEmpty) _number = repo.newNumber('QT');
    _id = await repo.save('quotations', _id, _data());
    if (!quiet && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ عرض السعر')));
    setState(() {});
  }

  Future<ExportFile> _pdf() async {
    final (reg, bold) = await ExportService.fonts();
    final bytes = await quotationPdf(_doc(), ref.read(brandingProvider), regular: reg, bold: bold);
    final who = _customer.text.trim().isEmpty ? '' : '_${_customer.text.trim().replaceAll(RegExp(r'\s+'), '_')}';
    return ExportFile('عرض_سعر_$_number$who.pdf', bytes, 'application/pdf');
  }

  Future<void> _send(ExportTarget target) async {
    final m = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await _save(quiet: true);
      final f = await _pdf();
      final msg = await ref.read(exportServiceProvider).send(f, target, category: 'عروض الأسعار');
      if (_status == 'draft') {
        _status = 'sent';
        await ref.read(entityRepoProvider).update('quotations', _id!, {'status': 'sent', 'sentAt': FieldValue.serverTimestamp()});
      }
      m.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('تعذر التجهيز: $e'), backgroundColor: AppColors.danger));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveTemplate() async {
    final d = _data();
    await softWait(ref.read(entityRepoProvider).col('settings').doc('quotationTemplate').set({
      for (final k in ['title', 'intro', 'rows', 'notes', 'vatIncluded', 'stamp', 'validityDays', 'signerTitle', 'signerName']) k: d[k],
    }));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أصبح هذا العرض هو القالب الافتراضي للعروض الجديدة')));
  }

  Widget _num(TextEditingController c, String label) => Expanded(
        child: TextField(
          controller: c,
          textAlign: TextAlign.center,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: label, isDense: true),
        ),
      );

  @override
  Widget build(BuildContext context) {
    _load();
    final customers = ref.watch(docsProvider('customers')).valueOrNull ?? const <Doc>[];
    final brand = ref.watch(brandingProvider);
    if (!_loaded) return const NavyScaffold(title: 'عرض سعر', child: Center(child: CircularProgressIndicator()));
    return NavyScaffold(
      title: _number.isEmpty ? 'عرض سعر جديد' : 'عرض سعر $_number',
      actions: [
        PopupMenuButton<String>(
          onSelected: (v) async {
            switch (v) {
              case 'drive':
                await _send(ExportTarget.drive);
              case 'cloud':
                await _send(ExportTarget.cloud);
              case 'tpl':
                await _saveTemplate();
              case 'brand':
                if (context.mounted) context.push('/company');
              default:
                _status = v;
                if (_id != null) await ref.read(entityRepoProvider).update('quotations', _id!, {'status': v});
                setState(() {});
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'drive', child: Text('حفظ PDF على Google Drive')),
            if (AppConfig.documentsArchive) const PopupMenuItem(value: 'cloud', child: Text('حفظ PDF في سحابة الشركة')),
            const PopupMenuItem(value: 'tpl', child: Text('حفظ كقالب افتراضي')),
            const PopupMenuItem(value: 'brand', child: Text('الشعار والختم الإلكتروني')),
            const PopupMenuDivider(),
            for (final e in quoteStatus.entries) PopupMenuItem(value: e.key, child: Text('الحالة: ${e.value}')),
          ],
        ),
      ],
      bottom: Row(children: [
        Expanded(child: POutlinedButton(onPressed: _busy ? null : _save, child: const Text('حفظ'))),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: PFilledButton(
            onPressed: _busy ? null : () => _send(ExportTarget.share),
            child: Text(_busy ? 'جاري التجهيز...' : 'PDF وإرسال للعميل'),
          ),
        ),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_id != null) Align(alignment: AlignmentDirectional.centerStart, child: Pill(quoteStatus[_status] ?? _status, quoteColor(_status))),
        const SectionTitle('العميل'),
        Panel(
          child: Column(children: [
            DropdownButtonFormField<String>(
              initialValue: customers.any((c) => c.id == _customerId) ? _customerId : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'اختر من العملاء (اختياري)', prefixIcon: Icon(Icons.groups_rounded)),
              items: [for (final c in customers) DropdownMenuItem(value: c.id, child: Text(c.s('name')))],
              onChanged: (v) {
                final c = customers.firstWhere((x) => x.id == v);
                setState(() {
                  _customerId = v;
                  _customer.text = c.s('name');
                  if (_project.text.isEmpty) _project.text = c.s('project');
                });
              },
            ),
            const SizedBox(height: 10),
            TextField(controller: _customer, decoration: const InputDecoration(labelText: 'اسم العميل كما يظهر في العرض (السادة /)')),
            const SizedBox(height: 10),
            TextField(controller: _project, decoration: const InputDecoration(labelText: 'المشروع / الموقع')),
            const SizedBox(height: 10),
            DateField(key: ValueKey(_date), label: 'تاريخ التحرير', initial: _date, onChanged: (d) => _date = d),
          ]),
        ),
        const SectionTitle('نص العرض'),
        Panel(
          child: Column(children: [
            TextField(controller: _title, decoration: const InputDecoration(labelText: 'عنوان العرض')),
            const SizedBox(height: 10),
            TextField(controller: _intro, maxLines: 4, decoration: const InputDecoration(labelText: 'المقدمة')),
          ]),
        ),
        SectionTitle('جدول الأسعار (${_rows.length})',
            trailing: TextButton.icon(
              onPressed: () => setState(() => _rows.add(_RowCtl(const QuotationRow(0, 0, 0)))),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('صف'),
            )),
        Panel(
          child: Column(children: [
            for (var i = 0; i < _rows.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  _num(_rows[i].strength, 'إجهاد كجم/سم²'),
                  const SizedBox(width: 8),
                  _num(_rows[i].cement, 'محتوى الأسمنت'),
                  const SizedBox(width: 8),
                  _num(_rows[i].price, 'السعر (ج.م)'),
                  IconButton(
                    onPressed: () => setState(() => _rows.removeAt(i).dispose()),
                    icon: const Icon(Icons.remove_circle_outline_rounded, color: AppColors.danger),
                  ),
                ]),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _vat,
              onChanged: (v) => setState(() => _vat = v),
              title: const Text('الأسعار شاملة ضريبة القيمة المضافة'),
            ),
            TextField(
              controller: _validity,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'مدة سريان العرض بالأيام (0 = بدون)'),
            ),
          ]),
        ),
        SectionTitle('الملاحظات (${_notes.length})',
            trailing: Wrap(children: [
              TextButton(
                onPressed: () => setState(() {
                  for (final n in _notes) {
                    n.dispose();
                  }
                  _notes
                    ..clear()
                    ..addAll(kQuotationNotes.map((n) => TextEditingController(text: n)));
                }),
                child: const Text('الافتراضية'),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _notes.add(TextEditingController())),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('ملاحظة'),
              ),
            ])),
        Panel(
          child: Column(children: [
            for (var i = 0; i < _notes.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: const EdgeInsets.only(top: 14), child: Text('${i + 1}-', style: const TextStyle(fontWeight: FontWeight.w800))),
                  const SizedBox(width: 6),
                  Expanded(child: TextField(controller: _notes[i], maxLines: null, decoration: const InputDecoration(isDense: true))),
                  IconButton(
                    onPressed: () => setState(() => _notes.removeAt(i).dispose()),
                    icon: Icon(Icons.close_rounded, color: AppColors.muted),
                  ),
                ]),
              ),
          ]),
        ),
        const SectionTitle('التوقيع والختم'),
        Panel(
          child: Column(children: [
            TextField(controller: _signerTitle, decoration: const InputDecoration(labelText: 'صفة الموقّع')),
            const SizedBox(height: 10),
            TextField(controller: _signerName, decoration: const InputDecoration(labelText: 'اسم الموقّع')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _stamp,
              onChanged: (v) => setState(() => _stamp = v),
              title: const Text('إضافة الختم الإلكتروني للشركة'),
              subtitle: Text(
                  brand.companyStamp != null
                      ? 'سيُستخدم الختم المرفوع'
                      : 'لا توجد صورة ختم: سيُرسم ختم بنص "${brand.companyStampText.isEmpty ? brand.name : brand.companyStampText}". ارفع صورة الختم من بيانات الشركة.',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
            if (brand.companyStamp != null) Image.memory(brand.companyStamp!, height: 70),
          ]),
        ),
        const SizedBox(height: 12),
      ]),
    );
  }
}
