import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/data/auth_repository.dart';
import '../data/entity_repo.dart';
import '../export/export_service.dart';
import '../export/export_table.dart';
import '../theme/app_colors.dart';
import '../util/fmt.dart';
import '../widgets/app_widgets.dart';
import 'import_specs.dart';
import 'sheet_reader.dart';

ImportSpec? importSpecOf(String key) => [...kMovementSpecs, ...kListSpecs].where((s) => s.key == key).firstOrNull;

/// The list of everything that can be imported from Excel, by what the user's job may use.
class ImportHubPage extends ConsumerWidget {
  const ImportHubPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(activeRoleProvider);
    bool ok(ImportSpec s) => role?.can(s.module) ?? false;
    Widget tile(ImportSpec s) => Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const Icon(Icons.upload_file_rounded, color: AppColors.success),
        title: Text(s.title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: s.note.isEmpty ? null : Text(s.note, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
        trailing: const Icon(Icons.chevron_left_rounded),
        onTap: () => context.push('/import/${s.key}'),
      ),
    );
    return NavyScaffold(
      title: 'استيراد من Excel',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Panel(
            accent: AppColors.info,
            child: Text(
              'الترتيب الأفضل لنقل الشيتات:\n'
              '1) القوائم الأول: العملاء والموردين والخامات والمعدات والموظفين (بأرصدتهم في أول المدة).\n'
              '2) بعدين الحركات: الإنتاجية، التوريدات، الاستهلاكات، التحصيلات والمدفوعات، المصروفات، والخزينة.\n'
              'نفس الملف لو اتستورد مرتين، السطور اللي اتسجلت قبل كده مش بتتكرر.',
              style: TextStyle(height: 1.6),
            ),
          ),
          const SectionTitle('القوائم'),
          for (final s in kListSpecs.where(ok)) tile(s),
          const SectionTitle('الحركات'),
          for (final s in kMovementSpecs.where(ok)) tile(s),
        ],
      ),
    );
  }
}

