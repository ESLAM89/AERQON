import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../platform/platform_admin.dart';
import '../data/auth_repository.dart';
import '../domain/membership.dart';

class StationPickerPage extends ConsumerWidget {
  const StationPickerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final memberships = ref.watch(membershipsProvider).valueOrNull ?? const <Membership>[];

    // Single station: enter directly.
    if (memberships.length == 1 && memberships.first.canEnter) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(selectedTenantProvider.notifier).state = memberships.first;
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('اختيار المحطة'),
        actions: [
          if (ref.watch(isPlatformAdminProvider).valueOrNull == true)
            IconButton(tooltip: 'لوحة المطور', icon: const Icon(Icons.developer_mode_rounded), onPressed: () => context.push('/platform')),
          IconButton(
            tooltip: 'تسجيل الخروج',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
          ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: memberships.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final m = memberships[i];
          return Card(
            child: ListTile(
              leading: Icon(m.isIndependentBranch ? Icons.store_mall_directory_rounded : Icons.factory_outlined),
              title: Text(m.stationName),
              subtitle: Text([
                if (m.isIndependentBranch) 'فرع مستقل - ${m.parentName}',
                m.canEnter ? m.role.labelAr : 'الاشتراك غير فعّال - تواصل مع الإدارة',
              ].join(' • ')),
              trailing: const Icon(Icons.chevron_left),
              enabled: m.canEnter,
              onTap: () => ref.read(selectedTenantProvider.notifier).state = m,
            ),
          );
        },
      ),
    );
  }
}
