import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

const _img = 'assets/images/aerqon_splash.jpg';
const _imgWide = 'assets/images/aerqon_splash_wide.jpg';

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
            // Portrait picture on phones, landscape picture on wide screens (Windows, tablets).
            builder: (_, c) => Image.asset(
              c.maxWidth / c.maxHeight < .9 ? _img : _imgWide,
              fit: BoxFit.cover,
            ),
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
