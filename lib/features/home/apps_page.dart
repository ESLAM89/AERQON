import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/license/license.dart';
import '../../core/modules/catalog.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';

/// ERP app launcher: every module grouped by category, with search. Locked apps lead to the plan screen.
class AppsPage extends ConsumerStatefulWidget {
  const AppsPage({super.key});
  @override
  ConsumerState<AppsPage> createState() => _AppsPageState();
}

class _AppsPageState extends ConsumerState<AppsPage> {
  String _q = '';
  String? _cat; // null = all categories

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(activeRoleProvider);
    final lic = ref.watch(licenseProvider);
    final all = visibleCategories(role, lic);
    final cats = visibleCategories(role, lic, query: _q).where((c) => _cat == null || c.id == _cat).toList();
    final w = MediaQuery.sizeOf(context).width - (isWide(context) ? 264 : 0);
    final cols = (w / 132).floor().clamp(3, 8);

    return NavyScaffold(
      title: 'التطبيقات',
      tab: 1,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: const InputDecoration(hintText: 'ابحث عن تطبيق أو شاشة...', prefixIcon: Icon(Icons.search_rounded)),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 38,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            _chip('الكل', null, Icons.apps_rounded, AppColors.blue),
            for (final c in all) _chip(c.title, c.id, c.icon, c.color),
          ]),
        ),
        const SizedBox(height: 8),
        if (cats.isEmpty) const EmptyState(icon: Icons.search_off_rounded, text: 'لا توجد تطبيقات مطابقة'),
        for (final c in cats) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 16, 2, 10),
            child: Row(children: [
              Icon(c.icon, size: 18, color: c.color),
              const SizedBox(width: 8),
              Text(c.title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.ink)),
              const SizedBox(width: 8),
              Expanded(child: Divider(color: AppColors.border)),
            ]),
          ),
          GridView.count(
            crossAxisCount: cols,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: .95,
            children: [
              for (var i = 0; i < c.modules.length; i++)
                Appear(index: i, child: _AppTile(c.modules[i], c.color, locked: accessOf(c.modules[i], role, lic) == ModuleAccess.locked)),
            ],
          ),
        ],
        const SizedBox(height: 16),
      ]),
    );
  }

  Widget _chip(String label, String? id, IconData icon, Color color) {
    final sel = _cat == id;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: FilterChip(
        selected: sel,
        showCheckmark: false,
        avatar: Icon(icon, size: 16, color: sel ? AppColors.blue : color),
        label: Text(label),
        onSelected: (_) => setState(() => _cat = sel ? null : id),
      ),
    );
  }
}

class _AppTile extends StatelessWidget {
  const _AppTile(this.m, this.color, {required this.locked});
  final AppModule m;
  final Color color;
  final bool locked;
  @override
  Widget build(BuildContext context) => PressScale(
        enabled: true,
        child: Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => context.push(locked ? '/subscription' : m.route),
            child: Container(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
              padding: const EdgeInsets.all(8),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Stack(clipBehavior: Clip.none, children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: locked ? [AppColors.faint, AppColors.muted] : [color.withValues(alpha: .85), color],
                      ),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(m.icon, color: Colors.white, size: 27),
                  ),
                  if (locked)
                    const PositionedDirectional(
                      end: -6,
                      top: -6,
                      child: CircleAvatar(radius: 10, backgroundColor: AppColors.gold, child: Icon(Icons.lock_rounded, size: 12, color: Colors.white)),
                    ),
                ]),
                const SizedBox(height: 8),
                Text(m.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: locked ? AppColors.muted : AppColors.ink, height: 1.3)),
              ]),
            ),
          ),
        ),
      );
}
