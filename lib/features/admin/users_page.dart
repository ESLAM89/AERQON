import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/roles.dart';
import '../../core/data/entity_repo.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/license/license.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import '../platform/platform_admin.dart';

class UsersPage extends ConsumerWidget {
  const UsersPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(docsProvider('members')).valueOrNull ?? const <Doc>[];
    final reqs = (ref.watch(docsProvider('joinRequests')).valueOrNull ?? const <Doc>[]).where((r) => r.s('status') == 'pending').toList();
    final me = ref.watch(authStateProvider).valueOrNull?.uid;
    final lic = ref.watch(licenseProvider);
    final active = members.where((m) => m.data['active'] != false).length;
    final full = lic.usersCapReached(active);
    return NavyScaffold(
      title: 'المستخدمون والصلاحيات',
      actions: [
        ExportButton(
          category: 'الإدارة',
          table: () => ExportTable(
            title: 'المستخدمون والصلاحيات',
            company: ref.read(companyProvider)?.s('legalName') ?? '',
            columns: const [ExportColumn('الاسم'), ExportColumn('البريد'), ExportColumn('الوظيفة'), ExportColumn('القسم'), ExportColumn('الحالة')],
            rows: [
              for (final m in members)
                [m.s('name'), m.s('email'), StationRole.fromString(m.s('role')).labelAr, StationRole.fromString(m.s('role')).category.labelAr, m.data['active'] != false ? 'نشط' : 'موقوف'],
            ],
          ),
        ),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Panel(
          accent: full ? AppColors.danger : AppColors.success,
          child: Row(children: [
            Icon(Icons.people_alt_rounded, color: full ? AppColors.danger : AppColors.success),
            const SizedBox(width: 10),
            Expanded(
              child: Text(lic.maxUsers == 0 ? 'المستخدمون النشطون: $active (بلا حد في باقتك)' : 'المستخدمون النشطون: $active من ${lic.maxUsers}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            if (full) TextButton(onPressed: () => context.push('/subscription'), child: const Text('ترقية الباقة')),
          ]),
        ),
        const SectionTitle('طلبات الانضمام'),
        if (reqs.isEmpty) const Panel(child: Text('لا توجد طلبات جديدة. يرسل الموظف الطلب من شاشة (غير مرتبط بمحطة) بعد إنشاء حسابه، بكود المحطة.')),
        for (final r in reqs) _RequestTile(r, blocked: full),
        const SectionTitle('الأعضاء'),
        for (final m in members) _MemberTile(m, isMe: m.id == me),
      ]),
    );
  }
}

class _RequestTile extends ConsumerStatefulWidget {
  const _RequestTile(this.req, {this.blocked = false});
  final Doc req;
  final bool blocked;
  @override
  ConsumerState<_RequestTile> createState() => _RequestTileState();
}

class _RequestTileState extends ConsumerState<_RequestTile> {
  late StationRole _role = StationRole.fromString(widget.req.s('requestedRole'));

  @override
  Widget build(BuildContext context) {
    final r = widget.req;
    return Panel(
      accent: AppColors.gold,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(r.s('name').isEmpty ? r.s('email') : r.s('name'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        Text(r.s('email'), textDirection: TextDirection.ltr, style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 10),
        DropdownButtonFormField<StationRole>(
          initialValue: _role,
          decoration: const InputDecoration(labelText: 'الوظيفة الممنوحة'),
          items: roleMenuItems(),
          onChanged: (v) => setState(() => _role = v ?? _role),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: PFilledButton(onPressed: widget.blocked ? null : () => ref.read(entityRepoProvider).approveJoin(r, _role.name), child: const Text('قبول'))),
          const SizedBox(width: 10),
          Expanded(child: POutlinedButton(onPressed: () => ref.read(entityRepoProvider).update('joinRequests', r.id, {'status': 'rejected'}), child: const Text('رفض'))),
        ]),
      ]),
    );
  }
}

class _MemberTile extends ConsumerWidget {
  const _MemberTile(this.m, {required this.isMe});
  final Doc m;
  final bool isMe;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(entityRepoProvider);
    final active = m.data['active'] != false;
    final name = m.s('name').isNotEmpty ? m.s('name') : (m.s('email').isNotEmpty ? m.s('email') : m.id);
    return Panel(
      accent: active ? AppColors.success : AppColors.faint,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(isMe ? '$name (أنت)' : name, style: const TextStyle(fontWeight: FontWeight.w800))),
          Switch(value: active, onChanged: isMe ? null : (v) => repo.update('members', m.id, {'active': v})),
        ]),
        DropdownButtonFormField<StationRole>(
          initialValue: StationRole.fromString(m.s('role')),
          decoration: const InputDecoration(labelText: 'الوظيفة'),
          items: roleMenuItems(),
          onChanged: isMe ? null : (v) => v == null ? null : repo.update('members', m.id, {'role': v.name}),
        ),
        if (!isMe)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: () => showSheet(context, MemberPermissionsSheet(tenantId: repo.tenantId, uid: m.id, member: m.data)),
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: Text((m.data['allowModules'] as List? ?? const []).isEmpty && (m.data['denyModules'] as List? ?? const []).isEmpty
                  ? 'الصلاحيات التفصيلية'
                  : 'الصلاحيات التفصيلية (معدّلة)'),
            ),
          ),
      ]),
    );
  }
}

/// Job choices grouped by department (department name as a disabled header row).
List<DropdownMenuItem<StationRole>> roleMenuItems() => [
      for (final (cat, roles) in StationRole.grouped()) ...[
        DropdownMenuItem<StationRole>(
          enabled: false,
          child: Text(cat.labelAr, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.muted)),
        ),
        for (final r in roles)
          DropdownMenuItem(
            value: r,
            child: Padding(padding: const EdgeInsetsDirectional.only(start: 12), child: Text(r.labelAr)),
          ),
      ],
    ];
