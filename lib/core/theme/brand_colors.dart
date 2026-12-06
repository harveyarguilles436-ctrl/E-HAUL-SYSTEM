import 'package:flutter/material.dart';

/// Express Waste Solutions, Inc. brand palette (extracted from the logo).
abstract final class BrandColors {
  // Primary — Lime / Eco Green
  static const Color lime = Color(0xFF78D62B);
  static const Color leaf = Color(0xFF2E8B22);

  // Secondary — Electric / Royal Blue
  static const Color royal = Color(0xFF0044CC);
  static const Color electric = Color(0xFF0066FF);

  // Surfaces
  static const Color offWhite = Color(0xFFF8FAFC);
  static const Color white = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF080C14); // deep industrial navy-charcoal
  static const Color inkRaised = Color(0xFF0F1522); // cards on dark surfaces
  static const Color inkLine = Color(0xFF1C2433);

  // Text
  static const Color textMuted = Color(0xFF5B6475);
  static const Color textOnDarkMuted = Color(0xFF8D97AA);

  static const LinearGradient limeGradient = LinearGradient(
    colors: [lime, leaf],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient blueGradient = LinearGradient(
    colors: [electric, royal],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
