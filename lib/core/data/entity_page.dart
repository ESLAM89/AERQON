import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../export/export_service.dart';
import '../export/export_table.dart';
import '../theme/app_colors.dart';
import '../util/fmt.dart';
import '../widgets/app_widgets.dart';
import 'entity.dart';
import 'entity_repo.dart';

/// Generic list + add form driven by an [EntityDef].
class EntityPage extends ConsumerStatefulWidget {
  const EntityPage(this.def, {super.key, this.onTap, this.extra, this.canAdd = true, this.tab, this.tabs, this.onEdit, this.onDelete});
  /// When set, each row gets an edit button (financial records: a reviewed change request).
  final void Function(Doc)? onEdit;
  final void Function(Doc)? onDelete; // reviewed delete (void); the record stays, struck through
  final EntityDef def;
  final void Function(Doc)? onTap;
  final Widget? extra;
  final bool canAdd;
  final int? tab;
  final List<(String, bool Function(Doc))>? tabs;
  @override
  ConsumerState<EntityPage> createState() => _EntityPageState();
}

/// Movement lists shown one month at a time (only that month is downloaded).
const kMonthlyLists = {'expenses', 'fuel', 'maintenance', 'advances', 'adjustments'};

class _EntityPageState extends ConsumerState<EntityPage> {
  String _q = '';
  int _t = 0;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  List<Doc> _visible(List<Doc> list) {
    final def = widget.def;
    final tabs = widget.tabs;
    return list
        .where((d) => tabs == null || tabs[_t].$2(d))
        .where((d) => _q.isEmpty || '${def.titleOf(d.data)} ${def.subtitleOf(d.data)}'.contains(_q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final def = widget.def;
    final monthly = kMonthlyLists.contains(def.collection);
    final docs = monthly ? ref.watch(rangeDocsProvider(monthRange(def.collection, _month))) : ref.watch(docsProvider(def.collection));
    final tabs = widget.tabs;
    return NavyScaffold(
      title: def.title,
      scroll: false,
      tab: widget.tab,
      bottom: widget.extra,
      actions: [
        if (widget.canAdd)
          IconButton(
            tooltip: 'استيراد من Excel',
            icon: const Icon(Icons.upload_file_rounded),
            onPressed: () => context.push('/import/list-${def.collection}'),
          ),
        ExportButton(
          category: def.title,
          table: () => entityTable(def, _visible(docs.valueOrNull ?? const []),
              subtitle: [if (monthly) 'شهر ${_month.month}/${_month.year}', if (tabs != null) tabs[_t].$1].join(' - '), company: ref.read(companyProvider)?.s('legalName') ?? ''),
        ),
      ],
      child: Column(children: [
        Row(children: [
          Expanded(
            child: TextField(
              onChanged: (v) => setState(() => _q = v.trim()),
              decoration: InputDecoration(hintText: 'ابحث عن ${def.singular}...', prefixIcon: const Icon(Icons.search)),
            ),
          ),
          if (widget.canAdd) ...[
            const SizedBox(width: 10),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => showSheet(context, EntityForm(def)),
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: AppColors.blue, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
              ),
            ),
          ],
        ]),
        if (monthly) MonthSwitcher(month: _month, onChanged: (m) => setState(() => _month = m)),
        if (tabs != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _t = i),
                    child: Container(
                      margin: const EdgeInsetsDirectional.only(end: 8),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _t == i ? AppColors.blue : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _t == i ? AppColors.blue : AppColors.border),
                      ),
                      child: Text(tabs[i].$1,
                          style: TextStyle(fontWeight: FontWeight.w700, color: _t == i ? Colors.white : AppColors.ink)),
                    ),
                  ),
                ),
            ]),
          ),
        const SizedBox(height: 12),
        Expanded(
          child: docs.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(
                child: Text('$e',
                    textDirection: TextDirection.ltr, style: const TextStyle(color: AppColors.danger, fontSize: 12))),
            data: (list) {
              final f = _visible(list);
              if (f.isEmpty) {
                return EmptyState(
                    icon: def.icon,
                    text: _q.isEmpty && _t == 0
                        ? 'لا يوجد ${def.title} بعد.\nاضغط + لإضافة أول ${def.singular}.'
                        : 'لا توجد نتائج مطابقة');
              }
              return ListView.builder(
                itemCount: f.length,
                itemBuilder: (_, i) {
                  final d = f[i];
                  final sub = def.subtitleOf(d.data);
                  final tr = def.trailingOf?.call(d.data);
                  return Appear(
                    index: i,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: widget.onTap == null ? null : () => widget.onTap!(d),
                      child: Panel(
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(color: AppColors.blueTint, borderRadius: BorderRadius.circular(12)),
                            child: Icon(def.icon, color: AppColors.blue),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(d.data['voided'] == true ? '${def.titleOf(d.data)} (محذوفة)' : def.titleOf(d.data),
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                      color: AppColors.ink,
                                      decoration: d.data['voided'] == true ? TextDecoration.lineThrough : null)),
                              if (sub.isNotEmpty)
                                Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(sub, style: TextStyle(fontSize: 12, color: AppColors.muted))),
                            ]),
                          ),
                          if (tr != null)
                            Text(tr, style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.blue)),
                          if (widget.onDelete != null && d.data['voided'] != true)
                            IconButton(
                              tooltip: 'حذف',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => widget.onDelete!(d),
                              icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                            ),
                          if (widget.onEdit != null && d.data['voided'] != true)
                            IconButton(
                              tooltip: 'تعديل',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => widget.onEdit!(d),
                              icon: Icon(Icons.edit_note_rounded, color: AppColors.muted),
                            ),
                          if (widget.onTap != null) Icon(Icons.chevron_left, color: AppColors.faint),
                        ]),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}

