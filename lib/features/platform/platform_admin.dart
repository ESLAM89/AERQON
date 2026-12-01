import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/roles.dart';
import '../../core/config/app_config.dart';
import '../../core/data/write_util.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';

/// The platform developer (you): any user with a document platformAdmins/{uid}.
/// Create that document once by hand in the Firebase console (Firestore -> platformAdmins -> your uid).
final isPlatformAdminProvider = StreamProvider<bool>((ref) {
  final u = ref.watch(authStateProvider).valueOrNull;
  if (u == null) return Stream.value(false);
  // live: adding / removing the document takes effect without signing out
  return FirebaseFirestore.instance
      .collection('platformAdmins')
      .doc(u.uid)
      .snapshots()
      .map((d) => d.exists)
      .handleError((Object _) {}); // rules not deployed / no access -> stays false
});

final _db = FirebaseFirestore.instance;

/// All companies (stations) on the platform.
final allStationsProvider = StreamProvider<List<DocumentSnapshot<Map<String, dynamic>>>>((ref) {
  if (ref.watch(isPlatformAdminProvider).valueOrNull != true) return Stream.value(const []);
  return _db.collection('stations').snapshots().map((s) => s.docs);
});

final _stationDoc = StreamProvider.autoDispose.family<Map<String, dynamic>?, String>(
    (ref, id) => _db.collection('stations').doc(id).snapshots().map((d) => d.data()));
final _stationMembers = StreamProvider.autoDispose.family<List<QueryDocumentSnapshot<Map<String, dynamic>>>, String>(
    (ref, id) => _db.collection('stations').doc(id).collection('members').snapshots().map((s) => s.docs));
final _stationRequests = StreamProvider.autoDispose.family<List<QueryDocumentSnapshot<Map<String, dynamic>>>, String>(
    (ref, id) => _db.collection('stations').doc(id).collection('upgradeRequests').snapshots().map((s) => s.docs));

String planLabel(Map<String, dynamic> s) {
  final plan = '${s['plan'] ?? 'legacy'}';
  return switch (plan) {
    'trial' => 'تجريبي',
    'paid' => 'مدفوع - ${planOf(s['tier'] as String?)?.title ?? 'مخصص'}',
    'suspended' => 'موقوف',
    _ => 'قديم (كامل)',
  };
}

int trialDaysLeft(Map<String, dynamic> s) {
  final created = (s['createdAt'] as Timestamp?)?.toDate();
  final days = (s['trialDays'] as num?)?.toInt() ?? 7;
  if (created == null) return days;
  final left = created.add(Duration(days: days)).difference(DateTime.now());
  return left.isNegative ? 0 : (left.inHours / 24).ceil();
}

class PlatformPage extends ConsumerStatefulWidget {
  const PlatformPage({super.key});
  @override
  ConsumerState<PlatformPage> createState() => _PlatformPageState();
}

class _PlatformPageState extends ConsumerState<PlatformPage> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final admin = ref.watch(isPlatformAdminProvider);
    if (admin.valueOrNull != true) {
      return NavyScaffold(
        title: 'لوحة المطور',
        child: EmptyState(
          icon: Icons.lock_outline_rounded,
          text: admin.isLoading ? 'جاري التحقق...' : 'هذه الشاشة لمطور المنصة فقط.\nأضف مستندك في platformAdmins من Firebase Console.',
        ),
      );
    }
    final stations = (ref.watch(allStationsProvider).valueOrNull ?? const [])
        .where((s) => _q.isEmpty || '${s.data()?['name']} ${s.id}'.contains(_q))
        .toList();
    int count(bool Function(Map<String, dynamic>) f) => stations.where((s) => f(s.data() ?? const {})).length;
    return NavyScaffold(
      title: 'لوحة المطور',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        kpiGrid(context, [
          KpiTile('الشركات', '${stations.length}', 'شركة', Icons.business_rounded, AppColors.primaryBright, AppColors.blueTint),
          KpiTile('تجريبي', '${count((d) => d['plan'] == 'trial')}', 'شركة', Icons.hourglass_bottom_rounded, AppColors.warning, AppColors.orangeTint),
          KpiTile('مدفوع', '${count((d) => d['plan'] == 'paid')}', 'شركة', Icons.verified_rounded, AppColors.success, AppColors.greenTint),
        ]),
        const SizedBox(height: 12),
        TextField(onChanged: (v) => setState(() => _q = v.trim()), decoration: const InputDecoration(hintText: 'ابحث باسم الشركة أو الكود', prefixIcon: Icon(Icons.search_rounded))),
        const SizedBox(height: 12),
        for (final s in stations)
          Builder(builder: (_) {
            final d = s.data() ?? const <String, dynamic>{};
            final trial = d['plan'] == 'trial';
            return Panel(
              padding: EdgeInsets.zero,
              child: ListTile(
                onTap: () => context.push('/platform/${s.id}'),
                leading: IconBox(Icons.factory_rounded, trial ? AppColors.warning : (d['plan'] == 'suspended' ? AppColors.danger : AppColors.success)),
                title: Text('${d['name'] ?? s.id}', style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(d['parentId'] != null ? 'فرع مستقل من ${d['parentName'] ?? ''} - يتبع اشتراك الشركة الأم' : '${planLabel(d)}${trial ? ' - متبقي ${trialDaysLeft(d)} يوم' : ''}${d['paidUntil'] != null ? ' - حتى ${dateStr(d['paidUntil'])}' : ''}',
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
                trailing: const Icon(Icons.chevron_left_rounded),
              ),
            );
          }),
      ]),
    );
  }
}

