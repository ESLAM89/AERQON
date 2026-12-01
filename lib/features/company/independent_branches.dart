import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/entity_repo.dart';
import '../../core/data/write_util.dart';
import '../../core/license/license.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import '../auth/domain/membership.dart';

/// Independent branches: a branch with its own accounts and data (treasury, customers, stock, staff...),
/// stored as a separate station `stations/{childId}` with `parentId`. It has no plan of its own: it runs
/// under the parent company's subscription. The parent keeps a registry in `stations/{parent}/childStations`.
final childStationsProvider = StreamProvider.family<List<Doc>, String>((ref, parentId) => FirebaseFirestore.instance
    .collection('stations')
    .doc(parentId)
    .collection('childStations')
    .snapshots()
    .map((s) => [for (final d in s.docs) Doc(d.id, d.data())]));

/// Creates the branch station, makes the creator its general manager and registers it under the parent, atomically.
Future<String> createIndependentBranch(WidgetRef ref, Membership parent, String name) async {
  final user = ref.read(authStateProvider).valueOrNull;
  if (user == null) throw 'سجّل الدخول أولاً';
  final db = FirebaseFirestore.instance;
  final st = db.collection('stations').doc();
  final b = db.batch();
  b.set(st, {
    'name': name,
    'status': 'active',
    'parentId': parent.tenantId,
    'parentName': parent.stationName,
    'ownerUid': user.uid,
    'createdAt': FieldValue.serverTimestamp(),
  });
  b.set(st.collection('members').doc(user.uid), {
    'uid': user.uid,
    'role': 'generalManager',
    'active': true,
    'email': user.email ?? '',
    'name': (user.displayName ?? '').trim(),
    'createdAt': FieldValue.serverTimestamp(),
  });
  b.set(db.collection('stations').doc(parent.tenantId).collection('childStations').doc(st.id), {
    'name': name,
    'ownerUid': user.uid,
    'createdAt': FieldValue.serverTimestamp(),
  });
  await softWait(b.commit());
  ref.invalidate(membershipsProvider);
  return st.id;
}

/// Switches the app to another station of the same group (a branch or the parent company).
Future<void> switchToStation(BuildContext context, WidgetRef ref, String tenantId) async {
  ref.invalidate(membershipsProvider);
  final list = await ref.read(membershipsProvider.future);
  final m = list.where((e) => e.tenantId == tenantId).firstOrNull;
  if (!context.mounted) return;
  if (m == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ليس لديك صلاحية دخول هذا الفرع')));
    return;
  }
  ref.read(selectedTenantProvider.notifier).state = m;
}

/// Section shown on the branches page.
class IndependentBranchesPanel extends ConsumerWidget {
  const IndependentBranchesPanel({super.key, required this.usedBranches});

  /// internal branches already counted against the plan's branch limit
  final int usedBranches;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(selectedTenantProvider);
    if (t == null) return const SizedBox.shrink();
    // inside a branch: show where it belongs and a way back to the main company
    if (t.isIndependentBranch) {
      return Panel(
        accent: AppColors.teal,
        child: Row(children: [
          const Icon(Icons.account_tree_rounded, color: AppColors.teal),
          const SizedBox(width: 10),
          Expanded(
            child: Text('هذا فرع مستقل تابع لـ ${t.parentName.isEmpty ? 'الشركة الأم' : t.parentName}.\nحساباته وبياناته منفصلة تماماً.',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          TextButton(onPressed: () => switchToStation(context, ref, t.parentId), child: const Text('الرجوع للرئيسية')),
        ]),
      );
    }
    final children = ref.watch(childStationsProvider(t.tenantId)).valueOrNull ?? const <Doc>[];
    final lic = ref.watch(licenseProvider);
    final full = lic.branchesCapReached(usedBranches + children.length);
    return Panel(
      accent: AppColors.teal,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.hub_rounded, color: AppColors.teal),
          const SizedBox(width: 8),
          const Expanded(child: Text('فروع مستقلة (حسابات منفصلة)', style: TextStyle(fontWeight: FontWeight.w800))),
          if (t.role.isOwnerLevel)
            TextButton.icon(
              onPressed: full ? null : () => showSheet(context, _NewBranchSheet(parent: t)),
              icon: const Icon(Icons.add),
              label: Text(full ? 'وصلت لحد الباقة' : 'فرع مستقل جديد'),
            ),
        ]),
        Text('الفرع المستقل له خزينة وعملاء ومخازن وموظفين ومستخدمين خاصين بيه، ويبدأ من الصفر. بيشتغل على نفس اشتراك الشركة.',
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 6),
        if (children.isEmpty) Text('لا توجد فروع مستقلة بعد', style: TextStyle(color: AppColors.faint)),
        for (final c in children)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.store_mall_directory_rounded, color: AppColors.teal),
            title: Text(c.s('name'), style: const TextStyle(fontWeight: FontWeight.w700)),
            trailing: TextButton(onPressed: () => switchToStation(context, ref, c.id), child: const Text('دخول الفرع')),
          ),
      ]),
    );
  }
}

class _NewBranchSheet extends ConsumerStatefulWidget {
  const _NewBranchSheet({required this.parent});
  final Membership parent;
  @override
  ConsumerState<_NewBranchSheet> createState() => _NewBranchSheetState();
}

class _NewBranchSheetState extends ConsumerState<_NewBranchSheet> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SheetForm(
      title: 'فرع مستقل جديد',
      button: 'إنشاء الفرع',
      onSave: () async {
        final n = _name.text.trim();
        if (n.isEmpty) throw 'اكتب اسم الفرع';
        await createIndependentBranch(ref, widget.parent, n);
      },
      children: [
        Text('هيتعمل الفرع بحسابات جديدة فاضية، وانت هتكون المدير العام له. تقدر تضيف له مستخدمين من شاشة المستخدمين جوه الفرع.',
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 12),
        appField(_name, 'اسم الفرع'),
      ],
    );
  }
}
