import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/brand_colors.dart';

/// Lime-green & royal-blue wave/ripple rings for the preloader.
///
/// [loop] is a repeating 0→1 value that drives the motion; [progress] is the
/// loading progress (0→1) and grows the outer waves in.
class RippleRingPainter extends CustomPainter {
  RippleRingPainter({required this.loop, required this.progress})
    : super(repaint: loop);

  final Animation<double> loop;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = loop.value;
    final c = size.center(Offset.zero);
    final base = size.shortestSide * 0.2;
    final rect = Rect.fromCircle(center: c, radius: size.shortestSide / 2);

    // 1. Expanding ripples, alternating lime / blue.
    const count = 6;
    for (var i = 0; i < count; i++) {
      final phase = (t + i / count) % 1.0;
      final r = base * 1.1 + phase * base * 1.4;
      final fade = math.pow(1 - phase, 1.6).toDouble() * progress;
      final color = i.isEven ? BrandColors.lime : BrandColors.electric;
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6 + 2.2 * (1 - phase)
          ..color = color.withValues(alpha: 0.55 * fade),
      );
    }

    // 2. Two counter-phased wavy rings with a sweeping gradient.
    void wave(
      double radius,
      double amp,
      int lobes,
      double shift,
      double rot,
      double width,
    ) {
      final path = Path();
      const steps = 180;
      for (var s = 0; s <= steps; s++) {
        final a = s / steps * math.pi * 2;
        final rr = radius + math.sin(a * lobes + shift) * amp;
        final pt = c + Offset(math.cos(a), math.sin(a)) * rr;
        s == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
      }
      path.close();
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            colors: const [
              BrandColors.lime,
              BrandColors.electric,
              BrandColors.royal,
              BrandColors.leaf,
              BrandColors.lime,
            ],
            transform: GradientRotation(rot),
          ).createShader(rect),
      );
    }

    final tau = t * math.pi * 2;
    wave(base * 1.22, base * 0.05 * progress, 7, tau * 2, tau, 2.4);
    wave(base * 1.38, base * 0.07 * progress, 5, -tau * 2 + math.pi, -tau, 1.4);

    // 3. Orbiting arcs.
    final arcRect = Rect.fromCircle(center: c, radius: base * 1.62);
    canvas.drawArc(
      arcRect,
      tau,
      math.pi * 0.45,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = BrandColors.lime,
    );
    canvas.drawArc(
      arcRect,
      tau + math.pi,
      math.pi * 0.3,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = BrandColors.electric,
    );

    // 4. Loading progress ring.
    final progRect = Rect.fromCircle(center: c, radius: base * 0.95);
    canvas.drawCircle(
      c,
      base * 0.95,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.08),
    );
    canvas.drawArc(
      progRect,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..shader = const SweepGradient(
          colors: [BrandColors.electric, BrandColors.lime],
          transform: GradientRotation(-math.pi / 2),
        ).createShader(progRect),
    );

    // Soft glow behind the mark.
    canvas.drawCircle(
      c,
      base * 0.9,
      Paint()
        ..shader = RadialGradient(
          colors: [
            BrandColors.lime.withValues(alpha: 0.18),
            BrandColors.electric.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: base * 0.9)),
    );
  }

  @override
  bool shouldRepaint(covariant RippleRingPainter old) =>
      old.progress != progress;
}
