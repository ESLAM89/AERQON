import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/notifications/notifications.dart';
import '../data/sync_status.dart';
import '../license/license.dart';
import '../config/app_config.dart';
import '../modules/catalog.dart';
import '../theme/app_colors.dart';
import '../util/fmt.dart';

/// Width from which the ERP sidebar replaces the bottom navigation.
const kWideLayout = 1000.0;
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= kWideLayout;

class AerqonLogo extends StatelessWidget {
  const AerqonLogo({super.key, this.scale = 1, this.light = true});
  final double scale;
  final bool light;
  @override
  Widget build(BuildContext context) {
    final fg = light ? Colors.white : AppColors.ink;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Image.asset(kBrandMark, width: 64 * scale, filterQuality: FilterQuality.medium),
        SizedBox(height: 8 * scale),
        Text('AERQON', style: TextStyle(color: fg, fontSize: 28 * scale, fontWeight: FontWeight.w900, letterSpacing: 5, height: 1.1)),
        Container(width: 22 * scale, height: 2.5 * scale, margin: EdgeInsets.symmetric(vertical: 5 * scale), color: kBrandOrange),
        Text('READY MIX ERP',
            style: TextStyle(color: fg.withValues(alpha: .7), fontSize: 10 * scale, fontWeight: FontWeight.w600, letterSpacing: 2)),
      ]),
    );
  }
}

/// New AERQON brand (same as the launcher icon).
const kBrandMark = 'assets/images/brand_mark.png';
const kBrandDark = Color(0xFF161417);
const kBrandOrange = Color(0xFFF26A21);

/// Small square brand mark used in headers and the sidebar.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 36});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * .16),
        decoration: BoxDecoration(color: kBrandDark, borderRadius: BorderRadius.circular(size * .28)),
        child: Image.asset(kBrandMark, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
      );
}

/// Soft "press in" animation for any tappable child.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, required this.enabled});
  final Widget child;
  final bool enabled;
  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;
  void _set(bool v) {
    if (widget.enabled && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(scale: _down ? .97 : 1, duration: const Duration(milliseconds: 110), curve: Curves.easeOut, child: widget.child),
      );
}

class PFilledButton extends StatelessWidget {
  const PFilledButton({super.key, required this.onPressed, required this.child, this.style});
  final VoidCallback? onPressed;
  final Widget child;
  final ButtonStyle? style;
  @override
  Widget build(BuildContext context) =>
      PressScale(enabled: onPressed != null, child: FilledButton(onPressed: onPressed, style: style, child: child));
}

class POutlinedButton extends StatelessWidget {
  const POutlinedButton({super.key, required this.onPressed, required this.child, this.style});
  final VoidCallback? onPressed;
  final Widget child;
  final ButtonStyle? style;
  @override
  Widget build(BuildContext context) =>
      PressScale(enabled: onPressed != null, child: OutlinedButton(onPressed: onPressed, style: style, child: child));
}

/// Offline / syncing / synced indicator.
class SyncBadge extends ConsumerWidget {
  const SyncBadge({super.key, this.light = false, this.compact = false});
  final bool light, compact;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(syncStatusProvider).valueOrNull ?? SyncStatus.syncing;
    final (icon, text, color) = switch (st) {
      SyncStatus.synced => (Icons.cloud_done_rounded, 'تمت المزامنة', AppColors.success),
      SyncStatus.syncing => (Icons.cloud_sync_rounded, 'جاري المزامنة', AppColors.warning),
      SyncStatus.offline => (Icons.cloud_off_rounded, 'أوفلاين - محفوظ', AppColors.danger),
    };
    if (compact) return Tooltip(message: text, child: Icon(icon, size: 20, color: color));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
          color: light ? Colors.white.withValues(alpha: .92) : AppColors.tint(color), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
      ]),
    );
  }
}

/// Station/branch switcher: the main company and its independent branches are separate stations,
/// each with its own data. Shown when the user can enter more than one station of the same company.
class BranchSwitcher extends ConsumerWidget {
  const BranchSwitcher({super.key, this.dense = false});
  final bool dense;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(selectedTenantProvider);
    if (t == null) return const SizedBox.shrink();
    final root = t.parentId.isNotEmpty ? t.parentId : t.tenantId;
    final group = [
      for (final m in ref.watch(membershipsProvider).valueOrNull ?? const [])
        if (m.canEnter && (m.tenantId == root || m.parentId == root)) m,
    ];
    if (group.length < 2) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      tooltip: 'الفرع',
      onSelected: (id) {
        final m = group.firstWhere((e) => e.tenantId == id);
        if (m.tenantId != t.tenantId) ref.read(selectedTenantProvider.notifier).state = m;
      },
      itemBuilder: (_) => [
        for (final m in group)
          PopupMenuItem(
            value: m.tenantId,
            child: Text('${m.isIndependentBranch ? 'فرع: ' : 'الرئيسية: '}${m.stationName}',
                style: TextStyle(fontWeight: m.tenantId == t.tenantId ? FontWeight.w800 : FontWeight.w400)),
          ),
      ],
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: dense ? 4 : 7),
        decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.account_tree_rounded, size: 16, color: AppColors.blue),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(t.stationName,
                overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.ink)),
          ),
          Icon(Icons.expand_more_rounded, size: 18, color: AppColors.muted),
        ]),
      ),
    );
  }
}