/// Pick a file -> choose the sheet -> check the columns -> import.
class ImportPage extends ConsumerStatefulWidget {
  const ImportPage(this.specKey, {super.key});
  final String specKey;
  @override
  ConsumerState<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends ConsumerState<ImportPage> {
  late final ImportSpec? _spec = importSpecOf(widget.specKey);
  String _file = '';
  Map<String, List<List<String>>> _sheets = const {};
  String? _sheet;
  int _header = 0;
  final _map = <String, int?>{}; // field -> column index
  late final Map<String, bool> _opts = {for (final o in _spec?.options ?? const <ImportOption>[]) o.key: o.initial};
  final _nums = <String, TextEditingController>{};
  bool _busy = false;
  String _progress = '';
  _Result? _result;

  @override
  void dispose() {
    for (final c in _nums.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<List<String>> get _rows => _sheets[_sheet] ?? const [];
  List<String> get _cols => _rows.length > _header ? _rows[_header] : const [];

  Future<void> _pick() async {
    final f = (await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx', 'csv'])).firstOrNull;
    if (f == null) return;
    try {
      final bytes = await f.readAsBytes();
      if (bytes.length > 15 * 1024 * 1024) throw 'الملف أكبر من 15 ميجا. قسّمه لأكتر من ملف.';
      final sheets = readSheets(f.name, bytes);
      if (sheets.isEmpty) throw 'الملف فاضي';
      setState(() {
        _file = f.name;
        _sheets = sheets;
        _result = null;
      });
      _useSheet(_bestSheet(sheets));
    } catch (e) {
      _snack('تعذّر قراءة الملف. احفظه من Excel بصيغة .xlsx وجرّب تاني. ($e)');
    }
  }

  /// The sheet whose headers match this import best.
  String _bestSheet(Map<String, List<List<String>>> sheets) {
    var best = sheets.keys.first;
    var score = -1;
    for (final e in sheets.entries) {
      final (_, s) = _detectHeader(e.value);
      if (s > score) (best, score) = (e.key, s);
    }
    return best;
  }

  (int, int) _detectHeader(List<List<String>> rows) {
    var bestRow = 0, bestScore = -1;
    for (var i = 0; i < rows.length && i < 20; i++) {
      final cells = [for (final c in rows[i]) normKey(c)];
      var score = 0;
      for (final f in _spec!.fields) {
        if (cells.any((c) => c.isNotEmpty && _words(f).any((w) => c == w || c.contains(w)))) score++;
      }
      if (score > bestScore) (bestRow, bestScore) = (i, score);
    }
    return (bestRow, bestScore);
  }

  List<String> _words(ImportField f) => {normKey(f.label), for (final a in f.aliases) normKey(a)}.where((w) => w.length > 1).toList();

  void _useSheet(String name) {
    final rows = _sheets[name] ?? const [];
    final (h, _) = _detectHeader(rows);
    setState(() {
      _sheet = name;
      _header = h;
      _autoMap();
    });
  }

  /// Each field takes the column whose header is exactly one of its names, else one that contains it.
  void _autoMap() {
    _map.clear();
    final heads = [for (final c in _cols) normKey(c)];
    final used = <int>{};
    for (final exact in [true, false]) {
      for (final f in _spec!.fields) {
        if (_map[f.key] != null) continue;
        for (final w in _words(f)) {
          final i = [
            for (var j = 0; j < heads.length; j++) j,
          ].where((j) => !used.contains(j) && heads[j].isNotEmpty && (exact ? heads[j] == w : heads[j].contains(w))).firstOrNull;
          if (i != null) {
            _map[f.key] = i;
            used.add(i);
            break;
          }
        }
      }
    }
  }

  // ---------------------------------------------------------------- parsing rows

  /// Typed values of one sheet line (refs still as names), or an error.
  (Map<String, Object?>, String?) _parse(List<String> line) {
    final out = <String, Object?>{};
    for (final f in _spec!.fields) {
      final i = _map[f.key];
      final raw = i == null || i >= line.length ? '' : line[i].trim();
      Object? v;
      switch (f.type) {
        case IT.number:
          v = parseAmount(raw);
          if (raw.isNotEmpty && v == null) return (out, '${f.label}: "$raw" مش رقم');
        case IT.date:
          v = parseDate(raw);
          if (raw.isNotEmpty && v == null) return (out, '${f.label}: "$raw" مش تاريخ مفهوم');
        case IT.choice:
          if (raw.isNotEmpty) {
            final k = normKey(raw);
            v = f.choices.entries
                .where((e) => normKey(e.key) == k || e.value.any((w) => normKey(w) == k || k.contains(normKey(w))))
                .map((e) => e.key)
                .firstOrNull;
          }
        default:
          v = raw.isEmpty ? null : raw;
      }
      if (f.required && (v == null || (v is String && v.isEmpty))) return (out, 'العمود "${f.label}" فاضي');
      out[f.key] = v;
    }
    final err = _spec.validate?.call(out);
    return (out, err);
  }

  List<(int, List<String>)> get _dataLines => [
    for (var i = _header + 1; i < _rows.length; i++)
      if (!looksLikeTotal(_rows[i]) && _map.values.any((c) => c != null && c < _rows[i].length && _rows[i][c].trim().isNotEmpty)) (i, _rows[i]),
  ];

  // ---------------------------------------------------------------- import

  Future<void> _import() async {
    final spec = _spec!;
    final repo = ref.read(entityRepoProvider);
    setState(() {
      _busy = true;
      _progress = 'جاري التجهيز...';
    });
    final res = _Result();
    try {
      final ctx = ImportCtx(repo, Map.of(_opts), {for (final e in _nums.entries) e.key: parseAmount(e.value.text) ?? 0});
      // rows already imported earlier (same content) are skipped
      final done = <String>{};
      try {
        final snap = await repo.col(spec.collection).where('importKey', isGreaterThan: '').get();
        done.addAll(snap.docs.map((d) => '${d.data()['importKey']}'));
      } catch (_) {}

      final lines = _dataLines;
      DateTime? first;
      for (var n = 0; n < lines.length; n++) {
        final (rowNo, line) = lines[n];
        if (mounted && n % 5 == 0) setState(() => _progress = 'جاري الاستيراد ${n + 1} من ${lines.length}');
        final (row, err) = _parse(line);
        if (err != null) {
          res.errors.add('سطر ${rowNo + 1}: $err');
          continue;
        }
        final key = spec.rowKey(row);
        if (done.contains(key)) {
          res.skipped++;
          continue;
        }
        try {
          // names -> records (created when missing)
          for (final f in spec.fields.where((f) => f.type == IT.ref)) {
            final name = row[f.key] as String?;
            final d = name == null ? null : await ctx.find(f.ref!, name, create: f.create);
            if (d == null && f.required) throw 'مش لاقي "${name ?? ''}" في ${f.label}';
            row[f.key] = d;
          }
          await spec.write(row, ctx, {'importKey': key, 'imported': true});
          done.add(key);
          res.added++;
          final d = row['date'];
          if (d is DateTime && (first == null || d.isBefore(first))) first = d;
        } on DuplicateRow {
          res.skipped++;
        } catch (e) {
          res.errors.add('سطر ${rowNo + 1}: $e');
        }
      }

      // treasury: the balance the sheet started from, dated the day before its first line
      final opening = ctx.numbers['opening'] ?? 0;
      if (spec.key == 'treasury' && opening != 0) {
        final day = (first ?? DateTime.now()).subtract(const Duration(days: 1));
        final key = 'opening-${day.year}-${day.month}-${day.day}-$opening';
        if (!done.contains(key)) {
          await repo.addTreasury(
            isIn: opening > 0,
            statement: 'رصيد افتتاحي',
            amount: opening.abs(),
            person: '',
            date: day,
            extra: {'importKey': key, 'imported': true},
          );
          res.added++;
        }
      }
    } catch (e) {
      res.errors.add('$e');
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _result = res;
      });
    }
  }

  Future<void> _template() async {
    final spec = _spec!;
    final t = ExportTable(
      title: spec.title,
      columns: [for (final f in spec.fields) ExportColumn(f.label, numeric: f.type == IT.number)],
      rows: const [],
    );
    await ExportService.share(ExportFile('نموذج ${spec.title}.xlsx', toExcel(t), ExportFormat.excel.mime));
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    final spec = _spec;
    if (spec == null) {
      return const NavyScaffold(
        title: 'استيراد',
        child: EmptyState(icon: Icons.error_outline, text: 'نوع استيراد غير معروف'),
      );
    }
    if (!(ref.watch(activeRoleProvider)?.can(spec.module) ?? false)) {
      return const NavyScaffold(
        title: 'استيراد',
        child: EmptyState(icon: Icons.lock_outline, text: 'وظيفتك مش مسموح لها تضيف البيانات دي'),
      );
    }
    final cols = _cols;
    final lines = _sheet == null ? const <(int, List<String>)>[] : _dataLines;
    final parsed = [for (final l in lines.take(400)) _parse(l.$2)];
    final bad = parsed.where((p) => p.$2 != null).length;
    final missing = spec.fields.where((f) => f.required && _map[f.key] == null).toList();

    return NavyScaffold(
      title: 'استيراد ${spec.title}',
      actions: [IconButton(tooltip: 'نموذج Excel فاضي', icon: const Icon(Icons.description_outlined), onPressed: _template)],
      bottom: _sheet == null
          ? PFilledButton(onPressed: _busy ? null : _pick, child: const Text('اختيار ملف Excel أو CSV'))
          : PFilledButton(
              onPressed: _busy || missing.isNotEmpty || lines.isEmpty ? null : _import,
              child: Text(_busy ? _progress : 'استيراد ${lines.length} سطر'),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (spec.note.isNotEmpty)
            Panel(
              accent: AppColors.info,
              child: Text(spec.note, style: const TextStyle(height: 1.6)),
            ),
          if (_result != null) _ResultPanel(_result!),
          if (_sheet == null)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('الأعمدة اللي التطبيق بيدور عليها:', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  for (final f in spec.fields) Text('• ${f.label}${f.required ? ' (مطلوب)' : ''}', style: const TextStyle(fontSize: 13)),
                  const SizedBox(height: 8),
                  Text(
                    'أسماء الأعمدة مش لازم تبقى بالظبط كده، والتطبيق بيحاول يتعرّف عليها لوحده.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            )
          else ...[
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.insert_drive_file_outlined, size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _file,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton(onPressed: _busy ? null : _pick, child: const Text('ملف تاني')),
                    ],
                  ),
                  if (_sheets.length > 1)
                    DropdownButtonFormField<String>(
                      initialValue: _sheet,
                      decoration: const InputDecoration(labelText: 'الشيت'),
                      items: [for (final s in _sheets.keys) DropdownMenuItem(value: s, child: Text(s))],
                      onChanged: _busy ? null : (v) => v == null ? null : _useSheet(v),
                    ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    initialValue: _header,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'سطر العناوين'),
                    items: [
                      for (var i = 0; i < _rows.length && i < 20; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text('سطر ${i + 1}: ${_rows[i].where((c) => c.isNotEmpty).take(4).join(' | ')}', overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (v) => setState(() {
                            _header = v ?? 0;
                            _autoMap();
                          }),
                  ),
                ],
              ),
            ),
            const SectionTitle('ربط الأعمدة'),
            Panel(
              child: Column(
                children: [
                  for (final f in spec.fields)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: DropdownButtonFormField<int?>(
                        initialValue: _map[f.key],
                        isExpanded: true,
                        decoration: InputDecoration(labelText: '${f.label}${f.required ? ' *' : ''}'),
                        items: [
                          const DropdownMenuItem<int?>(value: null, child: Text('— مش موجود —')),
                          for (var i = 0; i < cols.length; i++)
                            if (cols[i].isNotEmpty)
                              DropdownMenuItem<int?>(
                                value: i,
                                child: Text(cols[i], overflow: TextOverflow.ellipsis),
                              ),
                        ],
                        onChanged: _busy ? null : (v) => setState(() => _map[f.key] = v),
                      ),
                    ),
                  if (missing.isNotEmpty)
                    Text('اختار عمود: ${missing.map((f) => f.label).join('، ')}', style: const TextStyle(color: AppColors.danger)),
                ],
              ),
            ),
            if (spec.options.isNotEmpty || spec.numbers.isNotEmpty) ...[
              const SectionTitle('اختيارات'),
              Panel(
                child: Column(
                  children: [
                    for (final o in spec.options)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _opts[o.key] ?? false,
                        title: Text(o.label),
                        subtitle: o.help.isEmpty ? null : Text(o.help, style: const TextStyle(fontSize: 12)),
                        onChanged: _busy ? null : (v) => setState(() => _opts[o.key] = v),
                      ),
                    for (final (k, label) in spec.numbers)
                      appField(_nums.putIfAbsent(k, TextEditingController.new), label, number: true, required: false),
                  ],
                ),
              ),
            ],
            SectionTitle('معاينة (${lines.length} سطر${bad > 0 ? ' - $bad فيهم مشكلة' : ''})'),
            for (var i = 0; i < parsed.length && i < 8; i++) _PreviewRow(spec, lines[i].$1, parsed[i]),
          ],
        ],
      ),
    );
  }
}

