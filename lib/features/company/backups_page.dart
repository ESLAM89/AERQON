import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/archive/blob_store.dart';
import '../../core/backup/backup_codec.dart';
import '../../core/backup/backup_service.dart';
import '../../core/data/entity_repo.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';

String _when(DateTime? d) =>
    d == null ? '' : DateFormat('yyyy/MM/dd  HH:mm', 'en_US').format(d);
String _kb(num bytes) => bytes >= 1024 * 1024
    ? '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB'
    : '${(bytes / 1024).toStringAsFixed(0)} KB';

/// Arabic names of the backed-up collections, for the restore preview.
const _colNames = <String, String>{
  'pours': 'الصبات',
  'tickets': 'البونات',
  'customers': 'العملاء',
  'customerPayments': 'تحصيلات العملاء',
  'suppliers': 'الموردين',
  'supplierPayments': 'مدفوعات الموردين',
  'purchases': 'التوريدات',
  'materials': 'الخامات',
  'materialIssues': 'صرف الخامات',
  'stockAdjustments': 'تسويات المخزن',
  'stockCounts': 'الجرد',
  'treasury': 'الخزينة',
  'meta': 'إعدادات العدادات',
  'expenses': 'المصروفات',
  'cheques': 'الشيكات',
  'bankAccounts': 'الحسابات البنكية',
  'bankTx': 'حركات البنوك',
  'bankStatementLines': 'كشوف البنوك',
  'invoices': 'الفواتير',
  'quotations': 'عروض الأسعار',
  'equipment': 'المعدات',
  'fuel': 'السولار',
  'maintenance': 'الصيانة',
  'employees': 'العاملين',
  'attendance': 'الحضور',
  'leaves': 'الإجازات',
  'advances': 'السلف',
  'adjustments': 'الإضافات والخصومات',
  'salaryPayments': 'الرواتب',
  'concreteTests': 'فحوصات المكعبات',
  'mixDesigns': 'الخلطات',
  'cubeReports': 'تقارير التكسير',
  'pumpBookings': 'حجوزات المضخات',
  'recommendations': 'التوصيات',
  'documents': 'فهرس الأرشيف',
  'dailyCosts': 'التكاليف اليومية',
  'journal': 'القيود',
  'batches': 'تقارير محطة الخلط',
  'partnerStations': 'المحطات الشريكة',
  'concreteExchange': 'تبادل الخرسانة',
  'settings': 'الإعدادات',
  'branches': 'الفروع',
  'attachments': 'المرفقات',
  'workOrders': 'أوامر التشغيل',
  'changeRequests': 'طلبات التعديل',
};

/// Dated backups: make one now (device + company cloud), list them by date, restore any of them.
class BackupsPage extends ConsumerStatefulWidget {
  const BackupsPage({super.key});
  @override
  ConsumerState<BackupsPage> createState() => _BackupsPageState();
}

class _BackupsPageState extends ConsumerState<BackupsPage> {
  bool _cloud = true;
  String? _busy; // progress text while working
  late Future<List<File>> _local = localBackups();

