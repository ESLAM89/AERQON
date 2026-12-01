import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/roles.dart';
import '../../core/data/entity_repo.dart';
import '../../core/data/write_util.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import '../notifications/notifications.dart';

/// Financial records that can be corrected through a reviewed change request.
const kEditableFinance = <String, String>{
  'treasury': 'حركة خزينة',
  'bankTx': 'حركة بنك',
  'expenses': 'مصروف',
  'fuel': 'وقود',
  'maintenance': 'صيانة',
  'advances': 'سلفة',
  'customerPayments': 'تحصيل من عميل',
  'supplierPayments': 'سداد لمورد',
  'cheques': 'شيك',
};

/// Editable fields and their Arabic labels (only those present on the record are offered).
const kEditableFields = <String, String>{
  'amount': 'المبلغ',
  'date': 'التاريخ',
  'statement': 'البيان',
  'description': 'الوصف',
  'category': 'البند',
  'person': 'الطرف',
  'party': 'الطرف',
  'number': 'الرقم',
  'reference': 'المرجع',
  'notes': 'ملاحظات',
  'voided': 'حذف (إلغاء) الحركة',
};

/// Ledger entries (treasury / bank) created by another record point to it with refType/refId.
/// Editing such an entry edits its source record instead, so every balance stays consistent.
(String, String) sourceOf(String collection, Doc d) {
  final refType = d.s('refType'), refId = d.s('refId');
  if ((collection == 'treasury' || collection == 'bankTx') && refId.isNotEmpty && kEditableFinance.containsKey(refType) && refType != collection) {
    return (refType, refId);
  }
  return (collection, d.id);
}

Object? _plain(Object? v) => v is Timestamp ? v.toDate().toIso8601String() : v;
String showValue(String field, Object? v) {
  if (v == null || '$v'.isEmpty) return '-';
  if (field == 'amount') return money(v is num ? v : num.tryParse('$v') ?? 0);
  if (field == 'voided') return v == true ? 'محذوفة' : '-';
  if (field == 'date') return dateStr(v is String ? DateTime.tryParse(v) : v);
  return '$v';
}

class ChangeRequestsRepo {
  ChangeRequestsRepo(this.base, this.notes, this.userName);
  final EntityRepo base;
  final NotificationsRepo notes;
  final String userName;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Creates a pending request. [after] holds only the changed fields (dates as DateTime).
  Future<String> request(String collection, Doc doc, Map<String, Object?> after, String reason) async {
    if (after.isEmpty) throw 'لم يتم تغيير أي قيمة';
    final before = {for (final k in after.keys) k: _plain(doc.data[k])};
    final ref = base.col('changeRequests').doc();
    await softWait(ref.set({
      'collection': collection,
      'docId': doc.id,
      'label': '${kEditableFinance[collection] ?? collection}: ${doc.s('statement').isNotEmpty ? doc.s('statement') : (doc.s('category').isNotEmpty ? doc.s('category') : doc.s('number'))}',
      'before': before,
      'after': {for (final e in after.entries) e.key: _plain(e.value)},
      'reason': reason,
      'status': 'pending',
      'requestedBy': base.uid,
      'requestedByName': userName,
      'createdAt': FieldValue.serverTimestamp(),
    }));
    notes.notify(NotifType.editRequest, 'طلب تعديل ${kEditableFinance[collection] ?? ''} بانتظار الاعتماد', '$userName: $reason',
        route: '/approvals', roles: kFinanceApprovers);
    return ref.id;
  }

  Future<void> reject(Doc req, String note) async {
    await softWait(base.col('changeRequests').doc(req.id).update({
      'status': 'rejected',
      'decisionNote': note,
      'decidedBy': base.uid,
      'decidedByName': userName,
      'decidedAt': FieldValue.serverTimestamp(),
    }));
    notes.notify(NotifType.editDecision, 'تم رفض طلب التعديل', '${req.s('label')}${note.isEmpty ? '' : ' - $note'}', route: '/approvals', uid: req.s('requestedBy'));
  }

