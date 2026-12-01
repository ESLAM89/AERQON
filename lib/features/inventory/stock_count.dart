import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/entity_repo.dart';
import '../../core/data/write_util.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import '../notifications/notifications.dart';

/// Physical stock count: the storekeeper counts, the station manager approves, then the stock is corrected.
/// stockCounts/{id}: {number, date, status draft|submitted|approved|rejected, lines[{materialId, name, unit, systemQty, countedQty, note}]}
const countStatusAr = {'draft': 'مسودة', 'submitted': 'بانتظار اعتماد مدير المحطة', 'approved': 'معتمد ومُطبَّق', 'rejected': 'مرفوض'};

Color countColor(String s) => switch (s) {
      'approved' => AppColors.success,
      'rejected' => AppColors.danger,
      'submitted' => AppColors.warning,
      _ => AppColors.muted,
    };

class StockCountsPage extends ConsumerWidget {
  const StockCountsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = [...ref.watch(docsProvider('stockCounts')).valueOrNull ?? const <Doc>[]]
      ..sort((a, b) => (b.d('date') ?? DateTime(2000)).compareTo(a.d('date') ?? DateTime(2000)));
    return NavyScaffold(
      title: 'جرد المخازن',
      fab: FloatingActionButton.extended(
        onPressed: () => context.push('/stock-count/new'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('جرد جديد'),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (list.isEmpty) const EmptyState(icon: Icons.inventory_outlined, text: 'لا يوجد جرد بعد.\nابدأ جرداً جديداً وأدخل الكميات الفعلية، ثم أرسله لاعتماد مدير المحطة.'),
        for (final c in list)
          Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              onTap: () => context.push('/stock-count/${c.id}'),
              leading: IconBox(Icons.inventory_rounded, countColor(c.s('status'))),
              title: Text('جرد ${c.s('number')} - ${dateStr(c.data['date'])}', style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${(c.data['lines'] as List? ?? const []).length} صنف - ${c.s('createdByName')}', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              trailing: Pill(countStatusAr[c.s('status')] ?? '', countColor(c.s('status'))),
            ),
          ),
        const SizedBox(height: 80),
      ]),
    );
  }
}

class StockCountPage extends ConsumerStatefulWidget {
  const StockCountPage({super.key, this.id});
  final String? id;
  @override
  ConsumerState<StockCountPage> createState() => _StockCountPageState();
}

class _StockCountPageState extends ConsumerState<StockCountPage> {
  String? _id;
  final _counted = <String, TextEditingController>{};
  final _notes = <String, TextEditingController>{};
  List<Map<String, dynamic>> _lines = [];
  bool _loaded = false, _busy = false;
  String _status = 'draft', _number = '';

  @override
  void initState() {
    super.initState();
    _id = widget.id;
  }

