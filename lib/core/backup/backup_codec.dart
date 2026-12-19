import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Pure (no Firebase) part of the backup format, so it can be unit tested.
///
/// Format v2: gzip-compressed JSON
///   {app: 'AERQON', format: 2, station, tenantId, exportedAt, counts: {col: n}, data: {col: {id: fields}}}
/// Dates are written as {"$ts": millisecondsSinceEpoch} so a restore puts real dates back.
/// Format v1 (old builds): plain JSON with the collections at the top level and dates as ISO strings.
const kBackupFormat = 2;
const _ts = r'$ts';

/// Encodes a Firestore value. [isTimestamp]/[millisOf] keep this file free of the Firestore package.
Object? encodeValue(
  Object? v, {
  required bool Function(Object) isTimestamp,
  required int Function(Object) millisOf,
}) {
  if (v == null) return null;
  if (isTimestamp(v)) return {_ts: millisOf(v)};
  if (v is DateTime) return {_ts: v.millisecondsSinceEpoch};
  if (v is Map) {
    return v.map(
      (k, x) => MapEntry(
        '$k',
        encodeValue(x, isTimestamp: isTimestamp, millisOf: millisOf),
      ),
    );
  }
  if (v is List) {
    return v
        .map(
          (x) => encodeValue(x, isTimestamp: isTimestamp, millisOf: millisOf),
        )
        .toList();
  }
  if (v is num || v is bool || v is String) return v;
  return '$v'; // GeoPoint / references are not used by the app
}

/// ISO date-times written by format v1 (DateTime.toIso8601String): always have a 'T' and seconds.
final _isoDateTime = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z?$');

/// Decodes a stored value back to plain Dart, turning dates into [DateTime].
/// [legacy] = format v1, where dates were ISO strings.
Object? decodeValue(Object? v, {bool legacy = false}) {
  if (v is Map) {
    if (v.length == 1 && v[_ts] is num) {
      return DateTime.fromMillisecondsSinceEpoch((v[_ts] as num).toInt());
    }
    return v.map((k, x) => MapEntry('$k', decodeValue(x, legacy: legacy)));
  }
  if (v is List) return v.map((x) => decodeValue(x, legacy: legacy)).toList();
  if (legacy && v is String && _isoDateTime.hasMatch(v)) {
    return DateTime.tryParse(v) ?? v;
  }
  return v;
}

class BackupFile {
  BackupFile({
    required this.station,
    required this.tenantId,
    required this.exportedAt,
    required this.data,
    required this.format,
  });
  final String station, tenantId;
  final DateTime? exportedAt;
  final int format;

  /// collection -> document id -> fields (already decoded: dates are DateTime)
  final Map<String, Map<String, Map<String, dynamic>>> data;

  int get total => data.values.fold(0, (a, c) => a + c.length);
  Map<String, int> get counts => {
    for (final e in data.entries) e.key: e.value.length,
  };
}

Uint8List encodeBackup({
  required String station,
  required String tenantId,
  required DateTime exportedAt,
  required Map<String, Map<String, Object?>> data,
}) {
  final json = jsonEncode({
    'app': 'AERQON',
    'format': kBackupFormat,
    'station': station,
    'tenantId': tenantId,
    'exportedAt': exportedAt.toIso8601String(),
    'counts': {for (final e in data.entries) e.key: e.value.length},
    'data': data,
  });
  return Uint8List.fromList(GZipEncoder().encode(utf8.encode(json))!);
}

/// Reads a v2 (.json.gz) or v1 (.json) backup. Throws an Arabic message if it is not an AERQON backup.
BackupFile decodeBackup(Uint8List bytes) {
  List<int> raw = bytes;
  if (bytes.length > 2 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
    raw = GZipDecoder().decodeBytes(bytes);
  }
  final Object? j;
  try {
    j = jsonDecode(utf8.decode(raw));
  } catch (_) {
    throw 'الملف ده مش نسخة احتياطية من AERQON';
  }
  if (j is! Map || j['app'] != 'AERQON') {
    throw 'الملف ده مش نسخة احتياطية من AERQON';
  }
  final format = (j['format'] as num?)?.toInt() ?? 1;
  final legacy = format < 2;
  final Map src = legacy ? j : (j['data'] as Map? ?? const {});
  const meta = {
    'app',
    'format',
    'station',
    'tenantId',
    'exportedAt',
    'counts',
    'data',
  };
  final data = <String, Map<String, Map<String, dynamic>>>{};
  for (final e in src.entries) {
    if (legacy && meta.contains(e.key)) continue;
    if (e.value is! Map) continue;
    data['${e.key}'] = {
      for (final d in (e.value as Map).entries)
        if (d.value is Map)
          '${d.key}': Map<String, dynamic>.from(
            decodeValue(d.value, legacy: legacy) as Map,
          ),
    };
  }
  return BackupFile(
    station: '${j['station'] ?? ''}',
    tenantId: '${j['tenantId'] ?? ''}',
    exportedAt: DateTime.tryParse('${j['exportedAt'] ?? ''}'),
    data: data,
    format: format,
  );
}
