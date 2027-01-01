import 'package:flutter/material.dart';

/// الثوابت الموحدة للمسافات في التطبيق.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// الثوابت الموحدة لزوايا الانحناء.
abstract final class AppRadii {
  static const double sm = 10;
  static const double md = 16;
  static const double lg = 22;
}

/// مدد الحركات الخفيفة لضمان السلاسة على الأجهزة الضعيفة.
abstract final class AppDurations {
  static const Duration splash = Duration(milliseconds: 1500);
  static const Duration fade = Duration(milliseconds: 450);
  static const Duration pageTransition = Duration(milliseconds: 220);
  static const Duration snackBar = Duration(seconds: 4);
}

/// ألوان التطبيق المخصصة والموحدة بين الوضعين الفاتح والداكن.
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.primary,
    required this.primarySoft,
    required this.accent,
    required this.accentSoft,
    required this.textPrimary,
    required this.textSecondary,
    required this.bannerStart,
    required this.bannerEnd,
    required this.onBanner,
    required this.danger,
  });

  final Color background;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color primary;
  final Color primarySoft;
  final Color accent;
  final Color accentSoft;
  final Color textPrimary;
  final Color textSecondary;
  final Color bannerStart;
  final Color bannerEnd;
  final Color onBanner;
  final Color danger;

  static const AppPalette light = AppPalette(
    background: Color(0xFFF6F4EE),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFEDE9DF),
    border: Color(0xFFE3DDD0),
    primary: Color(0xFF0F5C4D),
    primarySoft: Color(0xFFE3F0EC),
    accent: Color(0xFFB5892E),
    accentSoft: Color(0xFFF6EEDB),
    textPrimary: Color(0xFF17211E),
    textSecondary: Color(0xFF56635E),
    bannerStart: Color(0xFF0F5C4D),
    bannerEnd: Color(0xFF167360),
    onBanner: Color(0xFFFFFFFF),
    danger: Color(0xFFB43C3C),
  );

  static const AppPalette dark = AppPalette(
    background: Color(0xFF0E1513),
    surface: Color(0xFF16211E),
    surfaceMuted: Color(0xFF1E2D29),
    border: Color(0xFF283A35),
    primary: Color(0xFF47B89F),
    primarySoft: Color(0xFF1B3530),
    accent: Color(0xFFDFB85C),
    accentSoft: Color(0xFF2F281A),
    textPrimary: Color(0xFFEDF2F0),
    textSecondary: Color(0xFFA0B2AC),
    bannerStart: Color(0xFF15473D),
    bannerEnd: Color(0xFF1D5D50),
    onBanner: Color(0xFFF5FAF8),
    danger: Color(0xFFE07070),
  );

  @override
  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceMuted,
    Color? border,
    Color? primary,
    Color? primarySoft,
    Color? accent,
    Color? accentSoft,
    Color? textPrimary,
    Color? textSecondary,
    Color? bannerStart,
    Color? bannerEnd,
    Color? onBanner,
    Color? danger,
  }) {
    return AppPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      border: border ?? this.border,
      primary: primary ?? this.primary,
      primarySoft: primarySoft ?? this.primarySoft,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      bannerStart: bannerStart ?? this.bannerStart,
      bannerEnd: bannerEnd ?? this.bannerEnd,
      onBanner: onBanner ?? this.onBanner,
      danger: danger ?? this.danger,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) {
      return this;
    }
    return AppPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      bannerStart: Color.lerp(bannerStart, other.bannerStart, t)!,
      bannerEnd: Color.lerp(bannerEnd, other.bannerEnd, t)!,
      onBanner: Color.lerp(onBanner, other.onBanner, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

/// مصدر الحقيقة الوحيد لألوان وخطوط وتصميم التطبيق.
abstract final class AppTheme {
  static ThemeData light() => _build(AppPalette.light, Brightness.light);

  static ThemeData dark() => _build(AppPalette.dark, Brightness.dark);

  static ThemeData _build(AppPalette palette, Brightness brightness) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: palette.primary,
      onPrimary: Colors.white,
      secondary: palette.accent,
      onSecondary: const Color(0xFF1A1508),
      error: palette.danger,
      onError: Colors.white,
      surface: palette.surface,
      onSurface: palette.textPrimary,
      outline: palette.border,
    );

    final textTheme = TextTheme(
      headlineLarge: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w700,
        color: palette.textPrimary,
        height: 1.3,
      ),
      headlineSmall: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: palette.textPrimary,
        height: 1.35,
      ),
      titleLarge: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: palette.textPrimary,
        height: 1.35,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary,
        height: 1.4,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: palette.textPrimary,
        height: 1.5,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: palette.textSecondary,
        height: 1.5,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: palette.textPrimary,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.background,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[palette],
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        foregroundColor: palette.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        iconTheme: IconThemeData(color: palette.textPrimary),
      ),
      iconTheme: IconThemeData(color: palette.primary),
      dividerTheme: DividerThemeData(
        color: palette.border,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.textPrimary,
        contentTextStyle: TextStyle(
          color: palette.background,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: palette.accent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: palette.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.textPrimary,
          side: BorderSide(color: palette.border),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
        ),
      ),
    );
  }
}

extension AppThemeContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
}
