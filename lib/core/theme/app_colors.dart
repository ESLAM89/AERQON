import 'package:material_ui/material_ui.dart';

/// Design tokens for the AERQON ERP look.
///
/// Brand colours are constant. Neutral colours (surface, background, text, borders, tints) follow the
/// active brightness: [AppColors.apply] is called by the app root whenever the theme changes, and the
/// whole tree rebuilds, so widgets can keep reading `AppColors.ink` etc. without a BuildContext.
class AppColors {
  AppColors._();

  static bool _dark = false;
  static bool get isDark => _dark;
  static void apply(Brightness b) => _dark = b == Brightness.dark;

  // ---- brand (same in light and dark) ----
  static const primary = Color(0xFF1E3A5F); // industrial blue
  static const primaryBright = Color(0xFF2F6FED); // interactive blue
  static const accent = Color(0xFFD97706); // concrete amber
  static const success = Color(0xFF16A34A); // money in
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFDC2626); // money out
  static const info = Color(0xFF0EA5E9);
  static const violet = Color(0xFF7C3AED);
  static const teal = Color(0xFF0D9488);
  static const pink = Color(0xFFDB2777);

  // legacy names used across the code base
  static const navy = primary;
  static Color get blue => _dark ? const Color(0xFF6EA0FF) : primaryBright;
  static const gold = accent;

  // ---- neutrals ----
  static Color get bg => _dark ? const Color(0xFF0B1220) : const Color(0xFFF3F5F9);
  static Color get surface => _dark ? const Color(0xFF121B2D) : const Color(0xFFFFFFFF);
  static Color get surfaceAlt => _dark ? const Color(0xFF18233A) : const Color(0xFFF8FAFC);
  static Color get border => _dark ? const Color(0xFF223049) : const Color(0xFFE3E8EF);
  static Color get ink => _dark ? const Color(0xFFE6EBF3) : const Color(0xFF0F172A);
  static Color get muted => _dark ? const Color(0xFF97A3B6) : const Color(0xFF64748B);
  static Color get faint => _dark ? const Color(0xFF55627A) : const Color(0xFFB4BECB);

  static Color get white => surface;
  static Color get lightGray => bg;

  static Color get blueTint => tint(primaryBright);
  static Color get orangeTint => tint(accent);
  static Color get greenTint => tint(success);
  static Color get redTint => tint(danger);

  /// Soft background for an icon/badge of colour [c].
  static Color tint(Color c) => c.withValues(alpha: _dark ? .18 : .10);
}
