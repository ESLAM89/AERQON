import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/roles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../data/auth_repository.dart';

const _icons = <StationRole, IconData>{
  StationRole.generalManager: Icons.trending_up_rounded,
  StationRole.manager: Icons.person_rounded,
  StationRole.lab: Icons.factory_rounded,
  StationRole.operations: Icons.settings_rounded,
  StationRole.storekeeper: Icons.warehouse_rounded,
  StationRole.qualityManager: Icons.verified_user_rounded,
  StationRole.accountant: Icons.calculate_rounded,
  StationRole.fleet: Icons.local_shipping_rounded,
  StationRole.reports: Icons.pie_chart_rounded,
  StationRole.support: Icons.headset_mic_rounded,
};

/// "Choose your job". Security: the choices are limited by the role stored in the user's membership
/// (server data); managers can open any view, everyone else only their own.
class RolePickerPage extends ConsumerStatefulWidget {
  const RolePickerPage({super.key});
  @override
  ConsumerState<RolePickerPage> createState() => _RolePickerPageState();
}

class _RolePickerPageState extends ConsumerState<RolePickerPage> {
  StationRole? _sel;

  @override
  Widget build(BuildContext context) {
    final tenant = ref.watch(selectedTenantProvider);
    if (tenant == null) return const SizedBox.shrink();
    final allowed = tenant.roles;

    // Single possible view (e.g. lab user): skip this screen.
    if (allowed.length == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(activeRoleProvider.notifier).state = allowed.first);
    }
    _sel ??= allowed.contains(tenant.role) ? tenant.role : allowed.first;

    return Scaffold(
      backgroundColor: AppColors.navy,
      body: Column(children: [
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 36),
            child: Column(children: const [
              AerqonLogo(scale: .85),
              SizedBox(height: 10),
              Text('Build Trust .. Build Stronger',
                  style: TextStyle(color: Colors.white, fontStyle: FontStyle.italic)),
            ]),
          ),
        ),
        Expanded(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
            ),
            child: SingleChildScrollView(
              child: Column(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 12),
                  decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(30)),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.person, color: Colors.white),
                    SizedBox(width: 12),
                    Text('اختر وظيفتك',
                        style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                  ]),
                ),
                const SizedBox(height: 10),
                const Text('من فضلك اختر الوظيفة الخاصة بك للمتابعة'),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 2.4,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  children: [
                    for (final r in StationRole.picker)
                      _RoleTile(
                        role: r,
                        selected: _sel == r,
                        enabled: allowed.contains(r),
                        onTap: () => setState(() => _sel = r),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                PFilledButton(
                  onPressed: () => ref.read(activeRoleProvider.notifier).state = _sel,
                  child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('متابعة'),
                    SizedBox(width: 8),
                    Icon(Icons.chevron_left),
                  ]),
                ),
                TextButton.icon(
                  onPressed: () => ref.read(authRepositoryProvider).signOut(),
                  icon: const Icon(Icons.chevron_right),
                  label: const Text('عودة إلى تسجيل الدخول'),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _RoleTile extends StatelessWidget {
  const _RoleTile({required this.role, required this.selected, required this.enabled, required this.onTap});
  final StationRole role;
  final bool selected, enabled;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: enabled ? 1 : .4,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: enabled ? onTap : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: selected ? AppColors.blueTint : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: selected ? AppColors.navy : AppColors.border, width: selected ? 2 : 1),
            ),
            child: Row(children: [
              Icon(_icons[role], color: AppColors.navy, size: 30),
              const SizedBox(width: 8),
              Expanded(child: Text(role.labelAr, style: const TextStyle(fontWeight: FontWeight.w700))),
              Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: selected ? AppColors.navy : Colors.black26),
            ]),
          ),
        ),
      );
}
