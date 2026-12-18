import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File, Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/entity_repo.dart';
import '../../core/data/write_util.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import 'domain/batch_report.dart';

/// Batches loaded on one day, by their real loading time.
final batchesOfDayProvider = StreamProvider.family<List<Doc>, String>((ref, day) {
  final repo = ref.watch(entityRepoProvider);
  final d = DateTime.parse(day);
  return repo
      .col('batches')
      .where('time', isGreaterThanOrEqualTo: Timestamp.fromDate(d))
      .where('time', isLessThan: Timestamp.fromDate(d.add(const Duration(days: 1))))
      .snapshots()
      .map((s) => [for (final x in s.docs) Doc(x.id, x.data())]..sort((a, b) => (a.d('time') ?? d).compareTo(b.d('time') ?? d)));
});

List<List<String>> _rowsOf(String name, List<int> bytes) {
  final ext = name.split('.').last.toLowerCase();
  if (ext == 'xlsx') return excelRows(bytes, withTime: true);
  var text = utf8.decode(bytes, allowMalformed: true);
  if (ext == 'txt' && !text.contains(',') && !text.contains(';')) {
    text = text.replaceAll('\t', ','); // tab-separated plant exports
  }
  return parseCsv(text);
}

/// Uploads the batches of a report file to the current station. Batches already uploaded are skipped
/// (same key), so the same or an overlapping file can be sent again safely. Returns (new, already there).
Future<(int, int)> uploadBatches(WidgetRef ref, List<BatchRow> rows, String fileName) async {
  final repo = ref.read(entityRepoProvider);
  final user = ref.read(authStateProvider).valueOrNull;
  final col = repo.col('batches');
  // check which keys exist, in groups of 30 (Firestore whereIn limit)
  final keys = {for (final r in rows) r.key: r};
  final existing = <String>{};
  final ids = keys.keys.toList();
  for (var i = 0; i < ids.length; i += 30) {
    final part = ids.sublist(i, i + 30 > ids.length ? ids.length : i + 30);
    try {
      final s = await col.where(FieldPath.documentId, whereIn: part).get().timeout(const Duration(seconds: 8));
      existing.addAll(s.docs.map((d) => d.id));
    } catch (_) {
      // offline: write anyway, the fixed ids keep it free of duplicates
    }
  }
  final fresh = [for (final e in keys.entries) if (!existing.contains(e.key)) e];
  for (var i = 0; i < fresh.length; i += 400) {
    final b = FirebaseFirestore.instance.batch();
    for (final e in fresh.skip(i).take(400)) {
      final m = e.value.toMap();
      b.set(col.doc(e.key), {
        ...m,
        'time': Timestamp.fromDate(e.value.time),
        'file': fileName,
        'uploadedBy': user?.uid ?? '',
        'uploadedByName': (user?.displayName ?? '').trim().isNotEmpty ? user!.displayName!.trim() : (user?.email ?? ''),
        'uploadedAt': FieldValue.serverTimestamp(),
      });
    }
    await softWait(b.commit());
  }
  return (fresh.length, existing.length);
}

class BatchingPage extends ConsumerStatefulWidget {
  const BatchingPage({super.key});
  @override
  ConsumerState<BatchingPage> createState() => _BatchingPageState();
}

class _BatchingPageState extends ConsumerState<BatchingPage> {
  DateTime _day = DateTime.now();
  bool _busy = false;

  // folder watching (Windows / Mac / Linux plant computer)
  static const _kFolder = 'batching.folder', _kSeen = 'batching.seen';
  String? _folder;
  Timer? _timer;
  String _watchStatus = '';
  bool get _desktop => !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  @override
  void initState() {
    super.initState();
    if (_desktop) _restoreWatch();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _prefKey => '${ref.read(entityRepoProvider).tenantId}.$_kFolder';

  Future<void> _restoreWatch() async {
    try {
      final p = await SharedPreferences.getInstance();
      final f = p.getString(_prefKey);
      if (f != null && f.isNotEmpty && mounted) _startWatch(f);
    } catch (_) {}
  }

  void _startWatch(String folder) {
    _timer?.cancel();
    setState(() {
      _folder = folder;
      _watchStatus = 'بيراقب المجلد…';
    });
    _scan();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _scan());
  }