/// One company: plan, trial, features, limits, members and their permissions.
class PlatformStationPage extends ConsumerStatefulWidget {
  const PlatformStationPage(this.id, {super.key});
  final String id;
  @override
  ConsumerState<PlatformStationPage> createState() => _PlatformStationPageState();
}

class _PlatformStationPageState extends ConsumerState<PlatformStationPage> {
  bool _busy = false;

  DocumentReference<Map<String, dynamic>> get _st => _db.collection('stations').doc(widget.id);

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

  /// Activates a paid plan: its features and limits, valid until [until].
  Future<void> _activate(Plan p, DateTime until) => softWait(_st.update({
        'plan': 'paid',
        'status': 'active',
        'tier': p.tier,
        'features': p.features,
        'limits': {'maxUsers': p.maxUsers, 'maxBranches': p.maxBranches, 'maxTickets': 0},
        'paidUntil': Timestamp.fromDate(until),
        'licenseUpdatedAt': FieldValue.serverTimestamp(),
      }));

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(_stationDoc(widget.id)).valueOrNull;
    if (d == null) return const NavyScaffold(title: 'شركة', child: Center(child: CircularProgressIndicator()));
    final features = {for (final f in (d['features'] as List?) ?? const []) '$f'};
    final limits = (d['limits'] as Map?) ?? const {};
    final members = ref.watch(_stationMembers(widget.id)).valueOrNull ?? const [];
    final requests = ref.watch(_stationRequests(widget.id)).valueOrNull ?? const [];

    return NavyScaffold(
      title: '${d['name'] ?? widget.id}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(planLabel(d), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            if (d['plan'] == 'trial') Text('متبقي ${trialDaysLeft(d)} يوم من ${d['trialDays'] ?? 7} - حد البونات ${limits['maxTickets'] ?? '-'}'),
            if (d['paidUntil'] != null) Text('الاشتراك حتى ${dateStr(d['paidUntil'])}'),
            Text('المستخدمون: ${members.length}${(limits['maxUsers'] ?? 0) == 0 ? '' : ' من ${limits['maxUsers']}'}'),
            SelectableText('كود الشركة: ${widget.id}', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ),
        if (requests.isNotEmpty) ...[
          const SectionTitle('طلبات التفعيل من العميل'),
          for (final r in requests)
            Panel(
              accent: AppColors.gold,
              child: Text('${r.data()['email'] ?? ''}: ${(r.data()['features'] as List? ?? const []).join('، ')} - ${dateStr(r.data()['createdAt'])}'),
            ),
        ],
        const SectionTitle('تفعيل النسخة الكاملة'),
        for (final p in kPlans)
          Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(Icons.workspace_premium_rounded, color: p.color),
              title: Text('باقة ${p.title}', style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${p.desc}\nمستخدمين: ${p.maxUsers == 0 ? 'بلا حد' : p.maxUsers} - فروع: ${p.maxBranches == 0 ? 'بلا حد' : p.maxBranches}',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              isThreeLine: true,
              trailing: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
                onPressed: _busy
                    ? null
                    : () async {
                        final until = await showDatePicker(
                          context: context,
                          helpText: 'الاشتراك ساري حتى',
                          initialDate: DateTime.now().add(const Duration(days: 365)),
                          firstDate: DateTime.now(),
                          lastDate: DateTime(2100),
                        );
                        if (until != null) await _run(() => _activate(p, until), 'تم تفعيل باقة ${p.title}');
                      },
                child: const Text('تفعيل'),
              ),
            ),
          ),
        const SectionTitle('التجربة والإيقاف'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final n in [7, 14, 30])
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run(
                      () => softWait(_st.update({'plan': 'trial', 'status': 'active', 'trialDays': ((d['trialDays'] as num?)?.toInt() ?? 7) + n})),
                      'تم مد التجربة $n يوم'),
              child: Text('مد التجربة $n يوم'),
            ),
          OutlinedButton(
            onPressed: _busy ? null : () => _run(() => softWait(_st.update({'limits.maxTickets': 0})), 'تم إلغاء حد البونات'),
            child: const Text('إلغاء حد البونات'),
          ),
          if (d['plan'] != 'suspended')
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
              onPressed: _busy ? null : () => _run(() => softWait(_st.update({'plan': 'suspended'})), 'تم إيقاف الشركة'),
              child: const Text('إيقاف الاشتراك'),
            ),
        ]),
        const SectionTitle('الوحدات المفعّلة'),
        Panel(
          child: Column(children: [
            for (final f in kFeatures)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: features.contains(f.slug),
                title: Text(f.title),
                onChanged: _busy
                    ? null
                    : (v) => _run(() => softWait(_st.update({'features': v ? FieldValue.arrayUnion([f.slug]) : FieldValue.arrayRemove([f.slug])})), v ? 'تم التفعيل' : 'تم الإلغاء'),
              ),
          ]),
        ),
        const SectionTitle('المستخدمون وصلاحياتهم'),
        for (final m in members)
          Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              title: Text('${m.data()['name'] ?? ''} ${m.data()['email'] ?? ''}'.trim(), style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${StationRole.fromString(m.data()['role'] as String?).labelAr}${m.data()['active'] == false ? ' - موقوف' : ''}'),
              trailing: const Icon(Icons.tune_rounded),
              onTap: () => showSheet(context, MemberPermissionsSheet(tenantId: widget.id, uid: m.id, member: m.data())),
            ),
          ),
      ]),
    );
  }
}