class EntityForm extends ConsumerStatefulWidget {
  const EntityForm(this.def, {super.key});
  final EntityDef def;
  @override
  ConsumerState<EntityForm> createState() => _EntityFormState();
}

class _EntityFormState extends ConsumerState<EntityForm> {
  late final Map<String, TextEditingController> _c = {
    for (final f in widget.def.fields) f.key: TextEditingController(text: f.initial?.toString() ?? ''),
  };
  final _sel = <String, String?>{};
  final _dates = <String, DateTime>{};

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final data = <String, dynamic>{...widget.def.defaults};
    for (final f in widget.def.fields) {
      switch (f.type) {
        case FT.text:
        case FT.multiline:
          data[f.key] = _c[f.key]!.text.trim();
        case FT.number:
          data[f.key] = parseNum(_c[f.key]!.text) ?? 0;
        case FT.date:
          data[f.key] = Timestamp.fromDate(_dates[f.key] ?? DateTime.now());
        case FT.choice:
          data[f.key] = _sel[f.key] ?? '';
        case FT.ref:
          final id = _sel[f.key];
          if (id != null && id.isNotEmpty) {
            final list = ref.read(docsProvider(f.ref!)).valueOrNull ?? const <Doc>[];
            data['${f.key}Id'] = id;
            data['${f.key}Name'] = list.where((x) => x.id == id).map((x) => x.s('name')).firstOrNull ?? '';
          }
      }
    }
    await ref.read(entityRepoProvider).add(widget.def.collection, data, hook: widget.def.hook);
  }

  Widget _drop(FieldDef f, List<(String, String)> items) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          initialValue: _sel[f.key],
          isExpanded: true,
          decoration: InputDecoration(labelText: f.label),
          items: [for (final i in items) DropdownMenuItem(value: i.$1, child: Text(i.$2, overflow: TextOverflow.ellipsis))],
          onChanged: (v) => setState(() => _sel[f.key] = v),
          validator: (v) => f.required && v == null ? 'مطلوب' : null,
        ),
      );

  Widget _field(FieldDef f) {
    switch (f.type) {
      case FT.date:
        return DateField(label: f.label, onChanged: (d) => _dates[f.key] = d);
      case FT.choice:
        return _drop(f, f.options);
      case FT.ref:
        final list = ref.watch(docsProvider(f.ref!)).valueOrNull ?? const <Doc>[];
        if (!f.required && list.isEmpty) return const SizedBox.shrink();
        return _drop(f, [if (!f.required) ('', '— بدون —'), for (final d in list) (d.id, d.s('name'))]);
      default:
        return appField(_c[f.key]!, f.label,
            number: f.type == FT.number, required: f.required, lines: f.type == FT.multiline ? 3 : 1);
    }
  }

  @override
  Widget build(BuildContext context) => SheetForm(
        title: 'إضافة ${widget.def.singular}',
        onSave: _save,
        children: [for (final f in widget.def.fields) _field(f)],
      );
}

const _summable = {'amount', 'qty', 'liters', 'total', 'net', 'vat', 'openingBalance', 'baseSalary', 'balance'};

/// Export table for any [EntityDef]: one column per field, totals for money / quantity fields.
ExportTable entityTable(EntityDef def, List<Doc> docs, {String? subtitle, String company = ''}) {
  Object? cell(FieldDef f, Doc d) {
    switch (f.type) {
      case FT.text:
      case FT.multiline:
        return d.s(f.key);
      case FT.number:
        return d.n(f.key);
      case FT.date:
        return d.d(f.key);
      case FT.choice:
        final v = '${d.data[f.key] ?? ''}';
        return f.options.where((o) => o.$1 == v).map((o) => o.$2).firstOrNull ?? v;
      case FT.ref:
        return d.s('${f.key}Name');
    }
  }

  final fields = def.fields;
  final sums = [for (final f in fields) f.type == FT.number && _summable.contains(f.key)];
  final hasTotals = sums.any((x) => x);
  final rows = [
    for (final d in docs) [for (final f in fields) cell(f, d), d.s('branchName'), def.trailingOf?.call(d.data) ?? ''],
  ];
  return ExportTable(
    title: def.title,
    subtitle: subtitle,
    company: company,
    columns: [
      for (final f in fields) ExportColumn(f.label, numeric: f.type == FT.number),
      const ExportColumn('الفرع'),
      const ExportColumn('الحالة / الرصيد'),
    ],
    rows: rows,
    totals: hasTotals
        ? [
            for (var i = 0; i < fields.length; i++)
              i == 0 ? 'الإجمالي' : (sums[i] ? docs.fold<double>(0, (a, d) => a + d.n(fields[i].key)) : null),
            null,
            null,
          ]
        : null,
  );
}