/// Standard ERP screen: flat app bar, neutral background, sidebar on wide screens and bottom
/// navigation on phones (pass [tab] on root pages). Name kept for compatibility with older pages.
class NavyScaffold extends StatelessWidget {
  const NavyScaffold({
    super.key,
    required this.title,
    required this.child,
    this.action,
    this.actions = const [],
    this.bottom,
    this.scroll = true,
    this.tab,
    this.fab,
  });
  final String title;
  final Widget child;
  final IconData? action; // kept for compatibility, unused
  final List<Widget> actions;
  final Widget? bottom;
  final bool scroll;
  final int? tab;
  final Widget? fab;

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    Widget body = scroll
        ? SingleChildScrollView(padding: const EdgeInsets.all(16), child: child)
        : Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: child);
    if (wide) {
      body = Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1200), child: body));
    }
    final scaffold = Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [...actions, const NotificationBell(), const BranchSwitcher(dense: true), const SizedBox(width: 8)],
      ),
      floatingActionButton: fab,
      bottomNavigationBar: tab == null || wide ? null : AppBottomNav(current: tab!),
      body: Column(children: [
        Expanded(child: body),
        if (bottom != null)
          Container(
            decoration: BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.border))),
            child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 10), child: bottom)),
          ),
      ]),
    );
    if (!wide) return scaffold;
    return Row(children: [
      const ErpSidebar(),
      VerticalDivider(width: 1, color: AppColors.border),
      Expanded(child: scaffold),
    ]);
  }
}

/// Card container.
class Panel extends StatelessWidget {
  const Panel(
      {super.key, required this.child, this.padding = const EdgeInsets.all(16), this.accent, this.margin = const EdgeInsets.only(bottom: 12)});
  final Widget child;
  final EdgeInsets padding, margin;
  final Color? accent; // optional coloured strip at the start edge
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: margin,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
          boxShadow: AppColors.isDark ? null : const [BoxShadow(color: Color(0x080F172A), blurRadius: 8, offset: Offset(0, 2))],
        ),
        clipBehavior: Clip.antiAlias,
        child: accent == null
            ? Padding(padding: padding, child: child)
            : IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(width: 4, color: accent),
                  Expanded(child: Padding(padding: padding, child: child)),
                ]),
              ),
      );
}

class Appear extends StatelessWidget {
  const Appear({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 220 + index.clamp(0, 8) * 35),
        curve: Curves.easeOut,
        builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 10 * (1 - v)), child: c)),
        child: child,
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(color: AppColors.blueTint, shape: BoxShape.circle),
              child: Icon(icon, size: 36, color: AppColors.blue),
            ),
            const SizedBox(height: 14),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.6)),
          ]),
        ),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 10, 2, 10),
        child: Row(children: [
          Expanded(child: Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink))),
          if (trailing != null) trailing!,
        ]),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, this.color, {super.key});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: AppColors.tint(color), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 11.5)),
      );
}

class NavyButton extends StatelessWidget {
  const NavyButton(this.label, {super.key, this.onPressed});
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => PFilledButton(onPressed: onPressed, child: Text(label));
}

/// Square coloured icon used in lists and app tiles.
class IconBox extends StatelessWidget {
  const IconBox(this.icon, this.color, {super.key, this.size = 44});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: AppColors.tint(color), borderRadius: BorderRadius.circular(size * .27)),
        child: Icon(icon, color: color, size: size * .52),
      );
}

Widget appField(TextEditingController c, String label, {bool number = false, bool required = true, int lines = 1, String? hint}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        maxLines: lines,
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : (lines > 1 ? TextInputType.multiline : TextInputType.text),
        decoration: InputDecoration(labelText: label, hintText: hint),
        validator: (v) {
          final t = (v ?? '').trim();
          if (t.isEmpty) return required ? 'مطلوب' : null;
          if (number) {
            final n = parseNum(t);
            if (n == null) return 'أدخل رقماً صحيحاً';
            if (required && n <= 0) return 'يجب أن يكون أكبر من صفر';
          }
          return null;
        },
      ),
    );

