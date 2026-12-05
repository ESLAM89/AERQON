import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/data/entity_repo.dart';
import '../../../core/tenant/branch_scope.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/ledger.dart';

/// Server-maintained books (written by Cloud Functions, see functions/index.js):
///  - stations/{t}/ledgerMonths/{yyyy-MM}: total debit / credit of every account in the month
///  - stations/{t}/postings/{coll}__{id}: the journal entry of each record
/// Reports read a dozen small documents a year instead of every record, so they stay exact and cheap at any size.

CollectionReference<Map<String, dynamic>>? _station(Ref ref, String c) {
  final t = ref.watch(selectedTenantProvider);
  return t == null ? null : FirebaseFirestore.instance.collection('stations').doc(t.tenantId).collection(c);
}

/// meta/ledgerRebuild: {status: requested | running | done | failed, records, error}
final ledgerRebuildProvider = Provider<Doc?>((ref) => ref.watch(docProvider(('meta', 'ledgerRebuild'))).valueOrNull);

/// The server books are used once they have been built for the station, and only for the whole station
/// (a single branch keeps the live calculation, which can filter by branch).
final serverBooksProvider = Provider<bool>((ref) =>
    AppConfig.serverBooks &&
    ref.watch(ledgerRebuildProvider)?.s('status') == 'done' && ref.watch(selectedBranchProvider) == null);

/// One summary entry per month (dated on the 1st): enough for trial balance, income statement and balance sheet
/// for any month / year / all-time period, because those periods are whole months.
final monthTotalsProvider = StreamProvider<List<JEntry>>((ref) {
  final col = _station(ref, 'ledgerMonths');
  if (col == null) return Stream.value(const []);
  return col.snapshots().map((s) => [for (final d in s.docs) if (monthEntry(d.id, d.data()) case final e?) e]);
});

JEntry? monthEntry(String id, Map<String, dynamic> data) {
  final p = id.split('-');
  if (p.length != 2) return null;
  final y = int.tryParse(p[0]), m = int.tryParse(p[1]);
  if (y == null || m == null) return null;
  final dr = (data['dr'] as Map?) ?? const {}, cr = (data['cr'] as Map?) ?? const {};
  final lines = [
    for (final a in {...dr.keys, ...cr.keys})
      JLine('$a', debit: (dr[a] as num?)?.toDouble() ?? 0, credit: (cr[a] as num?)?.toDouble() ?? 0),
  ];
  return JEntry(DateTime(y, m), 'إجمالي شهر $m/$y', 'month', lines);
}

JEntry postingEntry(String id, Map<String, dynamic> data) {
  final date = (data['date'] as Timestamp?)?.toDate() ?? DateTime(2000);
  return JEntry(
    date,
    '${data['memo'] ?? ''}',
    '${data['source'] ?? ''}',
    [
      for (final l in (data['lines'] as List?) ?? const [])
        if (l is Map) JLine('${l['a']}', debit: (l['d'] as num?)?.toDouble() ?? 0, credit: (l['c'] as num?)?.toDouble() ?? 0, party: '${l['p'] ?? ''}'),
    ],
    sourceId: '${data['sourceId'] ?? ''}',
    by: '${data['by'] ?? ''}',
  );
}

const kPostingsPage = 500;

/// Journal entries of a period, newest first (at most [kPostingsPage]; export / narrower period for more).
/// (from, to) in milliseconds; null = no bound.
final periodPostingsProvider = StreamProvider.family<List<JEntry>, (int?, int?)>((ref, r) {
  final col = _station(ref, 'postings');
  if (col == null) return Stream.value(const []);
  Query<Map<String, dynamic>> q = col;
  if (r.$1 != null) q = q.where('date', isGreaterThanOrEqualTo: Timestamp.fromMillisecondsSinceEpoch(r.$1!));
  if (r.$2 != null) q = q.where('date', isLessThan: Timestamp.fromMillisecondsSinceEpoch(r.$2!));
  return q.orderBy('date', descending: true).limit(kPostingsPage).snapshots().map((s) => [
        for (final d in s.docs)
          if (((d.data()['lines'] as List?) ?? const []).isNotEmpty) postingEntry(d.id, d.data()),
      ].reversed.toList());
});

/// Entries touching one account in a period (account, from, to).
final accountPostingsProvider = StreamProvider.family<List<JEntry>, (String, int?, int?)>((ref, r) {
  final col = _station(ref, 'postings');
  if (col == null) return Stream.value(const []);
  Query<Map<String, dynamic>> q = col.where('accounts', arrayContains: r.$1);
  if (r.$2 != null) q = q.where('date', isGreaterThanOrEqualTo: Timestamp.fromMillisecondsSinceEpoch(r.$2!));
  if (r.$3 != null) q = q.where('date', isLessThan: Timestamp.fromMillisecondsSinceEpoch(r.$3!));
  return q.orderBy('date').limit(5000).snapshots().map((s) => [for (final d in s.docs) postingEntry(d.id, d.data())]);
});

/// Asks the server to rebuild the station's books from all its records (first run, or after a correction).
Future<void> requestLedgerRebuild(WidgetRef ref) => ref
    .read(entityRepoProvider)
    .col('meta')
    .doc('ledgerRebuild')
    .set({'status': 'requested', 'requestedAt': FieldValue.serverTimestamp()});
