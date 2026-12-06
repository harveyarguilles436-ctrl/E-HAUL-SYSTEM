import 'package:flutter/material.dart';

import 'brand_colors.dart';

/// Global theme + editorial text helpers.
abstract final class AppTheme {
  static ThemeData get light => ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: BrandColors.offWhite,
    colorScheme: ColorScheme.fromSeed(
      seedColor: BrandColors.royal,
      primary: BrandColors.royal,
      secondary: BrandColors.lime,
      surface: BrandColors.offWhite,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: BrandColors.ink,
      contentTextStyle: TextStyle(color: Colors.white, letterSpacing: 0.4),
    ),
  );
}

/// Editorial typography. Uses the platform font with heavy weights and tight
/// tracking so no extra font packages are required.
abstract final class AppText {
  /// Massive, tight-tracked uppercase display type.
  static TextStyle display(double size, {Color color = BrandColors.ink}) =>
      TextStyle(
        fontSize: size,
        height: 0.9,
        fontWeight: FontWeight.w900,
        letterSpacing: -size * 0.045,
        color: color,
      );

  /// Outlined display type (stroke only).
  static TextStyle displayOutline(
    double size, {
    Color color = BrandColors.ink,
    double stroke = 2,
  }) => TextStyle(
    fontSize: size,
    height: 0.9,
    fontWeight: FontWeight.w900,
    letterSpacing: -size * 0.045,
    foreground: Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = color,
  );

  static TextStyle heading(double size, {Color color = BrandColors.ink}) =>
      TextStyle(
        fontSize: size,
        height: 1.0,
        fontWeight: FontWeight.w800,
        letterSpacing: -size * 0.03,
        color: color,
      );

  /// Uppercase micro-metadata captions / nav links.
  static TextStyle micro({
    Color color = BrandColors.ink,
    double size = 11,
    FontWeight weight = FontWeight.w700,
  }) => TextStyle(
    fontSize: size,
    fontWeight: weight,
    letterSpacing: size * 0.18,
    color: color,
  );

  static TextStyle body({
    Color color = BrandColors.textMuted,
    double size = 16,
  }) => TextStyle(fontSize: size, height: 1.6, color: color);
}

/// Responsive breakpoints.
abstract final class Breakpoints {
  static bool isMobile(double width) => width < 720;
  static bool isTablet(double width) => width >= 720 && width < 1100;
  static double gutter(double width) =>
      width < 720 ? 20 : (width < 1100 ? 40 : 64);
}
