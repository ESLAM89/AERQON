import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/roles.dart';
import '../../core/data/entity_repo.dart';
import '../../core/data/write_util.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';

/// In-app notifications: stations/{t}/notifications/{id}
///   {type, title, body, route, roles[] (audience by job) or uid (one person), readBy[], createdAt, createdBy}
/// Visible while the app is open (bell + list). Phone push notifications need Firebase Cloud Functions (Blaze plan).
enum NotifType {
  pourFinished('انتهاء صبة', Icons.check_circle_rounded, AppColors.success),
  joinRequest('طلب انضمام', Icons.person_add_alt_1_rounded, AppColors.info),
  editRequest('طلب تعديل مالي', Icons.edit_note_rounded, AppColors.warning),
  editDecision('قرار تعديل مالي', Icons.fact_check_rounded, AppColors.violet),
  workOrder('أمر تشغيل', Icons.engineering_rounded, AppColors.accent),
  workOrderDecision('رد على أمر تشغيل', Icons.assignment_turned_in_rounded, AppColors.teal),
  stockCount('جرد مخزن', Icons.inventory_rounded, AppColors.primaryBright),
  finance('مالية', Icons.payments_rounded, AppColors.pink);

  const NotifType(this.labelAr, this.icon, this.color);
  final String labelAr;
  final IconData icon;
  final Color color;
}

const kManagers = ['manager', 'generalManager'];
const kFinanceApprovers = ['manager', 'generalManager', 'financeManager', 'auditor'];
const kFinanceTeam = ['manager', 'generalManager', 'financeManager', 'auditor', 'accountant'];

class NotificationsRepo {
  NotificationsRepo(this.base);
  final EntityRepo base;

  /// Fire-and-forget: a notification must never block or fail the action that caused it.
  void notify(NotifType type, String title, String body, {String route = '', List<String> roles = const [], String? uid}) {
    if (base.tenantId.isEmpty) return;
    softWait(base.col('notifications').doc().set({
      'type': type.name,
      'title': title,
      'body': body,
      'route': route,
      'roles': roles,
      if (uid != null) 'uid': uid,
      'readBy': <String>[],
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': base.uid,
    })).catchError((_) {});
  }

  Future<void> markRead(List<String> ids) async {
    for (final id in ids) {
      await softWait(base.col('notifications').doc(id).update({'readBy': FieldValue.arrayUnion([base.uid])}));
    }
  }
}

final notificationsRepoProvider = Provider<NotificationsRepo>((ref) => NotificationsRepo(ref.watch(entityRepoProvider)));

/// Notifications addressed to me (one of my jobs, or my user id), newest first.
final myNotificationsProvider = Provider<List<Doc>>((ref) {
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  final t = ref.watch(selectedTenantProvider);
  if (uid == null || t == null) return const [];
  final roles = {for (final r in t.roles) r.name};
  final all = ref.watch(docsProvider('notifications')).valueOrNull ?? const <Doc>[];
  return all.where((n) {
    if (n.s('createdBy') == uid) return false;
    if (n.s('uid').isNotEmpty) return n.s('uid') == uid;
    final aud = (n.data['roles'] as List? ?? const []).map((e) => '$e');
    return aud.any(roles.contains);
  }).take(200).toList();
});

final unreadCountProvider = Provider<int>((ref) {
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  return ref.watch(myNotificationsProvider).where((n) => !((n.data['readBy'] as List?) ?? const []).contains(uid)).length;
});

/// App-bar bell with the unread badge.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(unreadCountProvider);
    return IconButton(
      tooltip: 'الإشعارات',
      onPressed: () => context.push('/notifications'),
      icon: Badge(isLabelVisible: n > 0, label: Text(n > 99 ? '99+' : '$n'), child: const Icon(Icons.notifications_none_rounded)),
    );
  }
}

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(myNotificationsProvider);
    final uid = ref.watch(authStateProvider).valueOrNull?.uid;
    final role = ref.watch(activeRoleProvider);
    final unread = list.where((n) => !((n.data['readBy'] as List?) ?? const []).contains(uid)).map((n) => n.id).toList();
    return NavyScaffold(
      title: 'الإشعارات',
      actions: [
        if (unread.isNotEmpty)
          TextButton(onPressed: () => ref.read(notificationsRepoProvider).markRead(unread), child: const Text('تعليم الكل كمقروء')),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (role != null && (role.canApproveFinance || role.can('dailySummary')))
          Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const IconBox(Icons.summarize_rounded, AppColors.primaryBright),
              title: const Text('ملخص حسابات اليوم', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: const Text('الإنتاج والمبيعات والتحصيل والمصروفات والخزينة لليوم'),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: () => context.push('/daily-summary'),
            ),
          ),
        if (list.isEmpty) const EmptyState(icon: Icons.notifications_off_outlined, text: 'لا توجد إشعارات'),
        for (final n in list)
          Builder(builder: (_) {
            final type = NotifType.values.where((t) => t.name == n.s('type')).firstOrNull ?? NotifType.finance;
            final isUnread = unread.contains(n.id);
            return Panel(
              padding: EdgeInsets.zero,
              accent: isUnread ? type.color : null,
              child: ListTile(
                leading: IconBox(type.icon, type.color, size: 40),
                title: Text(n.s('title'), style: TextStyle(fontWeight: isUnread ? FontWeight.w800 : FontWeight.w600, color: AppColors.ink)),
                subtitle: Text('${n.s('body')}\n${type.labelAr} - ${dateStr(n.data['createdAt'])} ${timeStr(n.data['createdAt'])}',
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
                isThreeLine: true,
                onTap: () {
                  if (isUnread) ref.read(notificationsRepoProvider).markRead([n.id]);
                  if (n.s('route').isNotEmpty) context.push(n.s('route'));
                },
              ),
            );
          }),
      ]),
    );
  }
}

/// Role helpers used by other features.
bool hasAnyRole(Set<StationRole> roles, List<String> names) => roles.any((r) => names.contains(r.name));
