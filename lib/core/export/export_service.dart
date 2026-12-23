import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../features/auth/data/auth_repository.dart';
import '../archive/blob_store.dart';
import '../config/app_config.dart';
import '../data/entity_repo.dart';
import '../theme/app_colors.dart';
import 'export_table.dart';

enum ExportTarget {
  share('مشاركة / حفظ على الجهاز', Icons.ios_share_rounded),
  drive('حفظ على Google Drive', Icons.add_to_drive_rounded),
  cloud('حفظ في سحابة الشركة (AERQON)', Icons.cloud_upload_rounded);

  const ExportTarget(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// A generated file ready to be sent somewhere.
class ExportFile {
  const ExportFile(this.name, this.bytes, this.mime);
  final String name, mime;
  final Uint8List bytes;
}

class ExportService {
  ExportService(this.tenantId, this.uid);
  final String tenantId, uid;

  static ByteData? _regular, _bold;
  static Future<(ByteData, ByteData)> fonts() async {
    _regular ??= await rootBundle.load('assets/fonts/Cairo-400.ttf');
    _bold ??= await rootBundle.load('assets/fonts/Cairo-700.ttf');
    return (_regular!, _bold!);
  }

  static Future<ExportFile> build(ExportTable t, ExportFormat f) async {
    final name = '${t.fileStem}.${f.ext}';
    switch (f) {
      case ExportFormat.excel:
        return ExportFile(name, toExcel(t), f.mime);
      case ExportFormat.csv:
        return ExportFile(name, toCsv(t), f.mime);
      case ExportFormat.pdf:
        final (r, b) = await fonts();
        return ExportFile(name, await toPdf(t, regular: r, bold: b), f.mime);
    }
  }

  /// Returns a short Arabic confirmation for the snackbar.
  Future<String> send(ExportFile f, ExportTarget target, {String category = 'تقارير'}) async {
    switch (target) {
      case ExportTarget.share:
        await share(f);
        return 'تم تجهيز الملف ${f.name}';
      case ExportTarget.drive:
        await uploadToDrive(f);
        return 'تم الحفظ في مجلد AERQON على Google Drive';
      case ExportTarget.cloud:
        await uploadToCloud(f, category: category);
        return 'تم الحفظ في أرشيف الشركة السحابي';
    }
  }

  static Future<void> share(ExportFile f) async {
    if (kIsWeb) {
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(f.bytes, name: f.name, mimeType: f.mime)], fileNameOverrides: [f.name]));
      return;
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${f.name}');
    await file.writeAsBytes(f.bytes);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: f.mime)], subject: f.name));
  }

  static const _driveScope = 'https://www.googleapis.com/auth/drive.file';

  /// Uploads into an "AERQON" folder of the user's own Drive (drive.file scope: the app only sees
  /// files it created). Returns the web link of the file.
  Future<String?> uploadToDrive(ExportFile f) async {
    if (kIsWeb) throw 'الحفظ المباشر على Drive متاح من تطبيق الموبايل. استخدم (مشاركة) من المتصفح.';
    final gs = GoogleSignIn(scopes: const [_driveScope]);
    var acc = await gs.signInSilently();
    acc ??= await gs.signIn();
    if (acc == null) throw 'تم إلغاء تسجيل الدخول إلى Google';
    if (!await gs.requestScopes(const [_driveScope])) throw 'لم يتم منح صلاحية Google Drive';
    final headers = await acc.authHeaders;
    final folderId = await _driveFolder(headers);
    final boundary = 'aerqon${DateTime.now().microsecondsSinceEpoch}';
    final meta = jsonEncode({'name': f.name, 'parents': [folderId]});
    final body = BytesBuilder()
      ..add(utf8.encode('--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'))
      ..add(utf8.encode('--$boundary\r\nContent-Type: ${f.mime}\r\n\r\n'))
      ..add(f.bytes)
      ..add(utf8.encode('\r\n--$boundary--'));
    final res = await http.post(
      Uri.parse('https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id,webViewLink'),
      headers: {...headers, 'Content-Type': 'multipart/related; boundary=$boundary'},
      body: body.toBytes(),
    );
    if (res.statusCode >= 300) throw 'فشل الرفع إلى Drive (${res.statusCode})';
    return (jsonDecode(res.body) as Map)['webViewLink'] as String?;
  }

  Future<String> _driveFolder(Map<String, String> headers) async {
    final q = Uri.encodeQueryComponent("name='AERQON' and mimeType='application/vnd.google-apps.folder' and trashed=false");
    final found = await http.get(Uri.parse('https://www.googleapis.com/drive/v3/files?q=$q&fields=files(id)'), headers: headers);
    if (found.statusCode < 300) {
      final files = (jsonDecode(found.body) as Map)['files'] as List? ?? const [];
      if (files.isNotEmpty) return (files.first as Map)['id'] as String;
    }
    final made = await http.post(
      Uri.parse('https://www.googleapis.com/drive/v3/files?fields=id'),
      headers: {...headers, 'Content-Type': 'application/json'},
      body: jsonEncode({'name': 'AERQON', 'mimeType': 'application/vnd.google-apps.folder'}),
    );
    if (made.statusCode >= 300) throw 'تعذر إنشاء مجلد AERQON على Drive (${made.statusCode})';
    return (jsonDecode(made.body) as Map)['id'] as String;
  }

  /// Company archive, indexed in the `documents` collection.
  /// Blaze plan ([AppConfig.cloudStorage]): Firebase Storage at stations/{tenant}/documents/{yyyy-MM}/{file}.
  /// Free plan: the bytes go to Firestore in chunks (documentBlobs), see [BlobStore].
  Future<void> uploadToCloud(ExportFile f, {String category = 'تقارير'}) async {
    final now = DateTime.now();
    final index = FirebaseFirestore.instance.collection('stations').doc(tenantId).collection('documents').doc();
    final meta = <String, dynamic>{
      'name': f.name,
      'mime': f.mime,
      'size': f.bytes.length,
      'category': category,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': uid,
    };
    if (AppConfig.cloudStorage) {
      final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
      final path = 'stations/$tenantId/documents/$month/${now.millisecondsSinceEpoch}_${f.name}';
      final ref = FirebaseStorage.instance.ref(path);
      await ref.putData(f.bytes, SettableMetadata(contentType: f.mime, customMetadata: {'uploadedBy': uid}));
      meta['path'] = path;
      meta['url'] = await ref.getDownloadURL();
    } else {
      if (f.bytes.length > AppConfig.archiveMaxBytes) {
        throw 'الملف أكبر من ${AppConfig.archiveMaxBytes ~/ (1024 * 1024)} ميجا. احفظه على Google Drive أو الجهاز.';
      }
      meta['chunks'] = await BlobStore(tenantId, 'documentBlobs').put(index.id, f.bytes, uid);
    }
    await index.set(meta);
  }
}