/// Job, active flag and per-module access (default / allowed / denied) of one member.
class MemberPermissionsSheet extends StatefulWidget {
  const MemberPermissionsSheet({super.key, required this.tenantId, required this.uid, required this.member});
  final String tenantId, uid;
  final Map<String, dynamic> member;
  @override
  State<MemberPermissionsSheet> createState() => _MemberPermissionsSheetState();
}

class _MemberPermissionsSheetState extends State<MemberPermissionsSheet> {
  late StationRole _role = StationRole.fromString(widget.member['role'] as String?);
  late bool _active = widget.member['active'] != false;
  late final Set<String> _allow = {for (final e in (widget.member['allowModules'] as List?) ?? const []) '$e'};
  late final Set<String> _deny = {for (final e in (widget.member['denyModules'] as List?) ?? const []) '$e'};

  Future<void> _save() async {
    await softWait(_db.collection('stations').doc(widget.tenantId).collection('members').doc(widget.uid).update({
      'role': _role.name,
      'active': _active,
      'allowModules': _allow.toList(),
      'denyModules': _deny.toList(),
      'allowCollections': collectionsOf(_allow),
      'denyCollections': collectionsOf(_deny),
    }));
  }

  @override
  Widget build(BuildContext context) => SheetForm(
        title: 'صلاحيات ${widget.member['name'] ?? widget.member['email'] ?? ''}',
        onSave: _save,
        children: [
          DropdownButtonFormField<StationRole>(
            initialValue: _role,
            decoration: const InputDecoration(labelText: 'الوظيفة'),
            items: [for (final r in StationRole.values) DropdownMenuItem(value: r, child: Text('${r.labelAr} - ${r.category.labelAr}'))],
            onChanged: (v) => setState(() => _role = v ?? _role),
          ),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _active, onChanged: (v) => setState(() => _active = v), title: const Text('الحساب نشط')),
          Text('لكل شاشة: حسب الوظيفة، أو مسموح دائماً، أو ممنوع دائماً.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 8),
          for (final e in kAssignableModules.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: e.value, style: const TextStyle(fontWeight: FontWeight.w700)),
                    TextSpan(
                        text: _role.canByDefault(e.key) ? '  (مسموح للوظيفة)' : '  (غير مسموح للوظيفة)',
                        style: TextStyle(fontSize: 11, color: AppColors.muted)),
                  ])),
                ),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: const [
                    ButtonSegment(value: 0, label: Text('افتراضي')),
                    ButtonSegment(value: 1, icon: Icon(Icons.check_rounded, size: 16)),
                    ButtonSegment(value: 2, icon: Icon(Icons.block_rounded, size: 16)),
                  ],
                  selected: {_allow.contains(e.key) ? 1 : (_deny.contains(e.key) ? 2 : 0)},
                  onSelectionChanged: (s) => setState(() {
                    _allow.remove(e.key);
                    _deny.remove(e.key);
                    if (s.first == 1) _allow.add(e.key);
                    if (s.first == 2) _deny.add(e.key);
                  }),
                ),
              ]),
            ),
        ],
      );
}