  void _snack(String t, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t),
          backgroundColor: error ? AppColors.danger : null,
        ),
      );

  Future<void> _make() async {
    final tenant = ref.read(selectedTenantProvider);
    final repo = ref.read(entityRepoProvider);
    if (tenant == null) return;
    setState(() => _busy = 'بيجهّز النسخة...');
    try {
      final r = await createBackup(
        tenantId: tenant.tenantId,
        stationName: tenant.stationName,
        uid: repo.uid,
        userName: repo.userName,
        cloud: _cloud,
        onStep: (c) {
          if (mounted) {
            setState(
              () => _busy = c == 'cloud'
                  ? 'بيرفع النسخة على سحابة الشركة...'
                  : 'بيقرأ: ${_colNames[c] ?? c}',
            );
          }
        },
      );
      if (!mounted) return;
      setState(() => _local = localBackups());
      _snack(
        r.cloudError == null
            ? 'اتعملت نسخة ${_when(r.at)}: ${r.total} سجل (${_kb(r.bytes.length)})'
            : 'اتحفظت على الجهاز بس، والسحابة رفضت: ${r.cloudError}',
        error: r.cloudError != null,
      );
    } catch (e) {
      _snack('تعذر عمل النسخة: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _share(String name, Uint8List bytes) async {
    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, name: name)],
          fileNameOverrides: [name],
        ),
      );
    } else {
      await openBytes(name, bytes, 'application/gzip');
    }
  }

  Future<void> _fromFile() async {
    final f = (await FilePicker.pickFiles(type: FileType.any)).firstOrNull;
    if (f == null) return;
    await _restore(await f.readAsBytes());
  }

  Future<void> _restore(Uint8List bytes) async {
    final BackupFile b;
    try {
      b = decodeBackup(bytes);
    } catch (e) {
      _snack('$e', error: true);
      return;
    }
    if (!mounted) return;
    final tenant = ref.read(selectedTenantProvider);
    final choice = await showModalBottomSheet<RestoreMode>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (_) => _RestoreSheet(
        backup: b,
        otherCompany: b.tenantId.isNotEmpty && b.tenantId != tenant?.tenantId,
      ),
    );
    if (choice == null || tenant == null || !mounted) return;
    setState(() => _busy = 'بيسترجع...');
    try {
      final r = await restoreBackup(
        tenantId: tenant.tenantId,
        backup: b,
        mode: choice,
        onProgress: (c, done, total) {
          if (mounted) {
            setState(
              () => _busy = 'بيسترجع ${_colNames[c] ?? c}: $done / $total',
            );
          }
        },
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('تم الاسترجاع'),
          content: Text(
            [
              'اترجع: ${r.written} سجل',
              if (r.skipped > 0) 'موجود أصلاً ومتلمسش: ${r.skipped}',
              if (r.failed > 0)
                'مرفوض (${r.failed}) في: ${r.failedCollections.map((c) => _colNames[c] ?? c).join('، ')}\n'
                    'غالباً صلاحية وظيفتك مش بتسمح بتعديل الأقسام دي (البونات مثلاً ما بتتعدلش بعد تسجيلها).',
            ].join('\n'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('تمام'),
            ),
          ],
        ),
      );
    } catch (e) {
      _snack('تعذر الاسترجاع: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tenant = ref.watch(selectedTenantProvider);
    final cloud =
        [...ref.watch(docsProvider('backups')).valueOrNull ?? const <Doc>[]]
          ..sort(
            (a, b) => (b.d('takenAt') ?? DateTime(0)).compareTo(
              a.d('takenAt') ?? DateTime(0),
            ),
          );
    final busy = _busy != null;
    return NavyScaffold(
      title: 'النسخ الاحتياطية',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            accent: AppColors.success,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'نسخة من كل بيانات ${tenant?.stationName ?? 'الشركة'} بتاريخ وساعة عملها. تقدر ترجع لأي نسخة منهم في أي وقت.',
                  style: TextStyle(color: AppColors.muted),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _cloud,
                  onChanged: busy ? null : (v) => setState(() => _cloud = v),
                  title: const Text(
                    'احفظها كمان في سحابة الشركة',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'تلاقيها من أي جهاز حتى لو الجهاز ده ضاع',
                  ),
                ),
                FilledButton.icon(
                  onPressed: busy ? null : _make,
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.backup_rounded),
                  label: Text(_busy ?? 'اعمل نسخة احتياطية دلوقتي'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: busy ? null : _fromFile,
                  icon: const Icon(Icons.restore_page_rounded),
                  label: const Text('استرجاع من ملف (واتساب / Drive / فلاشة)'),
                ),
              ],
            ),
          ),
          SectionTitle('على سحابة الشركة (${cloud.length})'),
          if (cloud.isEmpty)
            const EmptyState(
              icon: Icons.cloud_off_rounded,
              text: 'لسه مفيش نسخ على السحابة',
            ),
          for (final d in cloud)
            _BackupTile(
              icon: Icons.cloud_done_rounded,
              color: AppColors.info,
              title: _when(d.d('takenAt')),
              sub:
                  '${d.n('total').toInt()} سجل · ${_kb(d.n('size'))}${d.s('createdByName').isEmpty ? '' : ' · ${d.s('createdByName')}'}',
              busy: busy,
              onRestore: () async {
                setState(() => _busy = 'بينزّل النسخة...');
                try {
                  final bytes = await downloadCloudBackup(
                    tenant!.tenantId,
                    d.id,
                    d.n('chunks').toInt(),
                  );
                  setState(() => _busy = null);
                  await _restore(bytes);
                } catch (e) {
                  setState(() => _busy = null);
                  _snack('تعذر تنزيل النسخة: $e', error: true);
                }
              },
              onShare: () async {
                final bytes = await downloadCloudBackup(
                  tenant!.tenantId,
                  d.id,
                  d.n('chunks').toInt(),
                );
                await _share(d.s('name'), bytes);
              },
            ),
          if (!kIsWeb) ...[
            const SectionTitle('على الجهاز ده'),
            FutureBuilder<List<File>>(
              future: _local,
              builder: (_, s) {
                final files = s.data ?? const <File>[];
                if (files.isEmpty) {
                  return const EmptyState(
                    icon: Icons.phone_android_rounded,
                    text: 'لسه مفيش نسخ على الجهاز ده',
                  );
                }
                return Column(
                  children: [
                    for (final f in files)
                      _BackupTile(
                        icon: Icons.sd_storage_rounded,
                        color: AppColors.success,
                        title: _stampOf(f.path),
                        sub: _kb(f.lengthSync()),
                        busy: busy,
                        onRestore: () async => _restore(await f.readAsBytes()),
                        onShare: () async => _share(
                          f.uri.pathSegments.last,
                          await f.readAsBytes(),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// "aerqon_backup_2026-12-18_14-05.json.gz" -> "2026/12/18  14:05"
String _stampOf(String path) {
  final m = RegExp(
    r'aerqon_backup_(\d{4})-(\d{2})-(\d{2})(?:_(\d{2})-(\d{2}))?',
  ).firstMatch(path);
  if (m == null) return path.split(RegExp(r'[\\/]')).last;
  return '${m[1]}/${m[2]}/${m[3]}${m[4] == null ? '' : '  ${m[4]}:${m[5]}'}';
}

class _BackupTile extends StatelessWidget {
  const _BackupTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.sub,
    required this.busy,
    required this.onRestore,
    required this.onShare,
  });
  final IconData icon;
  final Color color;
  final String title, sub;
  final bool busy;
  final VoidCallback onRestore, onShare;
  @override
  Widget build(BuildContext context) => Panel(
    padding: EdgeInsets.zero,
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      leading: IconBox(icon, color, size: 38),
      title: Text(
        title,
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.right,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        sub,
        style: TextStyle(fontSize: 12, color: AppColors.muted),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'تنزيل / مشاركة',
            onPressed: busy ? null : onShare,
            icon: const Icon(Icons.ios_share_rounded),
          ),
          TextButton(
            onPressed: busy ? null : onRestore,
            child: const Text('استرجاع'),
          ),
        ],
      ),
    ),
  );
}

class _RestoreSheet extends StatefulWidget {
  const _RestoreSheet({required this.backup, required this.otherCompany});
  final BackupFile backup;
  final bool otherCompany;
  @override
  State<_RestoreSheet> createState() => _RestoreSheetState();
}

class _RestoreSheetState extends State<_RestoreSheet> {
  RestoreMode _mode = RestoreMode.missing;
  @override
  Widget build(BuildContext context) {
    final b = widget.backup;
    final counts = b.counts.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'استرجاع نسخة احتياطية',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                '${b.station} · بتاريخ ${_when(b.exportedAt)} · ${b.total} سجل',
                style: TextStyle(color: AppColors.muted),
              ),
              if (widget.otherCompany)
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    '⚠️ النسخة دي من شركة تانية غير الشركة المفتوحة دلوقتي. لو كمّلت، البيانات هتتضاف للشركة الحالية.',
                    style: TextStyle(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final e in counts)
                    Chip(
                      label: Text('${_colNames[e.key] ?? e.key}: ${e.value}'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              RadioGroup<RestoreMode>(
                groupValue: _mode,
                onChanged: (v) => setState(() => _mode = v ?? _mode),
                child: Column(
                  children: [
                    for (final m in RestoreMode.values)
                      RadioListTile<RestoreMode>(
                        contentPadding: EdgeInsets.zero,
                        value: m,
                        title: Text(
                          m.label,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(m.desc),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'مفيش أي سجل بيتمسح أثناء الاسترجاع.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context, _mode),
                icon: const Icon(Icons.restore_rounded),
                label: const Text('استرجع'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
