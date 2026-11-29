import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Exports every collection of a station to one JSON file and opens the share sheet
/// (save to Drive / WhatsApp / email). Works from the local cache when offline.
Future<void> exportBackup(String tenantId, String stationName) async {
  const cols = [
    'pours', 'tickets', 'customers', 'customerPayments', 'suppliers', 'supplierPayments', 'purchases',
    'materials', 'materialIssues', 'treasury', 'meta', 'equipment', 'fuel', 'maintenance', 'employees',
    'attendance', 'leaves', 'advances', 'adjustments', 'salaryPayments', 'members',
  ];
  Object? enc(Object? v) {
    if (v is Timestamp) return v.toDate().toIso8601String();
    if (v is Map) return v.map((k, x) => MapEntry('$k', enc(x)));
    if (v is List) return v.map(enc).toList();
    return v;
  }

  final root = FirebaseFirestore.instance.collection('stations').doc(tenantId);
  final out = <String, dynamic>{
    'app': 'AERQON',
    'station': stationName,
    'tenantId': tenantId,
    'exportedAt': DateTime.now().toIso8601String(),
  };
  for (final c in cols) {
    try {
      final s = await root.collection(c).get();
      out[c] = {for (final d in s.docs) d.id: enc(d.data())};
    } catch (_) {
      // collection not allowed for this job: skip
    }
  }
  final dir = await getTemporaryDirectory();
  final stamp = DateTime.now().toIso8601String().substring(0, 10);
  final f = File('${dir.path}/aerqon_backup_$stamp.json');
  await f.writeAsString(const JsonEncoder.withIndent(' ').convert(out));
  await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], text: 'نسخة احتياطية AERQON - $stationName'));
}