class _Result {
  int added = 0, skipped = 0;
  final errors = <String>[];
}

class _ResultPanel extends StatelessWidget {
  const _ResultPanel(this.r);
  final _Result r;
  @override
  Widget build(BuildContext context) => Panel(
    accent: r.errors.isEmpty ? AppColors.success : AppColors.warning,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('تم استيراد ${r.added} سطر', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        if (r.skipped > 0) Text('${r.skipped} سطر موجود قبل كده واتساب'),
        if (r.errors.isNotEmpty) ...[
          Text(
            '${r.errors.length} سطر ما اتسجلش:',
            style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700),
          ),
          for (final e in r.errors.take(30)) Text('• $e', style: const TextStyle(fontSize: 12)),
          if (r.errors.length > 30) Text('... و${r.errors.length - 30} غيرهم'),
        ],
      ],
    ),
  );
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow(this.spec, this.rowNo, this.parsed);
  final ImportSpec spec;
  final int rowNo;
  final (Map<String, Object?>, String?) parsed;
  @override
  Widget build(BuildContext context) {
    final (row, err) = parsed;
    String show(ImportField f) => switch (row[f.key]) {
      null => '',
      DateTime d => dateStr(d),
      double v => money(v),
      final v => '$v',
    };
    final parts = [
      for (final f in spec.fields)
        if (show(f).isNotEmpty) '${f.label}: ${show(f)}',
    ];
    return Panel(
      accent: err == null ? null : AppColors.danger,
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('سطر ${rowNo + 1}', style: TextStyle(fontSize: 11, color: AppColors.muted)),
          Text(parts.join('  •  '), style: const TextStyle(fontSize: 12.5)),
          if (err != null) Text(err, style: const TextStyle(fontSize: 12, color: AppColors.danger)),
        ],
      ),
    );
  }
}