  /// Applies the change to the record, its linked ledger entries and every running balance, in one batch.
  Future<void> approve(Doc req, {String note = ''}) async {
    final collection = req.s('collection');
    final target = base.col(collection).doc(req.s('docId'));
    final snap = await target.get();
    if (!snap.exists) throw 'الحركة الأصلية غير موجودة';
    final cur = snap.data()!;
    final before = Map<String, dynamic>.from(req.data['before'] as Map);
    final after = Map<String, dynamic>.from(req.data['after'] as Map);
    for (final k in before.keys) {
      if ('${_plain(cur[k])}' != '${before[k]}') throw 'الحركة اتعدلت بعد تقديم الطلب (${kEditableFields[k] ?? k}). ارفض الطلب واطلب تعديلاً جديداً.';
    }
    Object? store(String k, Object? v) => k == 'date' && v is String ? Timestamp.fromDate(DateTime.parse(v)) : (k == 'amount' ? numOf(v) : v);
    final patch = {for (final e in after.entries) e.key: store(e.key, e.value)};
    final delta = after.containsKey('amount') ? numOf(after['amount']) - numOf(before['amount']) : 0.0;

    final b = _db.batch();
    b.update(target, {
      ...patch,
      'editHistory': FieldValue.arrayUnion([
        {'at': Timestamp.now(), 'by': base.uid, 'byName': userName, 'requestId': req.id, 'before': before, 'after': after, 'reason': req.s('reason')},
      ]),
    });

    double sign(Map<String, dynamic> m) => m['type'] == 'in' ? 1 : -1;
    if (collection == 'treasury' && delta != 0) {
      b.set(base.col('meta').doc('treasury'), {'balance': FieldValue.increment(sign(cur) * delta)}, SetOptions(merge: true));
    } else if (collection == 'bankTx' && delta != 0) {
      b.update(base.col('bankAccounts').doc('${cur['accountId']}'), {'balance': FieldValue.increment(sign(cur) * delta)});
    } else if (collection != 'treasury' && collection != 'bankTx') {
      if (collection == 'customerPayments' && delta != 0) {
        b.update(base.col('customers').doc('${cur['customerId']}'), {'totalPaid': FieldValue.increment(delta)});
      }
      if (collection == 'supplierPayments' && delta != 0) {
        b.update(base.col('suppliers').doc('${cur['supplierId']}'), {'totalPaid': FieldValue.increment(delta)});
      }
      // ledger entries this record created (cash in the treasury or a bank movement)
      for (final ledger in ['treasury', 'bankTx']) {
        final linked = await base.col(ledger).where('refId', isEqualTo: req.s('docId')).get();
        for (final l in linked.docs) {
          final m = l.data();
          final lp = <String, Object?>{};
          if (delta != 0) lp['amount'] = numOf(m['amount']) + delta;
          if (patch.containsKey('date')) lp['date'] = patch['date'];
          if (patch['voided'] == true) lp['voided'] = true;
          if (lp.isEmpty) continue;
          b.update(l.reference, lp);
          if (delta != 0 && ledger == 'treasury') {
            b.set(base.col('meta').doc('treasury'), {'balance': FieldValue.increment(sign(m) * delta)}, SetOptions(merge: true));
          }
          if (delta != 0 && ledger == 'bankTx') {
            b.update(base.col('bankAccounts').doc('${m['accountId']}'), {'balance': FieldValue.increment(sign(m) * delta)});
          }
        }
      }
    }
    b.update(base.col('changeRequests').doc(req.id), {
      'status': 'approved',
      'decisionNote': note,
      'decidedBy': base.uid,
      'decidedByName': userName,
      'decidedAt': FieldValue.serverTimestamp(),
    });
    await softWait(b.commit());
    notes.notify(NotifType.editDecision, 'تم اعتماد طلب التعديل', req.s('label'), route: '/approvals', uid: req.s('requestedBy'));
  }
}

