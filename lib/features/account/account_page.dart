import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import 'account_deletion.dart';

/// "حذف الحساب" and, for the company creator, "حذف الشركة بالكامل".
/// Reachable from المزيد and from the no-access screen (a user with no company can still delete the account).
class AccountPage extends ConsumerStatefulWidget {
  const AccountPage({super.key});
  @override
  ConsumerState<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends ConsumerState<AccountPage> {
  final _svc = AccountDeletion();
  bool _busy = false;

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _showError(Object e) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تعذّر الحذف'),
        content: Text(AccountDeletion.messageFor(e)),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('حسنًا'))],
      ),
    );
  }

  // ---------------- account ----------------

  Future<void> _deleteAccount() async {
    final isPassword = _svc.provider == 'password';
    final pass = TextEditingController();
    final word = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('حذف الحساب نهائيًا'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'هيتحذف حسابك وبيانات دخولك وعضويتك في كل الشركات، ومش هتقدر ترجّعه.\n'
                  'الحركات اللي سجلتها (تذاكر، تحصيل، مصروفات...) بتفضل عند الشركة لأنها ملكها.',
                ),
                const SizedBox(height: 12),
                if (isPassword) ...[
                  TextField(
                    controller: pass,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'كلمة المرور للتأكيد'),
                  ),
                  const SizedBox(height: 8),
                ] else
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text('هيطلب منك تسجيل الدخول مرة كمان للتأكيد.', style: TextStyle(fontSize: 12)),
                  ),
                TextField(
                  controller: word,
                  onChanged: (_) => set(() {}),
                  decoration: const InputDecoration(labelText: 'اكتب كلمة: حذف'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: word.text.trim() == 'حذف' ? () => Navigator.pop(c, true) : null,
              child: const Text('احذف حسابي'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      if (!await _svc.reauthenticate(password: pass.text)) return;
      await _svc.deleteAccount();
      ref.invalidate(membershipsProvider);
      _snack('تم حذف الحساب');
    } catch (e) {
      await _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------------- company ----------------

  Future<void> _deleteStation(String tenantId, String name) async {
    final typed = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('حذف الشركة بالكامل'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'هيتحذف كل حاجة في "$name": الإنتاج، الحسابات، العملاء، الموردين، المخازن، الموظفين، النسخ الاحتياطية السحابية، والمستخدمين.\n'
                  'الحذف نهائي ومفيش رجوع فيه. لو عايز تحتفظ بالبيانات، اعمل نسخة احتياطية على الجهاز الأول.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: typed,
                  onChanged: (_) => set(() {}),
                  decoration: InputDecoration(labelText: 'اكتب اسم الشركة للتأكيد', hintText: name),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: typed.text.trim() == name.trim() ? () => Navigator.pop(c, true) : null,
              child: const Text('احذف الشركة'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;

    final progress = ValueNotifier<String>('جاري التجهيز...');
    setState(() => _busy = true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
              const SizedBox(width: 16),
              Expanded(
                child: ValueListenableBuilder<String>(valueListenable: progress, builder: (_, v, __) => Text(v)),
              ),
            ],
          ),
        ),
      ),
    );
    Object? error;
    var count = 0;
    try {
      count = await _svc.deleteStation(tenantId, onProgress: (c, n) => progress.value = 'جاري الحذف... ($n سجل)');
    } catch (e) {
      error = e;
    }
    if (mounted) Navigator.of(context, rootNavigator: true).pop();
    if (mounted) setState(() => _busy = false);
    if (error != null) {
      await _showError(error);
      return;
    }
    _snack('تم حذف الشركة ($count سجل)');
    ref.read(selectedTenantProvider.notifier).state = null;
    ref.invalidate(membershipsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).valueOrNull;
    final tenant = ref.watch(selectedTenantProvider);
    return NavyScaffold(
      title: 'الحساب',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user?.displayName?.isNotEmpty == true ? user!.displayName! : 'حسابي',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 4),
                Text(user?.email ?? '', style: TextStyle(color: AppColors.muted)),
              ],
            ),
          ),
          if (tenant != null && user != null) _StationSection(tenantId: tenant.tenantId, uid: user.uid, busy: _busy, onDelete: _deleteStation),
          const SectionTitle('حذف الحساب'),
          Panel(
            accent: AppColors.danger,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('حذف حسابك وبيانات دخولك وعضويتك في كل الشركات بشكل نهائي.'),
                const SizedBox(height: 12),
                PFilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
                  onPressed: _busy ? null : _deleteAccount,
                  child: Text(_busy ? 'جاري الحذف...' : 'حذف الحساب'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown only to the user who created the current company.
class _StationSection extends StatelessWidget {
  const _StationSection({required this.tenantId, required this.uid, required this.busy, required this.onDelete});
  final String tenantId, uid;
  final bool busy;
  final Future<void> Function(String tenantId, String name) onDelete;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance.collection('stations').doc(tenantId).get(),
      builder: (context, snap) {
        final d = snap.data?.data();
        if (d == null || d['ownerUid'] != uid) return const SizedBox.shrink();
        final name = (d['name'] ?? '') as String;
        final resuming = d['deletingBy'] == uid;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('حذف الشركة بالكامل'),
            Panel(
              accent: AppColors.danger,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    resuming
                        ? 'حذف "$name" بدأ ولم يكتمل. اضغط للمتابعة من حيث توقف.'
                        : 'إنت منشئ "$name". تقدر تحذف الشركة وكل بياناتها ومستخدميها نهائيًا.',
                  ),
                  const SizedBox(height: 12),
                  if (!resuming)
                    POutlinedButton(onPressed: busy ? null : () => context.push('/backups'), child: const Text('اعمل نسخة احتياطية الأول')),
                  const SizedBox(height: 8),
                  PFilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
                    onPressed: busy ? null : () => onDelete(tenantId, name),
                    child: Text(resuming ? 'متابعة حذف الشركة' : 'حذف الشركة بالكامل'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
