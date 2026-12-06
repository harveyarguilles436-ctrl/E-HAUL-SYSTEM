import 'package:flutter/material.dart';

import '../../../core/theme/brand_colors.dart';

/// Subtle blueprint grid with soft brand glows for light sections.
class LightGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = BrandColors.ink.withValues(alpha: 0.045)
      ..strokeWidth = 1;
    const step = 72.0;
    for (var x = 0.0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    for (var y = 0.0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    void glow(Offset c, double r, Color color) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: 0.16), color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    glow(
      Offset(size.width * 0.15, size.height * 0.75),
      size.width * 0.35,
      BrandColors.lime,
    );
    glow(
      Offset(size.width * 0.88, size.height * 0.2),
      size.width * 0.3,
      BrandColors.electric,
    );
  }

  @override
  bool shouldRepaint(covariant LightGridPainter oldDelegate) => false;
}
