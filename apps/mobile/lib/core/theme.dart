import 'package:flutter/material.dart';

/// Brand colours, the same in light and dark mode.
class AppColors {
  const AppColors._();

  static const Color primary = Color(0xFF2E7D32);
  static const Color primaryDark = Color(0xFF1B5E20);
  static const Color accent = Color(0xFF66BB6A);
  static const Color success = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFF9A825);
  static const Color danger = Color(0xFFC62828);
  static const Color info = Color(0xFF1565C0);
}

/// The surface and text colours that change between the light and dark themes.
///
/// Read it with `context.palette`; never hard-code white or black in a screen.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.border,
    required this.brand,
    required this.danger,
    required this.success,
    required this.info,
    required this.warning,
  });

  /// Scaffold background.
  final Color background;

  /// Cards, sheets, app bars and input fields.
  final Color surface;

  /// Main text.
  final Color ink;

  /// Secondary text and icons.
  final Color muted;

  /// Card outlines and dividers.
  final Color border;

  /// The green used for text and icons on [surface]; lighter in dark mode for contrast.
  final Color brand;
  final Color danger;
  final Color success;
  final Color info;
  final Color warning;

  static const AppPalette light = AppPalette(
    background: Color(0xFFF6FBF6),
    surface: Colors.white,
    ink: Color(0xFF1F2A22),
    muted: Color(0xFF5F6F62),
    border: Color(0xFFDDE8DE),
    brand: AppColors.primary,
    danger: AppColors.danger,
    success: AppColors.success,
    info: AppColors.info,
    warning: Color(0xFFB7791F),
  );

  static const AppPalette dark = AppPalette(
    background: Color(0xFF0F1511),
    surface: Color(0xFF18211B),
    ink: Color(0xFFE3ECE4),
    muted: Color(0xFF9DAEA0),
    border: Color(0xFF2B382E),
    brand: Color(0xFF81C784),
    danger: Color(0xFFEF9A9A),
    success: Color(0xFF81C784),
    info: Color(0xFF90CAF9),
    warning: Color(0xFFFFD54F),
  );

  @override
  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? ink,
    Color? muted,
    Color? border,
    Color? brand,
    Color? danger,
    Color? success,
    Color? info,
    Color? warning,
  }) {
    return AppPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      border: border ?? this.border,
      brand: brand ?? this.brand,
      danger: danger ?? this.danger,
      success: success ?? this.success,
      info: info ?? this.info,
      warning: warning ?? this.warning,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      border: Color.lerp(border, other.border, t)!,
      brand: Color.lerp(brand, other.brand, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      success: Color.lerp(success, other.success, t)!,
      info: Color.lerp(info, other.info, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
    );
  }
}

extension PaletteContext on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
}

const String _font = 'Roboto';

ThemeData buildLightTheme() => _buildTheme(Brightness.light, AppPalette.light);

ThemeData buildDarkTheme() => _buildTheme(Brightness.dark, AppPalette.dark);

ThemeData _buildTheme(Brightness brightness, AppPalette p) {
  final bool dark = brightness == Brightness.dark;
  final ColorScheme scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: brightness,
  ).copyWith(
    primary: dark ? p.brand : AppColors.primary,
    onPrimary: dark ? const Color(0xFF0B1F0D) : Colors.white,
    secondary: AppColors.accent,
    surface: p.surface,
    onSurface: p.ink,
    error: p.danger,
  );

  return ThemeData(
    useMaterial3: true,
    // Roboto is Android's system font; naming it keeps the styles below,
    // which replace the inherited style instead of merging, on the same font.
    fontFamily: _font,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.background,
    extensions: <ThemeExtension<dynamic>>[p],
    appBarTheme: AppBarTheme(
      backgroundColor: p.surface,
      foregroundColor: p.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: _font, color: p.ink, fontSize: 18, fontWeight: FontWeight.w700),
    ),
    drawerTheme: DrawerThemeData(backgroundColor: p.surface),
    cardTheme: CardThemeData(color: p.surface, surfaceTintColor: Colors.transparent),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: p.surface,
      selectedItemColor: p.brand,
      unselectedItemColor: p.muted,
      type: BottomNavigationBarType.fixed,
      selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
      unselectedLabelStyle: const TextStyle(fontSize: 12),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: p.brand,
      unselectedLabelColor: p.muted,
      indicatorColor: p.brand,
      dividerColor: p.border,
      labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13.5),
      tabAlignment: TabAlignment.start,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: TextStyle(color: p.muted),
      labelStyle: TextStyle(color: p.muted),
      helperStyle: TextStyle(color: p.muted),
      border: _border(p.border),
      enabledBorder: _border(p.border),
      focusedBorder: _border(p.brand, width: 1.6),
      errorBorder: _border(p.danger),
      focusedErrorBorder: _border(p.danger, width: 1.6),
      errorMaxLines: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontFamily: _font, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.brand,
        minimumSize: const Size.fromHeight(52),
        side: BorderSide(color: p.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.brand)),
    dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(iconColor: p.muted, textColor: p.ink),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: dark ? const Color(0xFFE3ECE4) : const Color(0xFF1F2A22),
      contentTextStyle: TextStyle(color: dark ? const Color(0xFF0F1511) : Colors.white),
      actionTextColor: dark ? AppColors.primary : AppColors.accent,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.brand),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.surface),
    dialogTheme: DialogThemeData(backgroundColor: p.surface),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: p.brand.withValues(alpha: 0.16),
        selectedForegroundColor: p.brand,
        foregroundColor: p.ink,
        side: BorderSide(color: p.border),
      ),
    ),
  );
}

OutlineInputBorder _border(Color color, {double width = 1}) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: width),
    );
