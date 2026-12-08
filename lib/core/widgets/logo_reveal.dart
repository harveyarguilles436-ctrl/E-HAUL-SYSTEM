import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../theme/brand_colors.dart';
import 'brand_logo.dart';

/// Reveal state of the Express Waste lockup (emblem + wordmark).
///
/// [LogoRevealState.done] is the finished logo, which renders exactly like
/// [BrandLogo].
@immutable
class LogoRevealState {
  const LogoRevealState({
    this.assemble = 1,
    this.tilt = 0,
    this.shine = 1,
    this.glow = 0,
    this.express = 1,
    this.solutions = 1,
    this.dark = 0,
  });

  static const done = LogoRevealState();

  /// 0 → 1: the four glossy emblem pieces settle in from depth, one after
  /// another (see [EmblemAssemblyPainter]).
  final double assemble;

  /// 1 → 0: the emblem's 3D turn as it straightens to face the viewer.
  final double tilt;

  /// 0 → 1: a light band sweeping across the finished emblem.
  final double shine;

  /// Soft bloom of light behind the emblem.
  final double glow;

  /// 0 → 1: wordmark lines sweeping out from behind the emblem, letter by
  /// letter, then lit by a passing glint.
  final double express, solutions;

  /// 1 = dark-surface colours, 0 = the regular (light) logo.
  final double dark;

  bool get markDone => assemble >= 1 && shine >= 1 && tilt <= 0;
}

/// The four emblem pieces, cut from the artwork on its own 264 × 264
/// canvas so that drawn together they are exactly the full emblem.
abstract final class EmblemParts {
  static const _names = ['blade', 'outer', 'base', 'leaf'];
  static List<ui.Image>? _images;
  static Future<List<ui.Image>?>? _loading;

  static List<ui.Image>? get cached => _images;

  static Future<List<ui.Image>?> load() => _loading ??= () async {
    try {
      final out = <ui.Image>[];
      for (final n in _names) {
        final data = await rootBundle.load('assets/images/emblem_parts/$n.png');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        out.add((await codec.getNextFrame()).image);
      }
      _images = out;
    } catch (_) {
      _images = null;
    }
    return _images;
  }();
}

/// The company lockup with a scripted reveal. Laid out identically to
/// [BrandLogo] (same mark size, gap and type), so a revealed lockup can be
/// swapped for the real nav-bar logo without a pixel of movement.
class LogoReveal extends StatelessWidget {
  const LogoReveal({
    super.key,
    required this.state,
    this.markSize = 40,
    this.onDark = false,
  });

  final LogoRevealState state;
  final double markSize;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final d = onDark ? 1.0 : s.dark;
    final express = TextStyle(
      fontSize: markSize * 0.46,
      height: 1,
      fontWeight: FontWeight.w900,
      letterSpacing: -0.5,
      color: Color.lerp(BrandColors.leaf, BrandColors.lime, d),
      decoration: TextDecoration.none,
    );
    final solutions = TextStyle(
      fontSize: markSize * 0.2,
      height: 1,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.2,
      color: onDark
          ? BrandColors.white
          : Color.lerp(BrandColors.royal, const Color(0xFFE9EEF7), d),
      decoration: TextDecoration.none,
    );

    Widget mark = s.markDone
        ? BrandLogoMark(size: markSize)
        : CustomPaint(painter: EmblemAssemblyPainter(s));
    if (s.tilt > 0) {
      // Turned away in 3D, straightening to face the viewer.
      mark = Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.9 / markSize)
          ..rotateY(-0.75 * s.tilt)
          ..rotateX(0.22 * s.tilt),
        child: mark,
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: markSize,
          child: s.glow > 0
              ? Stack(
                  clipBehavior: Clip.none,
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(painter: _BloomPainter(s.glow)),
                    mark,
                  ],
                )
              : mark,
        ),
        const SizedBox(width: 10),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SweepIn(
              text: 'EXPRESS',
              style: express,
              t: s.express,
              glint: BrandColors.lime,
            ),
            const SizedBox(height: 2),
            _SweepIn(
              text: 'WASTE SOLUTIONS, INC.',
              style: solutions,
              t: s.solutions,
              glint: BrandColors.electric,
            ),
          ],
        ),
      ],
    );
  }
}

