import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_colors.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/auth_repository.dart';
import '../data/sync_status.dart';
import '../license/license.dart';
import '../config/app_config.dart';
import '../util/fmt.dart';

class AerqonLogo extends StatelessWidget {
  const AerqonLogo({super.key, this.scale = 1});
  final double scale;
  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.change_history_rounded, size: 44 * scale, color: AppColors.gold),
          SizedBox(height: 2 * scale),
          Text('AERQON',
              style: TextStyle(color: Colors.white, fontSize: 28 * scale, fontWeight: FontWeight.w900, letterSpacing: 5, height: 1.1)),
          Text('READY MIX CONCRETE',
              style: TextStyle(color: Colors.white70, fontSize: 10 * scale, fontWeight: FontWeight.w600, letterSpacing: 2)),
        ]),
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
        child: AnimatedScale(
          scale: _down ? .96 : 1,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: AnimatedOpacity(opacity: _down ? .88 : 1, duration: const Duration(milliseconds: 110), child: widget.child),
        ),
      );
}

class PFilledButton extends StatelessWidget {
  const PFilledButton({super.key, required this.onPressed, required this.child, this.style});
  final VoidCallback? onPressed;
  final Widget child;
  final ButtonStyle? style;
  @override
  Widget build(BuildContext context) => PressScale(
      enabled: onPressed != null, child: FilledButton(onPressed: onPressed, style: style, child: child));
}

class POutlinedButton extends StatelessWidget {
  const POutlinedButton({super.key, required this.onPressed, required this.child, this.style});
  final VoidCallback? onPressed;
  final Widget child;
  final ButtonStyle? style;
  @override
  Widget build(BuildContext context) => PressScale(
      enabled: onPressed != null, child: OutlinedButton(onPressed: onPressed, style: style, child: child));
}

/// Offline / syncing / synced indicator.
class SyncBadge extends ConsumerWidget {
  const SyncBadge({super.key, this.light = false});
  final bool light;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(syncStatusProvider).valueOrNull ?? SyncStatus.syncing;
    final (icon, text, color) = switch (st) {
      SyncStatus.synced => (Icons.cloud_done_rounded, 'تمت المزامنة', AppColors.success),
      SyncStatus.syncing => (Icons.cloud_sync_rounded, 'جاري المزامنة', AppColors.warning),
      SyncStatus.offline => (Icons.cloud_off_rounded, 'أوفلاين - محفوظ', AppColors.danger),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: light ? .92 : 1), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
      ]),
    );
  }
}

class GoldWave extends StatelessWidget {
  const GoldWave({super.key});
  @override
  Widget build(BuildContext context) => CustomPaint(size: const Size(double.infinity, 60), painter: _WavePainter());
}

class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Path()
      ..moveTo(0, s.height * .6)
      ..quadraticBezierTo(s.width * .5, s.height * 1.1, s.width, s.height * .2);
    c.drawPath(p, Paint()..color = AppColors.gold..style = PaintingStyle.stroke..strokeWidth = 9);
  }

  @override
  bool shouldRepaint(_) => false;
}

/// Screen frame: navy header + rounded light body. Pass [tab] on bottom-navigation root pages.
class NavyScaffold extends StatelessWidget {
  const NavyScaffold({super.key, required this.title, required this.child, this.action, this.bottom, this.scroll = true, this.tab});
  final String title;
  final Widget child;
  final IconData? action; // kept for compatibility, unused
  final Widget? bottom;
  final bool scroll;
  final int? tab;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.navy,
        appBar: AppBar(
          title: Text(title),
          actions: Navigator.of(context).canPop()
              ? [IconButton(icon: const Icon(Icons.chevron_left, size: 30), onPressed: () => context.pop())]
              : null,
        ),
        bottomNavigationBar: tab == null ? null : AppBottomNav(current: tab!),
        body: Container(
          decoration: const BoxDecoration(
            color: AppColors.lightGray,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(children: [
            Expanded(
              child: scroll
                  ? SingleChildScrollView(padding: const EdgeInsets.all(16), child: child)
                  : Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: child),
            ),
            if (bottom != null)
              SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: bottom)),
          ]),
        ),
      );
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.accent});
  final Widget child;
  final EdgeInsets padding;
  final Color? accent; // kept for compatibility, unused
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
          boxShadow: const [BoxShadow(color: Color(0x0A0B1F4B), blurRadius: 10, offset: Offset(0, 3))],
        ),
        child: child,
      );
}