  @override
  void dispose() {
    for (final c in [..._counted.values, ..._notes.values]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _userName {
    final u = ref.read(authStateProvider).valueOrNull;
    return (u?.displayName?.trim().isNotEmpty ?? false) ? u!.displayName!.trim() : (u?.email ?? '');
  }

  void _load() {
    if (_loaded) return;
    if (_id == null) {
      final mats = ref.watch(docsProvider('materials')).valueOrNull;
      if (mats == null) return;
      _loaded = true;
      _lines = [
        for (final m in mats) {'materialId': m.id, 'name': m.s('name'), 'unit': m.s('unit'), 'systemQty': m.n('stockQty'), 'countedQty': null, 'note': ''},
      ];
    } else {
      final d = ref.watch(docProvider(('stockCounts', _id!))).valueOrNull;
      if (d == null) return;
      _loaded = true;
      _status = d.s('status');
      _number = d.s('number');
      _lines = [for (final l in (d.data['lines'] as List? ?? const [])) Map<String, dynamic>.from(l as Map)];
    }
    for (final l in _lines) {
      final id = l['materialId'] as String;
      _counted[id] = TextEditingController(text: l['countedQty'] == null ? '' : '${l['countedQty']}');
      _notes[id] = TextEditingController(text: '${l['note'] ?? ''}');
    }
  }

  List<Map<String, dynamic>> _collect() => [
        for (final l in _lines)
          {
            ...l,
            'countedQty': parseNum(_counted[l['materialId']]!.text),
            'note': _notes[l['materialId']]!.text.trim(),
          },
      ];

  Future<void> _save({required bool submit}) async {
    final lines = _collect();
    if (submit && lines.any((l) => l['countedQty'] == null)) throw 'أدخل الكمية الفعلية لكل الأصناف قبل الإرسال';
    final repo = ref.read(entityRepoProvider);
    if (_number.isEmpty) _number = repo.newNumber('INV');
    _id = await repo.save('stockCounts', _id, {
      'number': _number,
      'date': Timestamp.now(),
      'status': submit ? 'submitted' : 'draft',
      'lines': lines,
      'createdByName': _userName,
      if (submit) 'submittedAt': FieldValue.serverTimestamp(),
    });
    _status = submit ? 'submitted' : 'draft';
    if (submit) {
      final diffs = lines.where((l) => (numOf(l['countedQty']) - numOf(l['systemQty'])).abs() > 1e-9).length;
      ref.read(notificationsRepoProvider).notify(NotifType.stockCount, 'جرد مخزن بانتظار اعتمادك', 'جرد $_number - $diffs صنف به فروق', route: '/stock-count/$_id', roles: kManagers);
    }
  }

  /// Station manager: applies the differences to the stock (relative to the quantities seen at count time).
  Future<void> _decide(bool approve, String note) async {
    final repo = ref.read(entityRepoProvider);
    final b = FirebaseFirestore.instance.batch();
    if (approve) {
      for (final l in _lines) {
        final diff = numOf(l['countedQty']) - numOf(l['systemQty']);
        if (diff.abs() < 1e-9) continue;
        b.update(repo.col('materials').doc('${l['materialId']}'), {'stockQty': FieldValue.increment(diff)});
        b.set(repo.col('stockAdjustments').doc(), {
          'countId': _id,
          'materialId': l['materialId'],
          'materialName': l['name'],
          'unit': l['unit'],
          'systemQty': l['systemQty'],
          'countedQty': l['countedQty'],
          'diff': diff,
          'note': l['note'],
          'date': Timestamp.now(),
          'createdAt': FieldValue.serverTimestamp(),
          'createdBy': repo.uid,
        });
      }
    }
    b.update(repo.col('stockCounts').doc(_id), {
      'status': approve ? 'approved' : 'rejected',
      'decidedBy': repo.uid,
      'decidedByName': _userName,
      'decisionNote': note,
      'decidedAt': FieldValue.serverTimestamp(),
    });
    await softWait(b.commit());
    final snap = await repo.col('stockCounts').doc(_id).get();
    ref.read(notificationsRepoProvider).notify(NotifType.stockCount, approve ? 'تم اعتماد الجرد' : 'تم رفض الجرد', 'جرد $_number${note.isEmpty ? '' : ' - $note'}',
        route: '/stock-count/$_id', uid: snap.data()?['createdBy'] as String?);
    setState(() => _status = approve ? 'approved' : 'rejected');
  }

  Future<void> _run(Future<void> Function() f, String ok) async {
    final m = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await f();
      m.showSnackBar(SnackBar(content: Text(ok)));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('$e'), backgroundColor: AppColors.danger));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    _load();
    if (!_loaded) return const NavyScaffold(title: 'جرد', child: Center(child: CircularProgressIndicator()));
    final role = ref.watch(activeRoleProvider);
    final editable = _status == 'draft' || _status == 'rejected';
    final lines = _collect();
    final diffs = lines.where((l) => l['countedQty'] != null && (numOf(l['countedQty']) - numOf(l['systemQty'])).abs() > 1e-9).length;
    return NavyScaffold(
      title: _number.isEmpty ? 'جرد جديد' : 'جرد $_number',
      actions: [
        ExportButton(
          category: 'المخازن',
          table: () => ExportTable(
            title: 'جرد المخازن ${_number.isEmpty ? '' : _number}',
            company: ref.read(companyProvider)?.s('legalName') ?? '',
            subtitle: countStatusAr[_status],
            columns: const [ExportColumn('الصنف'), ExportColumn('الوحدة'), ExportColumn('الرصيد الدفتري', numeric: true),
              ExportColumn('الرصيد الفعلي', numeric: true), ExportColumn('الفرق', numeric: true), ExportColumn('ملاحظات')],
            rows: [
              for (final l in lines)
                [l['name'], l['unit'], numOf(l['systemQty']), l['countedQty'], l['countedQty'] == null ? null : numOf(l['countedQty']) - numOf(l['systemQty']), l['note']],
            ],
          ),
        ),
      ],
      bottom: editable
          ? Row(children: [
              Expanded(child: POutlinedButton(onPressed: _busy ? null : () => _run(() => _save(submit: false), 'تم الحفظ'), child: const Text('حفظ'))),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: PFilledButton(
                  onPressed: _busy ? null : () => _run(() => _save(submit: true), 'تم الإرسال لمدير المحطة'),
                  child: const Text('إرسال للاعتماد'),
                ),
              ),
            ])
          : (_status == 'submitted' && (role?.isStationManager ?? false))
              ? Row(children: [
                  Expanded(
                    flex: 2,
                    child: PFilledButton(
                      onPressed: _busy ? null : () => _run(() => _decide(true, ''), 'تم الاعتماد وتعديل أرصدة المخزن'),
                      child: Text('اعتماد وتطبيق ($diffs فرق)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: POutlinedButton(
                      onPressed: _busy
                          ? null
                          : () async {
                              final c = TextEditingController();
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (_) => AlertDialog(
                                  title: const Text('رفض الجرد'),
                                  content: TextField(controller: c, decoration: const InputDecoration(labelText: 'السبب')),
                                  actions: [FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('رفض'))],
                                ),
                              );
                              if (ok == true) await _run(() => _decide(false, c.text.trim()), 'تم الرفض');
                            },
                      child: const Text('رفض'),
                    ),
                  ),
                ])
              : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          accent: countColor(_status),
          child: Text('${countStatusAr[_status]} - $diffs صنف به فروق من ${lines.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        for (final l in lines)
          Builder(builder: (_) {
            final id = l['materialId'] as String;
            final counted = l['countedQty'];
            final diff = counted == null ? null : numOf(counted) - numOf(l['systemQty']);
            return Panel(
              padding: const EdgeInsets.all(12),
              accent: diff == null ? null : (diff.abs() < 1e-9 ? AppColors.success : (diff > 0 ? AppColors.info : AppColors.danger)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${l['name']}', style: const TextStyle(fontWeight: FontWeight.w800))),
                  Text('الدفتري: ${money(numOf(l['systemQty']))} ${l['unit']}', style: TextStyle(color: AppColors.muted)),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _counted[id],
                      enabled: editable,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(labelText: 'الرصيد الفعلي (${l['unit']})', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 96,
                    child: Text(diff == null ? '' : '${diff > 0 ? '+' : ''}${money(diff)}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w800, color: diff == null || diff.abs() < 1e-9 ? AppColors.muted : (diff > 0 ? AppColors.info : AppColors.danger))),
                  ),
                ]),
                if (editable || '${l['note']}'.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextField(controller: _notes[id], enabled: editable, decoration: const InputDecoration(labelText: 'ملاحظة (سبب الفرق)', isDense: true)),
                  ),
              ]),
            );
          }),
      ]),
    );
  }
}