  Future<void> _stopWatch() async {
    _timer?.cancel();
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_prefKey);
    } catch (_) {}
    setState(() {
      _folder = null;
      _watchStatus = '';
    });
  }

  Future<void> _pickFolder() async {
    // a real folder path is needed to read the plant's files on the desktop
    // ignore: deprecated_member_use
    final f = await FilePicker.getDirectoryPath(dialogTitle: 'اختر مجلد تقارير برنامج المحطة');
    if (f == null) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_prefKey, f);
    } catch (_) {}
    _startWatch(f);
  }

  /// Reads report files that are new or changed since the last scan and uploads their batches.
  Future<void> _scan() async {
    final folder = _folder;
    if (folder == null || _busy) return;
    try {
      final p = await SharedPreferences.getInstance();
      final seenKey = '${ref.read(entityRepoProvider).tenantId}.$_kSeen';
      final seen = Map<String, dynamic>.from(jsonDecode(p.getString(seenKey) ?? '{}') as Map);
      final files = Directory(folder)
          .listSync()
          .whereType<File>()
          .where((f) => RegExp(r'\.(csv|xlsx|txt)$', caseSensitive: false).hasMatch(f.path))
          .toList();
      var added = 0;
      for (final f in files) {
        final stamp = '${f.lastModifiedSync().millisecondsSinceEpoch}:${f.lengthSync()}';
        if (seen[f.path] == stamp) continue;
        final parsed = parseBatchReport(_rowsOf(f.path, await f.readAsBytes()));
        if (parsed.rows.isNotEmpty) {
          final (n, _) = await uploadBatches(ref, parsed.rows, f.uri.pathSegments.last);
          added += n;
        }
        seen[f.path] = stamp;
      }
      await p.setString(seenKey, jsonEncode(seen));
      if (mounted) setState(() => _watchStatus = 'آخر فحص ${timeStr(DateTime.now())}${added > 0 ? ' - اترفع $added باتش جديد' : ' - لا جديد'}');
    } catch (e) {
      if (mounted) setState(() => _watchStatus = 'تعذّر قراءة المجلد: $e');
    }
  }

  Future<void> _uploadFile() async {
    final m = ScaffoldMessenger.of(context);
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['csv', 'xlsx', 'txt']);
    final file = picked.firstOrNull;
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final parsed = parseBatchReport(_rowsOf(file.name, bytes));
    if (!mounted) return;
    if (parsed.rows.isEmpty) {
      m.showSnackBar(const SnackBar(
          content: Text('لم يتم التعرف على باتشات في الملف. لازم يكون فيه عمود للتاريخ/الوقت وعمود للكمية أو الخلطة أو رقم الباتش.'),
          backgroundColor: AppColors.danger));
      return;
    }
    final first = parsed.rows.map((r) => r.time).reduce((a, b) => a.isBefore(b) ? a : b);
    final last = parsed.rows.map((r) => r.time).reduce((a, b) => a.isAfter(b) ? a : b);
    final qty = parsed.rows.fold<double>(0, (a, r) => a + r.qty);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رفع تقرير المحطة'),
        content: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('${parsed.rows.length} باتش - ${money(qty)} م³', style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('من ${dateStr(first)} ${timeStr(first)} إلى ${dateStr(last)} ${timeStr(last)}'),
            if (parsed.skipped > 0) Text('تم تجاهل ${parsed.skipped} سطر بدون وقت (إجماليات أو عناوين).', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 8),
            const Text('الأعمدة اللي اتفهمت:', style: TextStyle(fontWeight: FontWeight.w700)),
            for (final e in parsed.columns.entries) Text('• ${e.key}: ${e.value}', style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 8),
            Text('الباتشات المرفوعة قبل كده مش هتتكرر.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('رفع')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final (n, old) = await uploadBatches(ref, parsed.rows, file.name);
      m.showSnackBar(SnackBar(content: Text('اترفع $n باتش جديد${old > 0 ? ' ($old كانوا مرفوعين قبل كده)' : ''}')));
      setState(() => _day = last);
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('$e'), backgroundColor: AppColors.danger));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final day = dayKey(_day);
    final list = ref.watch(batchesOfDayProvider(day)).valueOrNull ?? const <Doc>[];
    // tickets of the day before to the day after (a batch can be loaded around midnight)
    final tickets = {
      for (final t in ref.watch(rangeDocsProvider(('tickets', DateTime(_day.year, _day.month, _day.day - 1).millisecondsSinceEpoch,
                  DateTime(_day.year, _day.month, _day.day + 2).millisecondsSinceEpoch))).valueOrNull ??
          const <Doc>[])
        t.s('ticketNo'): t
    };
    final qty = list.fold<double>(0, (a, b) => a + b.n('qty'));
    final mats = <String, double>{};
    for (final b in list) {
      for (final e in ((b.data['materials'] as Map?) ?? const {}).entries) {
        mats['${e.key}'] = (mats['${e.key}'] ?? 0) + numOf(e.value);
      }
    }
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';
    return NavyScaffold(
      title: 'تقارير محطة الخلط (الباتشات)',
      actions: [
        ExportButton(
          category: 'الإنتاج',
          table: () => ExportTable(
            title: 'باتشات المحطة ${dateStr(_day)}',
            company: company,
            columns: [
              const ExportColumn('الوقت'), const ExportColumn('رقم الباتش'), const ExportColumn('البون'), const ExportColumn('العميل'),
              const ExportColumn('الخلطة'), const ExportColumn('الكمية م³', numeric: true), const ExportColumn('العربية'), const ExportColumn('السائق'),
              for (final k in mats.keys) ExportColumn(k, numeric: true),
            ],
            rows: [
              for (final b in list)
                [
                  timeStr(b.d('time')), b.s('batchNo'), b.s('ticketNo'), b.s('customer'), b.s('recipe'), b.n('qty'), b.s('truck'), b.s('driver'),
                  for (final k in mats.keys) numOf(((b.data['materials'] as Map?) ?? const {})[k]),
                ],
            ],
            totals: ['', '', '', '', 'الإجمالي', qty, '', '', for (final v in mats.values) v],
          ),
        ),
      ],
      bottom: PFilledButton(
        onPressed: _busy ? null : _uploadFile,
        child: Text(_busy ? 'جاري الرفع…' : 'رفع ملف تقرير المحطة (CSV / Excel)'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_desktop)
          Panel(
            accent: _folder == null ? AppColors.warning : AppColors.success,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(_folder == null ? Icons.folder_off_rounded : Icons.sync_rounded, color: _folder == null ? AppColors.warning : AppColors.success),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(_folder == null ? 'الرفع التلقائي من جهاز المحطة متوقف' : 'رفع تلقائي من: $_folder',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ]),
              if (_watchStatus.isNotEmpty) Text(_watchStatus, style: TextStyle(fontSize: 12, color: AppColors.muted)),
              Text('اختار المجلد اللي برنامج المحطة بيحفظ فيه التقارير. كل دقيقة الأبلكيشن بيقرأ الملفات الجديدة ويرفعها لحساب المحطة دي بس.',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 6),
              Row(children: [
                TextButton.icon(onPressed: _pickFolder, icon: const Icon(Icons.folder_open_rounded), label: Text(_folder == null ? 'اختيار المجلد' : 'تغيير المجلد')),
                if (_folder != null) TextButton.icon(onPressed: _scan, icon: const Icon(Icons.refresh_rounded), label: const Text('افحص الآن')),
                if (_folder != null)
                  TextButton.icon(onPressed: _stopWatch, icon: const Icon(Icons.stop_circle_outlined, color: AppColors.danger), label: const Text('إيقاف')),
              ]),
            ]),
          ),
        Row(children: [
          IconButton(onPressed: () => setState(() => _day = _day.subtract(const Duration(days: 1))), icon: const Icon(Icons.chevron_right)),
          Expanded(child: Text(dateStr(_day), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          IconButton(onPressed: () => setState(() => _day = _day.add(const Duration(days: 1))), icon: const Icon(Icons.chevron_left)),
        ]),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${list.length} باتش - ${money(qty)} م³', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            for (final e in mats.entries) Text('${e.key}: ${money(e.value)}', style: const TextStyle(fontSize: 12.5)),
          ]),
        ),
        if (list.isEmpty) const EmptyState(icon: Icons.precision_manufacturing_rounded, text: 'مفيش باتشات مرفوعة في اليوم ده'),
        for (final b in list)
          Panel(
            accent: tickets.containsKey(b.s('ticketNo')) ? AppColors.success : AppColors.navy,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 64,
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(color: AppColors.navy.withValues(alpha: .08), borderRadius: BorderRadius.circular(10)),
                child: Text(timeStr(b.d('time')), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                      [if (b.s('batchNo').isNotEmpty) 'باتش ${b.s('batchNo')}', if (b.s('recipe').isNotEmpty) b.s('recipe'), '${money(b.n('qty'))} م³'].join(' - '),
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(
                      [
                        if (b.s('customer').isNotEmpty) b.s('customer'),
                        if (b.s('truck').isNotEmpty) 'عربية ${b.s('truck')}',
                        if (b.s('driver').isNotEmpty) b.s('driver'),
                        if (b.s('ticketNo').isNotEmpty) tickets.containsKey(b.s('ticketNo')) ? 'مطابق لبون ${b.s('ticketNo')} ✓' : 'بون ${b.s('ticketNo')}',
                      ].join(' - '),
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  if (((b.data['materials'] as Map?) ?? const {}).isNotEmpty)
                    Text(((b.data['materials'] as Map).entries.map((e) => '${e.key} ${money(numOf(e.value))}')).join(' · '),
                        style: TextStyle(fontSize: 11, color: AppColors.muted)),
                ]),
              ),
            ]),
          ),
        const SizedBox(height: 20),
      ]),
    );
  }
}