// ── Emblem ───────────────────────────────────────────────────────────────────

/// Paints the emblem assembling from its four real glossy pieces.
///
/// One after another, slowly and with long overlaps, each piece drifts in
/// from in front of the screen: larger, softly out of focus, turned and
/// pushed out from the centre, it comes into focus as it settles into
/// place on a long ease-out and catches a glint of light as it lands. Once
/// all four sit together a light band sweeps across the finished mark.
class EmblemAssemblyPainter extends CustomPainter {
  EmblemAssemblyPainter(this.state);

  final LogoRevealState state;

  static const _src = 264.0;
  static final _smooth = Paint()..filterQuality = FilterQuality.medium;
  static const _pivot = Offset(103, 115);

  /// Assembly window and per-piece timing, in milliseconds. Order of
  /// arrival: the base swoosh, the outer blade, the tall blade, then the
  /// "e" leaf crowning it.
  static const assembleMs = 3100.0;
  static const _pieceMs = 1700.0;
  static const _starts = [
    900.0,
    450.0,
    0.0,
    1400.0,
  ]; // blade, outer, base, leaf
  static const _spin = [-1.0, 1.0, -1.0, 1.0];

  /// Centrelines of the pieces (their direction of travel and the
  /// fallback line art).
  static final List<Path> paths = [
    Path()
      ..moveTo(89, 20)
      ..cubicTo(68, 40, 56, 85, 62, 110)
      ..cubicTo(68, 135, 82, 158, 96, 172),
    Path()
      ..moveTo(14, 86)
      ..cubicTo(36, 100, 42, 125, 52, 148)
      ..cubicTo(64, 172, 100, 188, 142, 188),
    Path()
      ..moveTo(27, 183)
      ..cubicTo(60, 180, 85, 202, 115, 206)
      ..cubicTo(150, 206, 175, 185, 186, 162),
    Path()
      ..moveTo(77, 113)
      ..cubicTo(80, 80, 105, 55, 135, 52)
      ..cubicTo(165, 50, 193, 78, 193, 100)
      ..cubicTo(185, 118, 150, 126, 100, 120)
      ..moveTo(86, 100)
      ..cubicTo(100, 93, 125, 90, 148, 92),
  ];

  static final _metrics = [for (final p in paths) p.computeMetrics().toList()];
  static final _bounds = [for (final p in paths) p.getBounds()];