class Appear extends StatelessWidget {
  const Appear({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 260 + index.clamp(0, 8) * 40),
        curve: Curves.easeOut,
        builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: c)),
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
            Icon(icon, size: 56, color: Colors.black26),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
          ]),
        ),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        child: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.navy)),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, this.color, {super.key});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: color.withOpacity(.14), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
      );
}

class NavyButton extends StatelessWidget {
  const NavyButton(this.label, {super.key, this.onPressed});
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => PFilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppColors.navy, foregroundColor: Colors.white),
        onPressed: onPressed,
        child: Text(label),
      );
}

Widget appField(TextEditingController c, String label, {bool number = false, bool required = true, int lines = 1}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        maxLines: lines,
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : (lines > 1 ? TextInputType.multiline : TextInputType.text),
        decoration: InputDecoration(labelText: label),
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
            final p = await showDatePicker(
                context: context, initialDate: _d, firstDate: DateTime(2020), lastDate: DateTime(2100));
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

void showSheet(BuildContext context, Widget child) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
        child: SingleChildScrollView(child: child),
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
        child: Column(children: [
          Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          ...widget.children,
          if (_err != null)
            Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_err!, style: const TextStyle(color: AppColors.danger, fontSize: 12))),
          PFilledButton(onPressed: _busy ? null : _go, child: Text(widget.button)),
        ]),
      );
}

/// Pastel statistic card used on the dashboard.
class KpiTile extends StatelessWidget {
  const KpiTile(this.label, this.value, this.unit, this.icon, this.color, this.tint, {super.key, this.sub});
  final String label, value, unit;
  final String? sub;
  final IconData icon;
  final Color color, tint;
  @override
  Widget build(BuildContext context) => Appear(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(16)),
          child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, color: color, size: 26),
              const SizedBox(width: 8),
              Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.ink))),
            ]),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(value, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.ink)),
                const SizedBox(width: 6),
                Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(unit, style: const TextStyle(fontSize: 12, color: Colors.black54))),
              ]),
            ),
            Text(sub ?? ' ', style: const TextStyle(fontSize: 11, color: Colors.black54)),
          ]),
        ),
      );
}

/// Bottom navigation for the main tabs; tabs the active job cannot use are hidden.
class AppBottomNav extends ConsumerWidget {
  const AppBottomNav({super.key, required this.current});
  final int current; // 0 home, 1 customers, 2 production, 3 equipment, 4 more
  static const _tabs = <(String, IconData, String, String?)>[
    ('الرئيسية', Icons.home_rounded, '/dashboard', null),
    ('العملاء', Icons.groups_rounded, '/customers', 'customers'),
    ('الإنتاجية', Icons.factory_rounded, '/execution', 'execution'),
    ('المعدات', Icons.local_shipping_rounded, '/equipment', 'equipment'),
    ('المزيد', Icons.grid_view_rounded, '/more', null),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(activeRoleProvider);
    final lic = ref.watch(licenseProvider);
    final visible = [
      for (var i = 0; i < _tabs.length; i++)
        if (_tabs[i].$4 == null ||
            ((role?.can(_tabs[i].$4!) ?? false) && lic.has(kModuleFeature[_tabs[i].$4!])))
          i,
    ];
    final sel = visible.indexOf(current);
    return NavigationBar(
      selectedIndex: sel < 0 ? 0 : sel,
      onDestinationSelected: (i) {
        if (visible[i] != current) context.go(_tabs[visible[i]].$3);
      },
      destinations: [for (final i in visible) NavigationDestination(icon: Icon(_tabs[i].$2), label: _tabs[i].$1)],
    );
  }
}

