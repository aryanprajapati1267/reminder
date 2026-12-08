import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppRadii {
  AppRadii._();

  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
  static const double pill = 999.0;
}

@immutable
class AppColors extends ThemeExtension<AppColors> {
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textHint;
  final Color primary;
  final Color primarySoft;
  final Color onPrimary;
  final Color success;
  final Color successSoft;
  final Color danger;
  final Color dangerSoft;
  final Color warning;
  final Color warningSoft;
  final Color shadow;
  final Color chipBg;
  final Color chipText;
  final Color navBarBg;
  final Color inputFill;

  const AppColors({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textHint,
    required this.primary,
    required this.primarySoft,
    required this.onPrimary,
    required this.success,
    required this.successSoft,
    required this.danger,
    required this.dangerSoft,
    required this.warning,
    required this.warningSoft,
    required this.shadow,
    required this.chipBg,
    required this.chipText,
    required this.navBarBg,
    required this.inputFill,
  });

  static const AppColors light = AppColors(
    background: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF8F9FE),
    border: Color(0xFFE2E8F0),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textHint: Color(0xFF6B6F8D),
    primary: Color(0xFF6C63FF),
    primarySoft: Color(0xFFEDEBFD),
    onPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF10B981),
    successSoft: Color(0xFFD1FAE5),
    danger: Color(0xFFDC2626),
    dangerSoft: Color(0xFFFEE2E2),
    warning: Color(0xFFD97706),
    warningSoft: Color(0xFFFEF3C7),
    shadow: Color(0x0D0F172A),
    chipBg: Color(0xFFEDEBFD),
    chipText: Color(0xFF4F46E5),
    navBarBg: Color(0xFFFFFFFF),
    inputFill: Color(0xFFF8F9FE),
  );

  static const AppColors dark = AppColors(
    background: Color(0xFF0F101A),
    surface: Color(0xFF181A2A),
    surfaceAlt: Color(0xFF22253A),
    border: Color(0xFF2B2E45),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFFA2A6C3),
    textHint: Color(0xFF6B6F8D),
    primary: Color(0xFF6C63FF),
    primarySoft: Color(0x2E6C63FF),
    onPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF10B981),
    successSoft: Color(0x2E10B981),
    danger: Color(0xFFF87171),
    dangerSoft: Color(0x2EDC2626),
    warning: Color(0xFFFBBF24),
    warningSoft: Color(0x2ED97706),
    shadow: Color(0x33000000),
    chipBg: Color(0x2E6C63FF),
    chipText: Color(0xFFDDD8FF),
    navBarBg: Color(0xFF141624),
    inputFill: Color(0xFF1E2033),
  );

  @override
  AppColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceAlt,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textHint,
    Color? primary,
    Color? primarySoft,
    Color? onPrimary,
    Color? success,
    Color? successSoft,
    Color? danger,
    Color? dangerSoft,
    Color? warning,
    Color? warningSoft,
    Color? shadow,
    Color? chipBg,
    Color? chipText,
    Color? navBarBg,
    Color? inputFill,
  }) {
    return AppColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textHint: textHint ?? this.textHint,
      primary: primary ?? this.primary,
      primarySoft: primarySoft ?? this.primarySoft,
      onPrimary: onPrimary ?? this.onPrimary,
      success: success ?? this.success,
      successSoft: successSoft ?? this.successSoft,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      warning: warning ?? this.warning,
      warningSoft: warningSoft ?? this.warningSoft,
      shadow: shadow ?? this.shadow,
      chipBg: chipBg ?? this.chipBg,
      chipText: chipText ?? this.chipText,
      navBarBg: navBarBg ?? this.navBarBg,
      inputFill: inputFill ?? this.inputFill,
    );
  }

  @override
  ThemeExtension<AppColors> lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      background: Color.lerp(background, other.background, t) ?? background,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t) ?? surfaceAlt,
      border: Color.lerp(border, other.border, t) ?? border,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      textHint: Color.lerp(textHint, other.textHint, t) ?? textHint,
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t) ?? primarySoft,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t) ?? onPrimary,
      success: Color.lerp(success, other.success, t) ?? success,
      successSoft: Color.lerp(successSoft, other.successSoft, t) ?? successSoft,
      danger: Color.lerp(danger, other.danger, t) ?? danger,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t) ?? dangerSoft,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t) ?? warningSoft,
      shadow: Color.lerp(shadow, other.shadow, t) ?? shadow,
      chipBg: Color.lerp(chipBg, other.chipBg, t) ?? chipBg,
      chipText: Color.lerp(chipText, other.chipText, t) ?? chipText,
      navBarBg: Color.lerp(navBarBg, other.navBarBg, t) ?? navBarBg,
      inputFill: Color.lerp(inputFill, other.inputFill, t) ?? inputFill,
    );
  }
}