  /// 0..1 progress of piece [i] at overall assembly progress [a].
  static double piece(int i, double a) =>
      ((a * assembleMs - _starts[i]) / _pieceMs).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide / _src;
    canvas.save();
    canvas.translate((size.width - _src * k) / 2, (size.height - _src * k) / 2);
    canvas.scale(k);
    final parts = EmblemParts.cached;
    final a = state.assemble;
    if (parts == null) {
      _fallback(canvas, a);
    } else if (a >= 1) {
      _whole(canvas, parts);
    } else {
      // Pieces still far away go first, so nearer ones pass over them.
      final order = [0, 1, 2, 3]
        ..sort((x, y) => piece(x, a).compareTo(piece(y, a)));
      for (final i in order) {
        _piece(canvas, i, parts[i], piece(i, a));
      }
    }
    canvas.restore();
  }

  /// Places piece [i] at progress [p] (call between save/restore).
  void _place(Canvas canvas, int i, double p) {
    final far = 1 - Curves.easeOutQuart.transform(p);
    final out = _bounds[i].center - _pivot;
    final dir = out / math.max(1, out.distance);
    canvas.translate(dir.dx * 120 * far, dir.dy * 120 * far);
    canvas.translate(_pivot.dx, _pivot.dy);
    canvas.rotate(_spin[i] * 0.45 * far);
    canvas.scale(1 + 0.7 * far);
    canvas.translate(-_pivot.dx, -_pivot.dy);
  }

  void _piece(Canvas canvas, int i, ui.Image img, double p) {
    if (p <= 0) return;
    final alpha = Curves.easeOutCubic.transform((p / 0.5).clamp(0.0, 1.0));
    // Out of focus while it is far away, sharpening as it lands.
    final blur =
        9 * (1 - Curves.easeOutCubic.transform((p / 0.75).clamp(0.0, 1.0)));
    canvas.save();
    _place(canvas, i, p);
    // A glint of light crossing the piece as it lands.
    final g = ((p - 0.62) / 0.36).clamp(0.0, 1.0);
    if (g > 0 && g < 1) {
      final b = _bounds[i].inflate(24);
      canvas.saveLayer(
        b,
        Paint()..color = Color.fromRGBO(255, 255, 255, alpha),
      );
      canvas.drawImage(img, Offset.zero, _smooth);
      final x =
          b.left - 40 + (b.width + 80) * Curves.easeInOutSine.transform(g);
      canvas.drawRect(
        b,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = ui.Gradient.linear(
            Offset(x - 28, b.top),
            Offset(x + 28, b.top + 30),
            [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: 0.85 * math.sin(math.pi * g)),
              Colors.white.withValues(alpha: 0),
            ],
            const [0, 0.5, 1],
          ),
      );
      canvas.restore();
    } else {
      final paint = Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, alpha);
      if (blur > 0.3) {
        paint.imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur);
      }
      canvas.drawImage(img, Offset.zero, paint);
    }
    canvas.restore();
  }

  /// The finished emblem with the light band sweeping across it.
  void _whole(Canvas canvas, List<ui.Image> parts) {
    final img = BrandLogoImage.cached;
    const full = Rect.fromLTWH(0, 0, _src, _src);
    final s = state.shine;
    final sweeping = s > 0 && s < 1;
    if (sweeping) canvas.saveLayer(full, Paint());
    if (img != null) {
      canvas.drawImage(img, Offset.zero, _smooth);
    } else {
      for (final p in parts) {
        canvas.drawImage(p, Offset.zero, _smooth);
      }
    }
    if (sweeping) {
      final x = -90 + (_src + 180) * s;
      canvas.drawRect(
        full,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = ui.Gradient.linear(
            Offset(x - 60, 0),
            Offset(x + 60, 50),
            [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: 0.8),
              Colors.white.withValues(alpha: 0),
            ],
            const [0, 0.5, 1],
          ),
      );
      canvas.restore();
    }
  }

  /// No piece artwork: the strokes draw on, then the emblem fades in.
  void _fallback(Canvas canvas, double a) {
    for (var i = 0; i < 4; i++) {
      final p = Curves.easeInOutCubic.transform(piece(i, a));
      final metrics = _metrics[i];
      final total = metrics.fold<double>(0, (s, m) => s + m.length);
      var left = total * p;
      final path = Path();
      for (final m in metrics) {
        if (left <= 0) break;
        path.addPath(m.extractPath(0, math.min(left, m.length)), Offset.zero);
        left -= m.length;
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 9
          ..color = i.isEven ? BrandColors.electric : BrandColors.lime,
      );
    }
    final img = BrandLogoImage.cached;
    if (img != null && a >= 1) {
      canvas.drawImage(
        img,
        Offset.zero,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(255, 255, 255, state.shine),
      );
    }
  }

  @override
  bool shouldRepaint(EmblemAssemblyPainter old) =>
      old.state.assemble != state.assemble || old.state.shine != state.shine;
}

/// Soft bloom of light behind the emblem.
class _BloomPainter extends CustomPainter {
  _BloomPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 1.6;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            BrandColors.lime.withValues(alpha: 0.22 * t),
            BrandColors.electric.withValues(alpha: 0.12 * t),
            BrandColors.electric.withValues(alpha: 0),
          ],
          stops: const [0, 0.4, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_BloomPainter old) => old.t != t;
}

// ── Wordmark ─────────────────────────────────────────────────────────────────

