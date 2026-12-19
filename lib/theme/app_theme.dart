import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Theme tập trung của app. Theme sáng giữ nguyên tông teal cũ;
/// theme tối dùng nền than và nhấn xanh lime.
class AppTheme {
  const AppTheme._();

  // Bán kính dùng chung cho thẻ và ô nhập.
  static const double radiusCard = 20;
  static const double radiusControl = 14;

  static const _limeAccent = Color(0xFFB6F23A);
  static const _darkBackground = Color(0xFF0B0C0A);
  static const _darkSurface = Color(0xFF151713);
  static const _darkSurfaceHigh = Color(0xFF1F221C);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: Colors.teal,
      brightness: Brightness.light,
    );
    return _build(scheme);
  }

  static ThemeData dark() {
    final scheme = const ColorScheme.dark(
      primary: _limeAccent,
      onPrimary: Color(0xFF13190A),
      primaryContainer: Color(0xFF2B3A12),
      onPrimaryContainer: Color(0xFFDDF9A6),
      secondary: Color(0xFFC8D6B0),
      onSecondary: Color(0xFF1A2214),
      surface: _darkSurface,
      onSurface: Color(0xFFEDEFE8),
      onSurfaceVariant: Color(0xFFA9AFA0),
      surfaceContainerLowest: _darkBackground,
      surfaceContainerLow: _darkSurface,
      surfaceContainer: _darkSurface,
      surfaceContainerHigh: _darkSurfaceHigh,
      surfaceContainerHighest: Color(0xFF292D25),
      outline: Color(0xFF4A5044),
      outlineVariant: Color(0xFF2E3329),
      error: Color(0xFFFFB4AB),
    );
    return _build(scheme);
  }

  // Màu theo độ sáng cho các màn hình còn đặt màu cứng.
  // Ở chế độ sáng giữ nguyên giá trị cũ; ở chế độ tối lấy bảng màu tối.
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color pageBackground(BuildContext context) =>
      isDark(context) ? _darkBackground : const Color(0xFFF5F7F8);

  static Color cardColor(BuildContext context) =>
      isDark(context) ? _darkSurface : Colors.white;

  static Color cardBorder(BuildContext context) => isDark(context)
      ? Colors.white.withValues(alpha: 0.06)
      : Colors.black.withValues(alpha: 0.05);

  static Color accent(BuildContext context) =>
      isDark(context) ? _limeAccent : const Color(0xFF176B87);

  static Color onAccent(BuildContext context) =>
      isDark(context) ? const Color(0xFF13190A) : Colors.white;

  static Color accentTint(BuildContext context) =>
      isDark(context) ? const Color(0xFF2B3A12) : const Color(0xFFE5F2F5);

  static Color ink(BuildContext context) =>
      isDark(context) ? const Color(0xFFEDEFE8) : const Color(0xFF172B35);

  static Color inputFill(BuildContext context) =>
      isDark(context) ? const Color(0xFF1F221C) : Colors.white;

  static Color bubbleFill(BuildContext context) =>
      isDark(context) ? const Color(0xFF292D25) : const Color(0xFFEEF2F4);

  static Color mutedText(BuildContext context) =>
      isDark(context) ? const Color(0xFFA9AFA0) : Colors.grey.shade600;

  static Color faintText(BuildContext context) =>
      isDark(context) ? const Color(0xFF8A9080) : Colors.grey.shade500;

  static ThemeData _build(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark ? _darkBackground : null,
      // Chuyển màn trượt nhẹ và mờ dần, cùng kiểu trên Android và iOS.
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusControl),
          borderSide: BorderSide.none,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusControl),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainer,
        indicatorColor: scheme.primaryContainer,
      ),
    );
  }
}
