import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Swipe inward from the right or the left edge of the screen to go back one page
/// (works the same on Android and iPhone, in RTL and LTR). Taps near the edges still reach the page.
class EdgeSwipeBack extends StatefulWidget {
  const EdgeSwipeBack({super.key, required this.router, required this.child});
  final GoRouter router;
  final Widget child;

  @override
  State<EdgeSwipeBack> createState() => _EdgeSwipeBackState();
}

class _EdgeSwipeBackState extends State<EdgeSwipeBack> {
  static const _edge = 22.0; // width of the touch strip on each side
  static const _distance = 70.0; // how far the finger must travel inward

  double _dx = 0;

  void _end(bool fromLeft, DragEndDetails d) {
    final inward = fromLeft ? _dx : -_dx;
    final fast = fromLeft ? (d.primaryVelocity ?? 0) > 700 : (d.primaryVelocity ?? 0) < -700;
    _dx = 0;
    if ((inward > _distance || fast) && widget.router.canPop()) {
      widget.router.pop();
    }
  }

  Widget _strip(bool fromLeft) => Positioned(
        top: 80, // leave the app bar (back / menu buttons) alone
        bottom: 0,
        left: fromLeft ? 0 : null,
        right: fromLeft ? null : 0,
        width: _edge,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (_) => _dx = 0,
          onHorizontalDragUpdate: (d) => _dx += d.delta.dx,
          onHorizontalDragEnd: (d) => _end(fromLeft, d),
        ),
      );

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(child: widget.child),
        _strip(true),
        _strip(false),
      ]);
}
