import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

const _img = 'assets/images/aerqon_splash.jpg';

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.navy,
    body: Stack(
      fit: StackFit.expand,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOut,
          builder: (_, v, child) => Opacity(opacity: v, child: child),
          child: LayoutBuilder(
            builder: (_, c) {
              // The picture is portrait: on phones it fills the screen; on wide screens
              // (Windows, tablets in landscape) show it whole over a blurred copy of itself.
              if (c.maxWidth / c.maxHeight < .75) {
                return Image.asset(_img, fit: BoxFit.cover);
              }
              return Stack(
                fit: StackFit.expand,
                children: [
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                    child: Image.asset(_img, fit: BoxFit.cover),
                  ),
                  ColoredBox(color: AppColors.navy.withValues(alpha: .45)),
                  Image.asset(_img, fit: BoxFit.contain),
                ],
              );
            },
          ),
        ),
        const Positioned(
          bottom: 48,
          left: 0,
          right: 0,
          child: Center(
            child: SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.white70,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