/// Hand-drawn vector scene of a batching plant at dusk (no image assets needed).
class PlantHero extends StatelessWidget {
  const PlantHero({super.key, this.height = 220});
  final double height;
  @override
  Widget build(BuildContext context) =>
      SizedBox(height: height, width: double.infinity, child: CustomPaint(painter: _PlantPainter()));
}

class _PlantPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    c.drawRect(
        Offset.zero & s,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF0B1F4B), Color(0xFF1B4F9C), Color(0xFFE9A86B)],
              stops: [0, .62, 1]).createShader(Offset.zero & s));
    final cloud = Paint()..color = Colors.white.withOpacity(.10);
    for (final o in [Offset(w * .2, h * .22), Offset(w * .52, h * .14), Offset(w * .86, h * .3)]) {
      c.drawOval(Rect.fromCenter(center: o, width: w * .28, height: h * .07), cloud);
    }
    final gy = h * .86;
    c.drawRect(Rect.fromLTWH(0, gy, w, h - gy), Paint()..color = const Color(0xFF0B1F4B));
    // silos
    final heights = [.30, .22, .32];
    for (var i = 0; i < 3; i++) {
      final x = w * (.60 + i * .11), sw = w * .08, top = h * heights[i];
      c.drawRRect(
          RRect.fromLTRBAndCorners(x, top, x + sw, gy, topLeft: Radius.circular(sw * .45), topRight: Radius.circular(sw * .45)),
          Paint()..color = const Color(0xFFE8EEF8));
      for (var b = 1; b < 4; b++) {
        c.drawRect(Rect.fromLTWH(x, top + (gy - top) * b * .22, sw, (gy - top) * .05), Paint()..color = AppColors.blue);
      }
    }
    final dark = Paint()..color = const Color(0xFF0B1F4B).withOpacity(.85);
    c.drawRect(Rect.fromLTWH(w * .58, h * .52, w * .36, h * .02), dark);
    c.drawRect(Rect.fromLTWH(w * .58, h * .52, w * .012, gy - h * .52), dark);
    c.drawRect(Rect.fromLTWH(w * .93, h * .52, w * .012, gy - h * .52), dark);
    // mixer truck
    final tx = w * .06, tw = w * .42, th = h * .17, ty = gy - th - h * .02;
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(tx, ty + th * .72, tw, th * .12), const Radius.circular(3)), dark);
    c.drawOval(Rect.fromLTWH(tx + tw * .32, ty, tw * .66, th * .78), Paint()..color = Colors.white);
    c.drawArc(Rect.fromLTWH(tx + tw * .32, ty, tw * .66, th * .78), -.6, 1.2, false,
        Paint()..color = AppColors.gold..style = PaintingStyle.stroke..strokeWidth = 5);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(tx, ty + th * .22, tw * .28, th * .58), const Radius.circular(5)), Paint()..color = Colors.white);
    c.drawRect(Rect.fromLTWH(tx + tw * .04, ty + th * .3, tw * .14, th * .22), Paint()..color = const Color(0xFF1B4F9C));
    for (final wx in [.14, .52, .78]) {
      c.drawCircle(Offset(tx + tw * wx, gy - h * .02), th * .17, dark);
      c.drawCircle(Offset(tx + tw * wx, gy - h * .02), th * .07, Paint()..color = Colors.white70);
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

/// Hero image + white rounded card; used by login, sign-up and password reset.
class AuthShell extends StatelessWidget {
  const AuthShell({super.key, required this.child, this.back = false});
  final Widget child;
  final bool back;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.navy,
        body: Stack(fit: StackFit.expand, children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 250,
            child: Image.asset('assets/images/aerqon_home.jpg', fit: BoxFit.cover, alignment: Alignment.center),
          ),
          if (back)
            SafeArea(
              child: Align(
                  alignment: Alignment.topLeft,
                  child: IconButton(icon: const Icon(Icons.chevron_left, color: Colors.white, size: 30), onPressed: () => context.pop())),
            ),
          Positioned.fill(
            top: 205,
            child: Container(
              decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: child)),
              ),
            ),
          ),
        ]),
      );
}