final exportServiceProvider = Provider<ExportService>((ref) {
  final repo = ref.watch(entityRepoProvider);
  ref.watch(selectedTenantProvider);
  return ExportService(repo.tenantId, repo.uid);
});

/// App-bar button: choose format and destination, then build and send the file.
class ExportButton extends ConsumerWidget {
  const ExportButton({super.key, required this.table, this.category = 'تقارير'});
  final ExportTable Function() table;
  final String category;

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
        tooltip: 'تصدير Excel / PDF',
        icon: const Icon(Icons.file_download_outlined),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          constraints: const BoxConstraints(maxWidth: 560),
          builder: (_) => _ExportSheet(table: table, category: category, service: ref.read(exportServiceProvider)),
        ),
      );
}

class _ExportSheet extends StatefulWidget {
  const _ExportSheet({required this.table, required this.category, required this.service});
  final ExportTable Function() table;
  final String category;
  final ExportService service;
  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  ExportFormat _format = ExportFormat.excel;
  ExportTarget? _busy;

  Future<void> _go(ExportTarget target) async {
    setState(() => _busy = target);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = await ExportService.build(widget.table(), _format);
      final msg = await widget.service.send(file, target, category: widget.category);
      if (mounted) Navigator.pop(context);
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر التصدير: $e'), backgroundColor: AppColors.danger));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('تصدير البيانات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
            const SizedBox(height: 12),
            SegmentedButton<ExportFormat>(
              segments: [
                for (final f in ExportFormat.values)
                  ButtonSegment(
                    value: f,
                    label: Text(f.label),
                    icon: Icon(switch (f) {
                      ExportFormat.excel => Icons.table_chart_rounded,
                      ExportFormat.pdf => Icons.picture_as_pdf_rounded,
                      ExportFormat.csv => Icons.description_rounded,
                    }),
                  ),
              ],
              selected: {_format},
              onSelectionChanged: (s) => setState(() => _format = s.first),
            ),
            const SizedBox(height: 12),
            for (final t in ExportTarget.values.where((t) => t != ExportTarget.cloud || AppConfig.documentsArchive))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(
                  onPressed: _busy == null ? () => _go(t) : null,
                  icon: _busy == t ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(t.icon),
                  label: Align(alignment: AlignmentDirectional.centerStart, child: Text(t.label)),
                ),
              ),
          ]),
        ),
      );
}
