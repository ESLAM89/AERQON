import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';

import '../archive/blob_store.dart';
import '../auth/roles.dart';
import 'backup_codec.dart';

/// Everything a station owns that a backup should carry. Members, join requests, notifications and
/// server-built books are left out on purpose (security / rebuilt automatically).
final List<String> kBackupCollections = {
  ...kModuleCollections.values.expand((c) => c),
  'pours',
  'tickets',
  'settings',
  'branches',
  'attachments',
  'workOrders',
  'stockCounts',
  'changeRequests',
}.toList();

String _two(int n) => n.toString().padLeft(2, '0');
String backupStamp(DateTime d) =>
    '${d.year}-${_two(d.month)}-${_two(d.day)}_${_two(d.hour)}-${_two(d.minute)}';

class BackupResult {
  BackupResult(
    this.name,
    this.bytes,
    this.localPath,
    this.counts,
    this.at, {
    this.cloudError,
  });
  final String name;
  final String?
  cloudError; // the device copy is saved even when the cloud copy fails
  final Uint8List bytes;
  final String? localPath; // null on the web
  final Map<String, int> counts;
  final DateTime at;
  int get total => counts.values.fold(0, (a, b) => a + b);
}

DocumentReference<Map<String, dynamic>> _station(String t) =>
    FirebaseFirestore.instance.collection('stations').doc(t);

/// Reads every collection (the ones this user may read), writes a dated .json.gz backup to this device
/// (Documents/AERQON Backups) and, when [cloud] is true, also into the company's backups archive.
Future<BackupResult> createBackup({
  required String tenantId,
  required String stationName,
  required String uid,
  required String userName,
  bool cloud = true,
  void Function(String step)? onStep,
}) async {
  final now = DateTime.now();
  final data = <String, Map<String, Object?>>{};
  for (final c in kBackupCollections) {
    onStep?.call(c);
    try {
      final s = await _station(tenantId).collection(c).get();
      if (s.docs.isEmpty) continue;
      data[c] = {
        for (final d in s.docs)
          d.id: encodeValue(
            d.data(),
            isTimestamp: (v) => v is Timestamp,
            millisOf: (v) => (v as Timestamp).millisecondsSinceEpoch,
          ),
      };
    } catch (_) {
      // not allowed for this job / feature not in the plan: skip
    }
  }
  final bytes = encodeBackup(
    station: stationName,
    tenantId: tenantId,
    exportedAt: now,
    data: data,
  );
  final name = 'aerqon_backup_${backupStamp(now)}.json.gz';
  final counts = {for (final e in data.entries) e.key: e.value.length};

  String? local;
  if (!kIsWeb) {
    final dir = await backupsDir();
    local = '${dir.path}${Platform.pathSeparator}$name';
    await File(local).writeAsBytes(bytes);
  }
  String? cloudError;
  if (cloud) {
    onStep?.call('cloud');
    try {
      final index = _station(tenantId).collection('backups').doc();
      final chunks = await BlobStore(
        tenantId,
        'backupBlobs',
      ).put(index.id, bytes, uid);
      await index.set({
        'name': name,
        'size': bytes.length,
        'chunks': chunks,
        'counts': counts,
        'total': counts.values.fold<int>(0, (a, b) => a + b),
        'takenAt': Timestamp.fromDate(now),
        'createdAt': FieldValue.serverTimestamp(),
        'createdBy': uid,
        'createdByName': userName,
      });
    } catch (e) {
      if (local == null) rethrow;
      cloudError = '$e';
    }
  }
  return BackupResult(name, bytes, local, counts, now, cloudError: cloudError);
}

Future<Directory> backupsDir() async {
  final base = await getApplicationDocumentsDirectory();
  final d = Directory('${base.path}${Platform.pathSeparator}AERQON Backups');
  if (!await d.exists()) await d.create(recursive: true);
  return d;
}

/// Backups saved on this device, newest first.
Future<List<File>> localBackups() async {
  if (kIsWeb) return const [];
  final d = await backupsDir();
  final files =
      d
          .listSync()
          .whereType<File>()
          .where((f) => f.path.contains('aerqon_backup_'))
          .toList()
        ..sort((a, b) => b.path.compareTo(a.path));
  return files;
}

Future<Uint8List> downloadCloudBackup(String tenantId, String id, int chunks) =>
    BlobStore(tenantId, 'backupBlobs').get(id, chunks);

enum RestoreMode {
  missing(
    'استرجاع الناقص بس',
    'يرجّع السجلات اللي اتمسحت أو مش موجودة، ومش بيلمس أي حاجة موجودة. (الآمن)',
  ),
  overwrite(
    'رجوع كامل ليوم النسخة',
    'يرجّع كل سجل موجود في النسخة لحالته يوم النسخة، والسجلات الأحدث من النسخة بتفضل زي ما هي.',
  );

  const RestoreMode(this.label, this.desc);
  final String label, desc;
}

class RestoreReport {
  int written = 0, skipped = 0, failed = 0;
  final failedCollections = <String>{};
}

Object? _toFirestore(Object? v) {
  if (v is DateTime) return Timestamp.fromDate(v);
  if (v is Map) return v.map((k, x) => MapEntry('$k', _toFirestore(x)));
  if (v is List) return v.map(_toFirestore).toList();
  return v;
}

/// Writes the backup back into the station. Nothing is ever deleted. Collections or records the user's
/// job may not write are counted in [RestoreReport.failed].
Future<RestoreReport> restoreBackup({
  required String tenantId,
  required BackupFile backup,
  required RestoreMode mode,
  Set<String>? only,
  void Function(String collection, int done, int total)? onProgress,
}) async {
  final r = RestoreReport();
  final db = FirebaseFirestore.instance;
  for (final e in backup.data.entries) {
    final c = e.key;
    if (!kBackupCollections.contains(c) ||
        (only != null && !only.contains(c))) {
      continue;
    }
    final col = _station(tenantId).collection(c);
    var docs = e.value.entries.toList();
    if (mode == RestoreMode.missing) {
      try {
        final existing = (await col.get()).docs.map((d) => d.id).toSet();
        r.skipped += docs.where((d) => existing.contains(d.key)).length;
        docs = docs.where((d) => !existing.contains(d.key)).toList();
      } catch (_) {
        r.failed += docs.length;
        r.failedCollections.add(c);
        continue;
      }
    }
    for (var i = 0; i < docs.length; i += 200) {
      final part = docs.sublist(i, (i + 200).clamp(0, docs.length));
      try {
        final b = db.batch();
        for (final d in part) {
          b.set(col.doc(d.key), _toFirestore(d.value) as Map<String, dynamic>);
        }
        await b.commit();
        r.written += part.length;
      } catch (_) {
        // one record refused by the rules fails the whole batch: retry them one by one
        for (final d in part) {
          try {
            await col
                .doc(d.key)
                .set(_toFirestore(d.value) as Map<String, dynamic>);
            r.written++;
          } catch (_) {
            r.failed++;
            r.failedCollections.add(c);
          }
        }
      }
      onProgress?.call(c, (i + part.length).clamp(0, docs.length), docs.length);
    }
  }
  return r;
}
