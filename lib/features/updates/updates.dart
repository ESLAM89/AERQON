import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../platform/platform_admin.dart';

/// Two kinds of updates reach the customer:
///  1. Shorebird patches (Dart code only): downloaded silently, applied on the next app start. No new install.
///  2. Full releases (new native code, packages, icons...): published by the platform owner in
///     appReleases/{id}; the app shows them here with the download link for its platform.
String get currentPlatform {
  if (kIsWeb) return 'web';
  if (Platform.isAndroid) return 'android';
  if (Platform.isIOS) return 'ios';
  if (Platform.isWindows) return 'windows';
  if (Platform.isMacOS) return 'macos';
  return 'other';
}

const kPlatformNames = {
  'android': 'أندرويد',
  'ios': 'آيفون',
  'windows': 'ويندوز',
  'macos': 'ماك',
};

class AppRelease {
  AppRelease(this.id, Map<String, dynamic> d)
    : version = '${d['version'] ?? ''}',
      build = (d['build'] as num?)?.toInt() ?? 0,
      notes = '${d['notes'] ?? ''}',
      mandatory = d['mandatory'] == true,
      date = (d['date'] as Timestamp?)?.toDate(),
      sha256 = '${d['sha256'] ?? ''}'.trim().toLowerCase(),
      urls = {
        for (final e in ((d['urls'] as Map?) ?? const {}).entries)
          '${e.key}': '${e.value}',
      };
  final String id, version, notes;
  /// Optional SHA-256 of the Windows installer: when set, the downloaded file must match it.
  final String sha256;
  final int build;
  final bool mandatory;
  final DateTime? date;
  final Map<String, String> urls;
  String? get urlHere {
    final u = (urls[currentPlatform] ?? '').trim();
    return u.isEmpty || !isTrustedDownload(u) ? null : u;
  }
}

/// Updates are only opened or downloaded from HTTPS addresses on these hosts, so a bad link in a
/// release record can never make the app download and run a program from somewhere else.
const kTrustedDownloadHosts = {
  'github.com',
  'objects.githubusercontent.com',
  'release-assets.githubusercontent.com',
  'firebasestorage.googleapis.com',
  'storage.googleapis.com',
  'apps.apple.com',
  'testflight.apple.com',
  'play.google.com',
};

bool isTrustedDownload(String url) {
  final u = Uri.tryParse(url);
  return u != null && u.scheme == 'https' && kTrustedDownloadHosts.contains(u.host.toLowerCase());
}

final packageInfoProvider = FutureProvider<PackageInfo>(
  (_) => PackageInfo.fromPlatform(),
);

/// This install's build number (the +N in pubspec `version`).
final currentBuildProvider = Provider<int>(
  (ref) =>
      int.tryParse(
        ref.watch(packageInfoProvider).valueOrNull?.buildNumber ?? '',
      ) ??
      0,
);

final releasesProvider = StreamProvider<List<AppRelease>>(
  (ref) => FirebaseFirestore.instance
      .collection('appReleases')
      .orderBy('build', descending: true)
      .limit(30)
      .snapshots()
      .map((s) => s.docs.map((d) => AppRelease(d.id, d.data())).toList())
      .handleError((Object _) {}),
);

/// Newest release for this platform that is newer than what is installed, if any.
final availableReleaseProvider = Provider<AppRelease?>((ref) {
  final cur = ref.watch(currentBuildProvider);
  if (cur == 0) return null;
  final list = ref.watch(releasesProvider).valueOrNull ?? const [];
  return list.where((r) => r.build > cur && r.urlHere != null).firstOrNull;
});

final _updater = ShorebirdUpdater();

class PatchState {
  const PatchState(this.available, this.status, this.current, this.next);
  final bool available; // running a Shorebird release build
  final UpdateStatus status;
  final int? current, next;
}

final patchStateProvider = FutureProvider<PatchState>((ref) async {
  if (!_updater.isAvailable) {
    return const PatchState(false, UpdateStatus.unavailable, null, null);
  }
  final cur = await _updater.readCurrentPatch();
  final status = await _updater.checkForUpdate();
  final next = await _updater.readNextPatch();
  return PatchState(true, status, cur?.number, next?.number);
});

/// Small banner for the home screen when something is waiting.
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rel = ref.watch(availableReleaseProvider);
    final patch = ref.watch(patchStateProvider).valueOrNull;
    final restart = patch?.status == UpdateStatus.restartRequired;
    if (rel == null && !restart) return const SizedBox.shrink();
    final color = rel?.mandatory == true ? AppColors.danger : AppColors.success;
    return Panel(
      accent: color,
      padding: EdgeInsets.zero,
      child: ListTile(
        onTap: () => context.push('/updates'),
        leading: IconBox(Icons.system_update_rounded, color, size: 38),
        title: Text(
          rel != null
              ? 'تحديث جديد ${rel.version}${rel.mandatory ? ' (مهم)' : ''}'
              : 'تحديث جاهز',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          rel != null ? 'اضغط لتنزيله' : 'اقفل التطبيق وافتحه تاني عشان يشتغل',
        ),
        trailing: const Icon(Icons.chevron_left_rounded),
      ),
    );
  }
}

