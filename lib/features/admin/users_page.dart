import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/roles.dart';
import '../../core/data/entity_repo.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';

class UsersPage extends ConsumerWidget {
  const UsersPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(docsProvider('members')).valueOrNull ?? const <Doc>[];
    final reqs = (ref.watch(docsProvider('joinRequests')).valueOrNull ?? const <Doc>[]).where((r) => r.s('status') == 'pending').toList();
    final me = ref.watch(authStateProvider).valueOrNull?.uid;
    return NavyScaffold(
      title: 'المستخدمون والصلاحيات',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionTitle('طلبات الانضمام'),
        if (reqs.isEmpty) const Panel(child: Text('لا توجد طلبات جديدة. يرسل الموظف الطلب من شاشة (غير مرتبط بمحطة) بعد إنشاء حسابه، بكود المحطة.')),
        for (final r in reqs) _RequestTile(r),
        const SectionTitle('الأعضاء'),
        for (final m in members) _MemberTile(m, isMe: m.id == me),
      ]),
    );
  }
}

class _RequestTile extends ConsumerStatefulWidget {
  const _RequestTile(this.req);
  final Doc req;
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
        Text(r.s('email'), textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 10),
        DropdownButtonFormField<StationRole>(
          value: _role,
          decoration: const InputDecoration(labelText: 'الوظيفة الممنوحة'),
          items: [for (final x in StationRole.values) DropdownMenuItem(value: x, child: Text(x.labelAr))],
          onChanged: (v) => setState(() => _role = v ?? _role),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: PFilledButton(onPressed: () => ref.read(entityRepoProvider).approveJoin(r, _role.name), child: const Text('قبول'))),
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
      accent: active ? AppColors.success : Colors.black26,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(isMe ? '$name (أنت)' : name, style: const TextStyle(fontWeight: FontWeight.w800))),
          Switch(value: active, onChanged: isMe ? null : (v) => repo.update('members', m.id, {'active': v})),
        ]),
        DropdownButtonFormField<StationRole>(
          value: StationRole.fromString(m.s('role')),
          decoration: const InputDecoration(labelText: 'الوظيفة'),
          items: [for (final x in StationRole.values) DropdownMenuItem(value: x, child: Text(x.labelAr))],
          onChanged: isMe ? null : (v) => v == null ? null : repo.update('members', m.id, {'role': v.name}),
        ),
      ]),
    );
  }
}