class DateField extends StatefulWidget {
  const DateField({super.key, required this.label, required this.onChanged, this.initial});
  final String label;
  final DateTime? initial;
  final ValueChanged<DateTime> onChanged;
  @override
  State<DateField> createState() => _DateFieldState();
}

class _DateFieldState extends State<DateField> {
  late DateTime _d = widget.initial ?? DateTime.now();
  late final _c = TextEditingController(text: dateStr(_d));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: _c,
          readOnly: true,
          decoration: InputDecoration(labelText: widget.label, suffixIcon: const Icon(Icons.calendar_today_outlined)),
          onTap: () async {
            final p = await showDatePicker(context: context, initialDate: _d, firstDate: DateTime(2020), lastDate: DateTime(2100));
            if (p != null) {
              setState(() {
                _d = p;
                _c.text = dateStr(p);
              });
              widget.onChanged(p);
            }
          },
        ),
      );
}

Future<T?> showSheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 640),
      // the sheet's own context: it rebuilds when the keyboard opens, so the form lifts above it and
      // every field stays reachable by scrolling
      builder: (sheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
          child: child,
        ),
      ),
    );

/// Form wrapper for bottom sheets: validation, busy state, error text, closes on success.
class SheetForm extends StatefulWidget {
  const SheetForm({super.key, required this.title, required this.children, required this.onSave, this.button = 'حفظ'});
  final String title, button;
  final List<Widget> children;
  final Future<void> Function() onSave;
  @override
  State<SheetForm> createState() => _SheetFormState();
}

class _SheetFormState extends State<SheetForm> {
  final _key = GlobalKey<FormState>();
  bool _busy = false;
  String? _err;

  Future<void> _go() async {
    if (!_key.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await widget.onSave();
      HapticFeedback.lightImpact();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم الحفظ'), duration: Duration(seconds: 2)));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => _err = 'تعذر الحفظ: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _key,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
          const SizedBox(height: 14),
          ...widget.children,
          if (_err != null)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_err!, style: const TextStyle(color: AppColors.danger, fontSize: 12))),
          PFilledButton(onPressed: _busy ? null : _go, child: Text(widget.button)),
        ]),
      );
}

/// Statistic card.
class KpiTile extends StatelessWidget {
  const KpiTile(this.label, this.value, this.unit, this.icon, this.color, this.tint, {super.key, this.sub});
  final String label, value, unit;
  final String? sub;
  final IconData icon;
  final Color color, tint; // tint kept for compatibility (derived from color)
  @override
  Widget build(BuildContext context) => Appear(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: AppColors.muted))),
              IconBox(icon, color, size: 32),
            ]),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.ink)),
                const SizedBox(width: 6),
                Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(unit, style: TextStyle(fontSize: 12, color: AppColors.muted))),
              ]),
            ),
            Text(sub ?? ' ', style: TextStyle(fontSize: 11, color: AppColors.muted)),
          ]),
        ),
      );
}

/// Grid of KPI cards that adapts its column count to the screen width.
Widget kpiGrid(BuildContext context, List<Widget> kids) {
  final w = MediaQuery.sizeOf(context).width;
  final cols = w >= 1300 ? 4 : (w >= 700 ? 3 : 2);
  return GridView.count(
    crossAxisCount: cols,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    childAspectRatio: 1.55,
    mainAxisSpacing: 12,
    crossAxisSpacing: 12,
    children: kids,
  );
}

/// Bottom navigation for phones; tabs the active job cannot use are hidden.
class AppBottomNav extends ConsumerWidget {
  const AppBottomNav({super.key, required this.current});
  final int current; // 0 home, 1 apps, 2 production, 3 account
  static const _tabs = <(String, IconData, String, String?)>[
    ('الرئيسية', Icons.space_dashboard_rounded, '/dashboard', null),
    ('التطبيقات', Icons.apps_rounded, '/apps', null),
    ('الإنتاج', Icons.factory_rounded, '/execution', 'execution'),
    ('حسابي', Icons.person_rounded, '/more', null),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(activeRoleProvider);
    final lic = ref.watch(licenseProvider);
    final visible = [
      for (var i = 0; i < _tabs.length; i++)
        if (_tabs[i].$4 == null || ((role?.can(_tabs[i].$4!) ?? false) && lic.has(kModuleFeature[_tabs[i].$4!]))) i,
    ];
    final sel = visible.indexOf(current);
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
      child: NavigationBar(
        selectedIndex: sel < 0 ? 0 : sel,
        onDestinationSelected: (i) {
          if (visible[i] != current) context.go(_tabs[visible[i]].$3);
        },
        destinations: [for (final i in visible) NavigationDestination(icon: Icon(_tabs[i].$2), label: _tabs[i].$1)],
      ),
    );
  }
}

