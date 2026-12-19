import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/theme/app_theme.dart';

void main() {
  test('theme tối dùng nền tối và nhấn lime', () {
    final theme = AppTheme.dark();
    expect(theme.colorScheme.brightness, Brightness.dark);
    expect(theme.colorScheme.primary, const Color(0xFFB6F23A));
    expect(theme.scaffoldBackgroundColor, const Color(0xFF0B0C0A));
  });

  test('theme sáng vẫn là Material 3 với sáng màu', () {
    final theme = AppTheme.light();
    expect(theme.useMaterial3, isTrue);
    expect(theme.colorScheme.brightness, Brightness.light);
  });

  test('chuyển màn dùng hiệu ứng mờ dần trên Android và Windows', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      final builders = theme.pageTransitionsTheme.builders;
      expect(
        builders[TargetPlatform.android],
        isA<FadeUpwardsPageTransitionsBuilder>(),
      );
      expect(
        builders[TargetPlatform.windows],
        isA<FadeUpwardsPageTransitionsBuilder>(),
      );
    }
  });

  test('chữ trên nhấn lime đủ tương phản (WCAG AA, >= 4.5:1)', () {
    final scheme = AppTheme.dark().colorScheme;
    expect(
      _contrast(scheme.onPrimary, scheme.primary),
      greaterThanOrEqualTo(4.5),
    );
  });

  test('chữ phụ trên nền thẻ đủ tương phản (>= 4.5:1)', () {
    final scheme = AppTheme.dark().colorScheme;
    expect(
      _contrast(scheme.onSurfaceVariant, scheme.surfaceContainer),
      greaterThanOrEqualTo(4.5),
    );
  });
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}
