import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/app_router.dart';
import 'core/security/app_lock.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';

class AerqonApp extends ConsumerWidget {
  const AerqonApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final mode = ref.watch(themeModeProvider);
    final platformDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final dark = mode == ThemeMode.dark || (mode == ThemeMode.system && platformDark);
    // Building the theme also switches the neutral AppColors tokens.
    final theme = dark ? AppTheme.dark() : AppTheme.light();
    AppColors.apply(dark ? Brightness.dark : Brightness.light);
    return MaterialApp.router(
      title: 'AERQON',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      theme: theme,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // Re-key the tree when the brightness changes so every widget re-reads the colour tokens.
      builder: (context, child) => AppLockGate(child: KeyedSubtree(key: ValueKey(dark), child: child ?? const SizedBox.shrink())),
    );
  }
}