/// Sweep-in: the letters swing out from behind the emblem one after
/// another, along a low arc like the emblem's base swoosh, tilting upright
/// as they settle; then a glint of brand colour runs along the line.
/// Laid out by a real [Text] (kept invisible) so the finished line is
/// exactly the plain text.
class _SweepIn extends StatelessWidget {
  const _SweepIn({
    required this.text,
    required this.style,
    required this.t,
    required this.glint,
  });

  final String text;
  final TextStyle style;
  final double t;
  final Color glint;

  @override
  Widget build(BuildContext context) {
    final plain = Text(text, style: style);
    if (t >= 1) return plain;
    if (t <= 0) return Opacity(opacity: 0, child: plain);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Opacity(opacity: 0, child: plain),
        Positioned.fill(
          child: CustomPaint(
            painter: _SweepInPainter(
              text: text,
              style: DefaultTextStyle.of(context).style.merge(style),
              scaler: MediaQuery.textScalerOf(context),
              t: t,
              glint: glint,
            ),
          ),
        ),
      ],
    );
  }
}

class _SweepInPainter extends CustomPainter {
  _SweepInPainter({
    required this.text,
    required this.style,
    required this.scaler,
    required this.t,
    required this.glint,
  });

  final String text;
  final TextStyle style;
  final TextScaler scaler;
  final double t;
  final Color glint;

  /// Share of the run spent staggering the letters' starts.
  static const _stagger = 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final n = text.length;
    final h = tp.height;
    final w = tp.width;
    final em = style.fontSize ?? 14;
    final lefts = <double>[];
    for (var i = 0; i < n; i++) {
      final boxes = tp.getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + 1),
      );
      lefts.add(
        boxes.isEmpty ? (lefts.isEmpty ? 0 : lefts.last) : boxes.first.left,
      );
    }
    // Letters emerge from the gap beside the emblem, never over it.
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(-3, -h, w + em * 2, h * 2));
    // Glint after the letters have mostly landed.
    final front =
        -0.2 +
        1.4 *
            Curves.easeInOutSine.transform(((t - 0.45) / 0.55).clamp(0.0, 1.0));
    for (var i = 0; i < n; i++) {
      if (text[i] == ' ') continue;
      final left = lefts[i];
      final right = i + 1 < n ? lefts[i + 1] : w;
      final delay = n > 1 ? _stagger * i / (n - 1) : 0.0;
      final p = ((t - delay) / (1 - _stagger)).clamp(0.0, 1.0);
      if (p <= 0) continue;
      final e = Curves.easeOutCubic.transform(p);
      final far = 1 - e;
      final opacity = Curves.easeOut.transform((p / 0.4).clamp(0.0, 1.0));
      // From just behind the emblem, along a low arc, into place.
      final dx = -(left + em * 0.7) * far;
      final dy = em * 0.55 * far * far;
      final cx = (left + right) / 2;
      final u = cx / w;
      final shine = math.exp(-math.pow((front - u) / 0.1, 2)).toDouble();
      final cell = Rect.fromLTRB(left - 2, -h, right + 2, h * 2);
      canvas.save();
      canvas.translate(dx + cx, dy + h / 2);
      canvas.rotate(-0.35 * far);
      canvas.translate(-cx, -h / 2);
      final layered = opacity < 1 || shine > 0.02;
      if (layered) {
        canvas.saveLayer(
          cell,
          Paint()..color = Color.fromRGBO(255, 255, 255, opacity),
        );
      }
      canvas.clipRect(cell);
      tp.paint(canvas, Offset.zero);
      if (shine > 0.02) {
        canvas.drawRect(
          cell,
          Paint()
            ..blendMode = BlendMode.srcATop
            ..color = glint.withValues(alpha: 0.75 * shine),
        );
      }
      if (layered) canvas.restore();
      canvas.restore();
    }
    canvas.restore();
    tp.dispose();
  }

  @override
  bool shouldRepaint(_SweepInPainter old) =>
      old.t != t || old.text != text || old.style != style;
}