final changeRequestsRepoProvider = Provider<ChangeRequestsRepo>((ref) {
  final u = ref.watch(authStateProvider).valueOrNull;
  final name = (u?.displayName?.trim().isNotEmpty ?? false) ? u!.displayName!.trim() : (u?.email ?? '');
  return ChangeRequestsRepo(ref.watch(entityRepoProvider), ref.watch(notificationsRepoProvider), name);
});

/// Opens the "request an edit" sheet for a financial record (redirects ledger entries to their source).
Future<void> requestEdit(BuildContext context, WidgetRef ref, String collection, Doc d) async {
  final (c, id) = sourceOf(collection, d);
  var doc = d;
  if (c != collection || id != d.id) {
    final s = await ref.read(entityRepoProvider).col(c).doc(id).get();
    if (!s.exists) return;
    doc = Doc(s.id, s.data()!);
  }
  if (!context.mounted) return;
  await showSheet(context, _EditRequestSheet(collection: c, doc: doc));
}

/// Delete = a reviewed void: the amount becomes 0 (balances reversed) and the record is kept, marked deleted,
/// so the audit trail stays complete. Needs the same approval as an edit (direct for the general manager).
Future<void> requestVoid(BuildContext context, WidgetRef ref, String collection, Doc d) async {
  final (c, id) = sourceOf(collection, d);
  var doc = d;
  if (c != collection || id != d.id) {
    final s = await ref.read(entityRepoProvider).col(c).doc(id).get();
    if (!s.exists) return;
    doc = Doc(s.id, s.data()!);
  }
  if (!context.mounted) return;
  if (doc.data['voided'] == true) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('الحركة محذوفة بالفعل')));
    return;
  }
  final direct = ref.read(activeRoleProvider) == StationRole.generalManager;
  final reason = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('حذف الحركة'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(
            direct
                ? 'سيتم حذف الحركة فوراً وعكس أثرها على الرصيد، وتبقى ظاهرة مشطوبة في السجل.'
                : 'سيُرسَل طلب الحذف للاعتماد، وبعد الاعتماد يُعكس أثرها على الرصيد وتظهر مشطوبة.',
            style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 10),
        TextField(controller: reason, decoration: const InputDecoration(labelText: 'سبب الحذف (إلزامي)')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(100, 44), backgroundColor: AppColors.danger),
          onPressed: () => reason.text.trim().isEmpty ? null : Navigator.pop(ctx, true),
          child: Text(direct ? 'حذف' : 'إرسال طلب الحذف'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final m = ScaffoldMessenger.of(context);
  try {
    final repo = ref.read(changeRequestsRepoProvider);
    final rid = await repo.request(c, doc, {'amount': 0, 'voided': true}, reason.text.trim());
    if (direct) {
      final s = await ref.read(entityRepoProvider).col('changeRequests').doc(rid).get();
      await repo.approve(Doc(s.id, s.data()!), note: 'حذف مباشر من المدير العام');
    }
    m.showSnackBar(SnackBar(content: Text(direct ? 'تم حذف الحركة وتعديل الرصيد' : 'تم إرسال طلب الحذف للاعتماد')));
  } catch (e) {
    m.showSnackBar(SnackBar(content: Text('$e'), backgroundColor: AppColors.danger));
  }
}

class _EditRequestSheet extends ConsumerStatefulWidget {
  const _EditRequestSheet({required this.collection, required this.doc});
  final String collection;
  final Doc doc;
  @override
  ConsumerState<_EditRequestSheet> createState() => _EditRequestSheetState();
}

class _EditRequestSheetState extends ConsumerState<_EditRequestSheet> {
  late final _fields = [for (final k in kEditableFields.keys) if (k != 'voided' && widget.doc.data.containsKey(k)) k];
  late final _c = {
    for (final k in _fields)
      if (k != 'date') k: TextEditingController(text: k == 'amount' ? '${widget.doc.n(k)}' : widget.doc.s(k)),
  };
  late DateTime? _date = widget.doc.d('date');
  final _reason = TextEditingController();

  @override
  void dispose() {
    for (final c in [..._c.values, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, Object?> _changes() {
    final out = <String, Object?>{};
    for (final k in _fields) {
      if (k == 'date') {
        final old = widget.doc.d('date');
        if (_date != null && (old == null || dayKey(old) != dayKey(_date!))) out['date'] = _date;
      } else if (k == 'amount') {
        final v = parseNum(_c[k]!.text);
        if (v != null && v != widget.doc.n('amount')) out['amount'] = v;
      } else if (_c[k]!.text.trim() != widget.doc.s(k)) {
        out[k] = _c[k]!.text.trim();
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(activeRoleProvider);
    final direct = role == StationRole.generalManager;
    return SheetForm(
      title: 'تعديل ${kEditableFinance[widget.collection] ?? ''}',
      button: direct ? 'تعديل واعتماد' : 'إرسال طلب التعديل للاعتماد',
      onSave: () async {
        final repo = ref.read(changeRequestsRepoProvider);
        final id = await repo.request(widget.collection, widget.doc, _changes(), _reason.text.trim());
        if (direct) {
          final s = await ref.read(entityRepoProvider).col('changeRequests').doc(id).get();
          await repo.approve(Doc(s.id, s.data()!), note: 'تعديل مباشر من المدير العام');
        }
      },
      children: [
        Text(
            direct
                ? 'كمدير عام يتم التعديل فوراً، ويُسجَّل في سجل التعديلات.'
                : 'التعديل لا يُطبَّق إلا بعد اعتماد المدير المالي أو المحاسب القانوني أو مدير المحطة، وتُعدَّل الأرصدة المرتبطة تلقائياً.',
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 12),
        for (final k in _fields)
          if (k == 'date')
            DateField(label: kEditableFields[k]!, initial: _date, onChanged: (d) => _date = d)
          else
            appField(_c[k]!, kEditableFields[k]!, number: k == 'amount', required: k == 'amount'),
        appField(_reason, 'سبب التعديل (إلزامي)', lines: 2),
      ],
    );
  }
}

/// Pending edit requests (approve / reject) and the decided history.
class ApprovalsPage extends ConsumerStatefulWidget {
  const ApprovalsPage({super.key});
  @override
  ConsumerState<ApprovalsPage> createState() => _ApprovalsPageState();
}

class _ApprovalsPageState extends ConsumerState<ApprovalsPage> {
  int _tab = 0;
  bool _busy = false;

  Future<void> _decide(Doc r, bool approve) async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(approve ? 'اعتماد التعديل' : 'رفض التعديل'),
        content: TextField(controller: note, decoration: InputDecoration(labelText: approve ? 'ملاحظة (اختياري)' : 'سبب الرفض')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44), backgroundColor: approve ? AppColors.success : AppColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: Text(approve ? 'اعتماد' : 'رفض'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final m = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final repo = ref.read(changeRequestsRepoProvider);
      approve ? await repo.approve(r, note: note.text.trim()) : await repo.reject(r, note.text.trim());
      m.showSnackBar(SnackBar(content: Text(approve ? 'تم الاعتماد وتعديل الأرصدة' : 'تم الرفض')));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('$e'), backgroundColor: AppColors.danger));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(activeRoleProvider);
    final me = ref.watch(authStateProvider).valueOrNull?.uid;
    final all = [...ref.watch(docsProvider('changeRequests')).valueOrNull ?? const <Doc>[]]
      ..sort((a, b) => (b.d('createdAt') ?? DateTime(2100)).compareTo(a.d('createdAt') ?? DateTime(2100)));
    final list = all.where((r) => _tab == 0 ? r.s('status') == 'pending' : r.s('status') != 'pending').toList();
    final canApprove = role?.canApproveFinance ?? false;
    return NavyScaffold(
      title: 'مراجعة واعتماد التعديلات',
      actions: [
        ExportButton(
          category: 'المراجعة',
          table: () => ExportTable(
            title: 'سجل تعديلات الحركات المالية',
            company: ref.read(companyProvider)?.s('legalName') ?? '',
            columns: const [
              ExportColumn('التاريخ'), ExportColumn('الحركة'), ExportColumn('قبل'), ExportColumn('بعد'), ExportColumn('السبب'),
              ExportColumn('طلب'), ExportColumn('القرار'), ExportColumn('بواسطة'),
            ],
            rows: [
              for (final r in all)
                [
                  r.d('createdAt'), r.s('label'),
                  (r.data['before'] as Map).entries.map((e) => '${kEditableFields[e.key] ?? e.key}: ${showValue('${e.key}', e.value)}').join('، '),
                  (r.data['after'] as Map).entries.map((e) => '${kEditableFields[e.key] ?? e.key}: ${showValue('${e.key}', e.value)}').join('، '),
                  r.s('reason'), r.s('requestedByName'),
                  {'pending': 'معلّق', 'approved': 'معتمد', 'rejected': 'مرفوض'}[r.s('status')] ?? '', r.s('decidedByName'),
                ],
            ],
          ),
        ),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SegmentedButton<int>(
          segments: [
            ButtonSegment(value: 0, label: Text('بانتظار الاعتماد (${all.where((r) => r.s('status') == 'pending').length})')),
            const ButtonSegment(value: 1, label: Text('السجل')),
          ],
          selected: {_tab},
          onSelectionChanged: (s) => setState(() => _tab = s.first),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty) EmptyState(icon: Icons.fact_check_outlined, text: _tab == 0 ? 'لا توجد طلبات تعديل معلّقة' : 'لا يوجد سجل بعد'),
        for (final r in list)
          Panel(
            accent: switch (r.s('status')) { 'approved' => AppColors.success, 'rejected' => AppColors.danger, _ => AppColors.warning },
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.s('label'), style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink)),
              Text('${r.s('requestedByName')} - ${dateStr(r.data['createdAt'])} ${timeStr(r.data['createdAt'])}', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 8),
              for (final e in (r.data['after'] as Map).entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: '${kEditableFields[e.key] ?? e.key}: ', style: const TextStyle(fontWeight: FontWeight.w700)),
                    TextSpan(text: showValue('${e.key}', (r.data['before'] as Map)[e.key]), style: const TextStyle(color: AppColors.danger, decoration: TextDecoration.lineThrough)),
                    const TextSpan(text: '  ←  '),
                    TextSpan(text: showValue('${e.key}', e.value), style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w800)),
                  ])),
                ),
              Text('السبب: ${r.s('reason')}', style: const TextStyle(fontSize: 12.5)),
              if (r.s('status') != 'pending')
                Text('${r.s('status') == 'approved' ? 'اعتمده' : 'رفضه'} ${r.s('decidedByName')}${r.s('decisionNote').isEmpty ? '' : ' - ${r.s('decisionNote')}'}',
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
              if (r.s('status') == 'pending' && canApprove) ...[
                const SizedBox(height: 10),
                if (r.s('requestedBy') == me && role != StationRole.generalManager)
                  Text('لا يمكنك اعتماد طلب قدّمته بنفسك؛ يعتمده مسؤول آخر.', style: TextStyle(fontSize: 12, color: AppColors.muted))
                else
                  Row(children: [
                    Expanded(child: PFilledButton(onPressed: _busy ? null : () => _decide(r, true), child: const Text('اعتماد'))),
                    const SizedBox(width: 10),
                    Expanded(child: POutlinedButton(onPressed: _busy ? null : () => _decide(r, false), child: const Text('رفض'))),
                  ]),
              ],
            ]),
          ),
      ]),
    );
  }
}