class UpdatesPage extends ConsumerStatefulWidget {
  const UpdatesPage({super.key});
  @override
  ConsumerState<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends ConsumerState<UpdatesPage> {
  double? _progress;
  bool _patching = false;

  void _snack(String t, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t),
          backgroundColor: error ? AppColors.danger : null,
        ),
      );

  Future<void> _install(AppRelease r) async {
    final url = r.urlHere;
    if (url == null) return;
    if (kIsWeb || !Platform.isWindows || !url.toLowerCase().contains('.exe')) {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      return;
    }
    // Windows: download the installer, start it and close the app so it can replace the files.
    setState(() => _progress = 0);
    try {
      final res = await http.Client().send(http.Request('GET', Uri.parse(url)));
      if (res.statusCode >= 300) throw 'HTTP ${res.statusCode}';
      final total = res.contentLength ?? 0;
      final file = File(
        '${(await getTemporaryDirectory()).path}\\AERQON-Setup-${r.version.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_')}.exe',
      );
      final sink = file.openWrite();
      var got = 0;
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0 && mounted) setState(() => _progress = got / total);
      }
      await sink.close();
      if (r.sha256.isNotEmpty && sha256.convert(await file.readAsBytes()).toString() != r.sha256) {
        await file.delete();
        throw 'الملف اللي نزل مش مطابق للنسخة الأصلية (بصمة SHA-256 مختلفة)';
      }
      await Process.start(file.path, const [], mode: ProcessStartMode.detached);
      exit(0);
    } catch (e) {
      if (mounted) {
        setState(() => _progress = null);
        _snack('تعذر تنزيل التحديث: $e — هيتفتح في المتصفح', error: true);
      }
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _patch() async {
    setState(() => _patching = true);
    try {
      await _updater.update();
      ref.invalidate(patchStateProvider);
      _snack('التحديث نزل. اقفل التطبيق وافتحه تاني.');
    } catch (e) {
      _snack('تعذر تنزيل التحديث: $e', error: true);
    } finally {
      if (mounted) setState(() => _patching = false);
    }
  }

  void _restart() {
    if (!kIsWeb &&
        (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      Process.start(
        Platform.resolvedExecutable,
        const [],
        mode: ProcessStartMode.detached,
      ).then((_) => exit(0));
    } else {
      _snack('اقفل التطبيق خالص (اسحبه من التطبيقات المفتوحة) وافتحه تاني.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(packageInfoProvider).valueOrNull;
    final patch = ref.watch(patchStateProvider);
    final releases =
        ref.watch(releasesProvider).valueOrNull ?? const <AppRelease>[];
    final cur = ref.watch(currentBuildProvider);
    final avail = ref.watch(availableReleaseProvider);
    final admin = ref.watch(isPlatformAdminProvider).valueOrNull == true;
    final p = patch.valueOrNull;

    return NavyScaffold(
      title: 'التحديثات',
      fab: admin
          ? FloatingActionButton.extended(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                constraints: const BoxConstraints(maxWidth: 620),
                builder: (_) => const _PublishSheet(),
              ),
              icon: const Icon(Icons.publish_rounded),
              label: const Text('نشر تحديث'),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            child: Row(
              children: [
                const IconBox(Icons.verified_rounded, AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'النسخة الحالية: ${info?.version ?? '...'} (${info?.buildNumber ?? ''})'
                        '${p?.current == null ? '' : ' · تحديث رقم ${p!.current}'}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        AppConfig.build,
                        style: TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                      Text(
                        kPlatformNames[currentPlatform] ?? currentPlatform,
                        style: TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'افحص دلوقتي',
                  onPressed: () {
                    ref.invalidate(patchStateProvider);
                    ref.invalidate(releasesProvider);
                  },
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
          ),
          // 1) a full release for this platform
          if (avail != null)
            Panel(
              accent: avail.mandatory ? AppColors.danger : AppColors.success,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'نسخة جديدة ${avail.version}${avail.mandatory ? ' — تحديث مهم' : ''}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  if (avail.notes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(avail.notes),
                    ),
                  const SizedBox(height: 10),
                  if (_progress != null) ...[
                    LinearProgressIndicator(
                      value: _progress == 0 ? null : _progress,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'بينزّل... ${((_progress ?? 0) * 100).toStringAsFixed(0)}%',
                      textAlign: TextAlign.center,
                    ),
                  ] else
                    FilledButton.icon(
                      onPressed: () => _install(avail),
                      icon: const Icon(Icons.download_rounded),
                      label: Text(
                        currentPlatform == 'windows'
                            ? 'نزّل وثبّت التحديث'
                            : 'نزّل التحديث',
                      ),
                    ),
                ],
              ),
            ),
          // 2) Shorebird patch
          if (p != null && p.available)
            Panel(
              accent: AppColors.info,
              child: Row(
                children: [
                  const IconBox(Icons.bolt_rounded, AppColors.info, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(switch (p.status) {
                      UpdateStatus.upToDate => 'التطبيق محدّث لآخر إصلاح.',
                      UpdateStatus.outdated => 'فيه إصلاح جديد جاهز.',
                      UpdateStatus.restartRequired =>
                        'الإصلاح الجديد${p.next == null ? '' : ' رقم ${p.next}'} نزل: اقفل التطبيق وافتحه تاني.',
                      UpdateStatus.unavailable =>
                        'التحديث السريع مش متاح دلوقتي.',
                    }, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  if (p.status == UpdateStatus.outdated)
                    FilledButton(
                      onPressed: _patching ? null : _patch,
                      child: Text(_patching ? '...' : 'نزّله'),
                    )
                  else if (p.status == UpdateStatus.restartRequired)
                    FilledButton(
                      onPressed: _restart,
                      child: const Text('أعد التشغيل'),
                    ),
                ],
              ),
            )
          else if (avail == null && releases.isNotEmpty && cur > 0)
            const Panel(
              child: Text(
                '✅ عندك آخر نسخة.',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          const SectionTitle('سجل التحديثات'),
          if (releases.isEmpty)
            const EmptyState(
              icon: Icons.history_rounded,
              text: 'مفيش تحديثات منشورة لسه',
            ),
          for (final r in releases)
            Panel(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '${r.version}  ',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '(${r.build})',
                        style: TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                      const Spacer(),
                      if (r.build == cur)
                        const Chip(
                          label: Text('المثبتة'),
                          visualDensity: VisualDensity.compact,
                        ),
                      if (r.mandatory)
                        const Chip(
                          label: Text('مهم'),
                          visualDensity: VisualDensity.compact,
                        ),
                      Text(
                        r.date == null
                            ? ''
                            : DateFormat('yyyy/MM/dd', 'en_US').format(r.date!),
                        style: TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                  if (r.notes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(r.notes),
                    ),
                  if (r.urls.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'متاحة لـ: ${r.urls.keys.map((k) => kPlatformNames[k] ?? k).join('، ')}',
                        style: TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Platform owner: publish a release (version, notes, a link per platform).
class _PublishSheet extends ConsumerStatefulWidget {
  const _PublishSheet();
  @override
  ConsumerState<_PublishSheet> createState() => _PublishSheetState();
}

class _PublishSheetState extends ConsumerState<_PublishSheet> {
  final _version = TextEditingController(),
      _build = TextEditingController(),
      _notes = TextEditingController();
  final _urls = {
    for (final k in kPlatformNames.keys) k: TextEditingController(),
  };
  bool _mandatory = false, _saving = false;

  @override
  void initState() {
    super.initState();
    final info = ref.read(packageInfoProvider).valueOrNull;
    _version.text = info?.version ?? '';
    _build.text = info?.buildNumber ?? '';
  }

  @override
  void dispose() {
    for (final c in [_version, _build, _notes, ..._urls.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final build = int.tryParse(_build.text.trim());
    if (_version.text.trim().isEmpty || build == null) return;
    setState(() => _saving = true);
    try {
      await FirebaseFirestore.instance
          .collection('appReleases')
          .doc('$build')
          .set({
            'version': _version.text.trim(),
            'build': build,
            'notes': _notes.text.trim(),
            'mandatory': _mandatory,
            'urls': {
              for (final e in _urls.entries)
                if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
            },
            'date': FieldValue.serverTimestamp(),
          });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذر النشر: $e'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'نشر تحديث للعملاء',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'رقم البناء لازم يكون نفس الرقم بعد + في pubspec.yaml للنسخة الجديدة، وأكبر من اللي عند العملاء.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _version,
                    decoration: const InputDecoration(
                      labelText: 'الإصدار (مثلاً 0.4.0)',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _build,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'رقم البناء (مثلاً 4)',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notes,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'إيه الجديد (هيظهر للعميل)',
              ),
            ),
            const SizedBox(height: 10),
            for (final e in _urls.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: e.value,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: 'رابط ${kPlatformNames[e.key]} (اختياري)',
                    hintText: 'https://...',
                  ),
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _mandatory,
              onChanged: (v) => setState(() => _mandatory = v),
              title: const Text('تحديث مهم (يظهر باللون الأحمر)'),
            ),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.publish_rounded),
              label: Text(_saving ? 'بينشر...' : 'انشر'),
            ),
          ],
        ),
      ),
    ),
  );
}