/// ERP sidebar for tablets / desktop / web: company header, categories with their apps, account.
class ErpSidebar extends ConsumerWidget {
  const ErpSidebar({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(activeRoleProvider);
    final lic = ref.watch(licenseProvider);
    final tenant = ref.watch(selectedTenantProvider);
    final path = GoRouterState.of(context).uri.toString();
    final cats = visibleCategories(role, lic);

    Widget item(IconData icon, String label, String route, {Color? color, bool locked = false}) {
      final sel = path == route || (route != '/dashboard' && path.startsWith('$route/'));
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        child: Material(
          color: sel ? AppColors.blueTint : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => context.go(locked ? '/subscription' : route),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(children: [
                Icon(locked ? Icons.lock_rounded : icon, size: 19, color: sel ? AppColors.blue : (color ?? AppColors.muted)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                          color: locked ? AppColors.muted : (sel ? AppColors.blue : AppColors.ink))),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    return Material(
      color: AppColors.surface,
      child: SizedBox(
        width: 264,
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Row(children: [
                const BrandMark(),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('AERQON', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2, color: AppColors.ink)),
                    Text(tenant?.stationName ?? '', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
                  ]),
                ),
                const SyncBadge(compact: true),
              ]),
            ),
            Divider(height: 1, color: AppColors.border),
            Expanded(
              child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
                item(Icons.space_dashboard_rounded, 'لوحة التحكم', '/dashboard'),
                item(Icons.apps_rounded, 'كل التطبيقات', '/apps'),
                for (final c in cats) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
                    child: Text(c.title, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.muted)),
                  ),
                  for (final m in c.modules)
                    item(m.icon, m.title, m.route, color: c.color, locked: accessOf(m, role, lic) == ModuleAccess.locked),
                ],
              ]),
            ),
            Divider(height: 1, color: AppColors.border),
            item(Icons.person_rounded, 'حسابي والإعدادات', '/more'),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
  }
}

/// Hero image + rounded card; used by login, sign-up and password reset.
class AuthShell extends StatelessWidget {
  const AuthShell({super.key, required this.child, this.back = false});
  final Widget child;
  final bool back;
  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final card = Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: wide ? BorderRadius.circular(20) : const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: child)),
      ),
    );
    final hero = Image.asset('assets/images/aerqon_home.jpg', fit: BoxFit.cover, alignment: Alignment.center);
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: wide
          ? Row(children: [
              Expanded(
                child: Stack(fit: StackFit.expand, children: [
                  hero,
                  DecoratedBox(decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: .55))),
                  const Center(child: AerqonLogo(scale: 1.6)),
                ]),
              ),
              SizedBox(width: 520, child: Padding(padding: const EdgeInsets.all(32), child: Center(child: card))),
            ])
          : Stack(fit: StackFit.expand, children: [
              Positioned(top: 0, left: 0, right: 0, height: 250, child: hero),
              if (back)
                SafeArea(
                  child: Align(
                      alignment: AlignmentDirectional.topStart,
                      child: IconButton(icon: const Icon(Icons.arrow_forward_rounded, color: Colors.white), onPressed: () => context.pop())),
                ),
              Positioned.fill(top: 205, child: card),
            ]),
    );
  }
}


/// "‹  شهر 12 / 2026  ›" — moves a month at a time; used by every screen that reads one month.
class MonthSwitcher extends StatelessWidget {
  const MonthSwitcher({super.key, required this.month, required this.onChanged, this.label});
  final DateTime month;
  final ValueChanged<DateTime> onChanged;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isCurrent = month.year == now.year && month.month == now.month;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
        tooltip: 'الشهر اللي قبله',
        onPressed: () => onChanged(DateTime(month.year, month.month - 1)),
        icon: const Icon(Icons.chevron_right_rounded),
      ),
      Text(label ?? 'شهر ${month.month} / ${month.year}', style: const TextStyle(fontWeight: FontWeight.w800)),
      IconButton(
        tooltip: 'الشهر اللي بعده',
        onPressed: isCurrent ? null : () => onChanged(DateTime(month.year, month.month + 1)),
        icon: const Icon(Icons.chevron_left_rounded),
      ),
    ]);
  }
}