extension AppThemeContext on BuildContext {
  AppColors get colors =>
      Theme.of(this).extension<AppColors>() ??
      (Theme.of(this).brightness == Brightness.dark ? AppColors.dark : AppColors.light);

  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}

class AppTheme {
  static String? get _platformFontFamily =>
      defaultTargetPlatform == TargetPlatform.iOS ? null : 'Roboto';

  static ThemeData get light {
    const tokens = AppColors.light;
    final colorScheme = ColorScheme.light(
      primary: tokens.primary,
      onPrimary: tokens.onPrimary,
      secondary: tokens.primary,
      onSecondary: tokens.onPrimary,
      surface: tokens.surface,
      onSurface: tokens.textPrimary,
      error: tokens.danger,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: _platformFontFamily,
      scaffoldBackgroundColor: tokens.background,
      colorScheme: colorScheme,
      extensions: const [tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: tokens.navBarBg,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          side: BorderSide(color: tokens.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
        titleTextStyle: TextStyle(
          color: tokens.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.bold,
          fontFamily: _platformFontFamily,
        ),
        contentTextStyle: TextStyle(
          color: tokens.textSecondary,
          fontSize: 14,
          fontFamily: _platformFontFamily,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: tokens.surface,
        headerBackgroundColor: tokens.primary,
        headerForegroundColor: tokens.onPrimary,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: tokens.surface,
        hourMinuteColor: tokens.surfaceAlt,
        hourMinuteTextColor: tokens.textPrimary,
        dialHandColor: tokens.primary,
        dialBackgroundColor: tokens.surfaceAlt,
        dialTextColor: tokens.textPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.inputFill,
        hintStyle: TextStyle(color: tokens.textHint, fontSize: 14),
        labelStyle: TextStyle(color: tokens.textSecondary, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          borderSide: BorderSide(color: tokens.primary, width: 1.5),
        ),
      ),
    );
  }

  static ThemeData get dark {
    const tokens = AppColors.dark;
    final colorScheme = ColorScheme.dark(
      primary: tokens.primary,
      onPrimary: tokens.onPrimary,
      secondary: tokens.primary,
      onSecondary: tokens.onPrimary,
      surface: tokens.surface,
      onSurface: tokens.textPrimary,
      error: tokens.danger,
      onError: tokens.background,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: _platformFontFamily,
      scaffoldBackgroundColor: tokens.background,
      colorScheme: colorScheme,
      extensions: const [tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: tokens.navBarBg,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          side: BorderSide(color: tokens.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
        titleTextStyle: TextStyle(
          color: tokens.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.bold,
          fontFamily: _platformFontFamily,
        ),
        contentTextStyle: TextStyle(
          color: tokens.textSecondary,
          fontSize: 14,
          fontFamily: _platformFontFamily,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: tokens.surface,
        headerBackgroundColor: tokens.surfaceAlt,
        headerForegroundColor: tokens.textPrimary,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: tokens.surface,
        hourMinuteColor: tokens.surfaceAlt,
        hourMinuteTextColor: tokens.textPrimary,
        dialHandColor: tokens.primary,
        dialBackgroundColor: tokens.surfaceAlt,
        dialTextColor: tokens.textPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.xl),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.inputFill,
        hintStyle: TextStyle(color: tokens.textHint, fontSize: 14),
        labelStyle: TextStyle(color: tokens.textSecondary, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          borderSide: BorderSide(color: tokens.primary, width: 1.5),
        ),
      ),
    );
  }
}
