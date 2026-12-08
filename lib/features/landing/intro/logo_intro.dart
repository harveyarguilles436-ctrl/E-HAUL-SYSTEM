import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/logo_reveal.dart';

/// Timing of the opening logo reveal, from one 0 → 1 controller value.
///
///   0.0–1.0 s  the landing page's own light blueprint stage fades up: the
///              grid draws out from the centre, brand glows drift in
///   0.2–3.3 s  the emblem builds slowly, piece by piece, very large in the
///              middle of the screen: each glossy piece drifts in from depth
///              and settles with a glint, while the emblem turns to face the
///              viewer
///   3.2–3.9 s  a light band sweeps across the finished emblem
///   3.3–4.4 s  the camera pulls back from the emblem to the full lockup
///   3.5–4.7 s  "EXPRESS" and "WASTE SOLUTIONS, INC." sweep out from behind
///              the emblem, letter by letter, along the same swoosh
///   4.8–5.7 s  the stage dissolves into the (identical-looking) hero, the
///              lockup glides into the nav-bar slot and the page staggers in
@immutable
class LogoIntroTimeline {
  const LogoIntroTimeline(this.t);

  static const duration = Duration(milliseconds: 5700);
  static const _total = 5700.0;

  /// Controller value 0 → 1.
  final double t;

  double get ms => t * _total;

  double _at(double from, double to, [Curve curve = Curves.linear]) =>
      curve.transform(((ms - from) / (to - from)).clamp(0.0, 1.0));

  /// Stage (grid and glows) fading up.
  double get stage => _at(0, 1100, Curves.easeOutCubic);

  static const _assembleFrom = 200.0;
  double get assemble =>
      _at(_assembleFrom, _assembleFrom + EmblemAssemblyPainter.assembleMs);
  double get tilt => 1 - _at(200, 3500, Curves.easeInOutCubic);
  double get shine => _at(3200, 3900, Curves.easeInOutSine);

  /// Camera pull-back: 0 = emblem filling the centre, 1 = whole lockup.
  double get zoom => _at(3300, 4400, Curves.easeInOutCubic);

  double get express => _at(3500, 4450);
  double get solutions => _at(3800, 4700);

  /// Slow push-in while the emblem builds: 0.9 → 1.0.
  double get settle => 0.9 + 0.1 * _at(0, 3400, Curves.easeOutCubic);

  double get glow {
    final rise = _at(200, 2600, Curves.easeInOutSine);
    final fade = _at(4500, 5300, Curves.easeInOutCubic);
    return rise * (1 - fade);
  }

  /// Stage dissolving into the landing page.
  double get fade => _at(4800, 5500, Curves.easeInOutCubic);

  /// Flight from the centre into the nav bar.
  double get fly => _at(4800, 5700, Curves.easeInOutCubic);

  /// 0 → 1 run of the nav-bar entrance (links and buttons stagger in).
  double get nav => _at(4950, 5700);

  /// When the hero headline and truck start their own entrance.
  bool get heroStarted => ms >= 5250;

  bool get done => t >= 1;

  LogoRevealState get reveal => LogoRevealState(
    assemble: assemble,
    tilt: tilt,
    shine: shine,
    glow: glow,
    express: express,
    solutions: solutions,
  );
}

/// Full-screen splash that reveals the lockup in the centre, then flies it
/// into [targetKey] — the nav-bar logo — measured live from its render box
/// so it lands exactly on the slot at any window size.
class LogoIntroOverlay extends StatefulWidget {
  const LogoIntroOverlay({
    super.key,
    required this.animation,
    required this.targetKey,
    required this.markSize,
  });

  final Animation<double> animation;
  final GlobalKey targetKey;

  /// Mark size of the nav-bar logo, so the lockup lays out identically.
  final double markSize;

  @override
  State<LogoIntroOverlay> createState() => _LogoIntroOverlayState();
}

class _LogoIntroOverlayState extends State<LogoIntroOverlay> {
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.animation,
      builder: (context, _) {
        final tl = LogoIntroTimeline(widget.animation.value);
        if (tl.done) return const SizedBox.shrink();
        // Material gives the lockup the app's text style (the same one the
        // nav bar inherits), so the type matches and is never underlined.
        return AbsorbPointer(
          child: Material(
            type: MaterialType.transparency,
            child: Stack(
              children: [
                if (tl.fade < 1)
                  Positioned.fill(
                    child: Opacity(
                      opacity: 1 - tl.fade,
                      child: CustomPaint(painter: _StagePainter(tl)),
                    ),
                  ),
                Positioned.fill(
                  child: _Flight(
                    timeline: tl,
                    targetKey: widget.targetKey,
                    markSize: widget.markSize,
                    child: LogoReveal(
                      state: tl.reveal,
                      markSize: widget.markSize,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Places the lockup: centred and enlarged, then on an arc into the
/// target's on-screen rect. Worked out at paint time, when the lockup's
/// own size and the nav bar's layout for this frame are both known.
class _Flight extends SingleChildRenderObjectWidget {
  const _Flight({
    required this.timeline,
    required this.targetKey,
    required this.markSize,
    required super.child,
  });

  final LogoIntroTimeline timeline;
  final GlobalKey targetKey;
  final double markSize;

  @override
  _RenderFlight createRenderObject(BuildContext context) =>
      _RenderFlight(timeline, targetKey, markSize);

  @override
  void updateRenderObject(BuildContext context, _RenderFlight render) {
    render
      ..timeline = timeline
      ..targetKey = targetKey
      ..markSize = markSize;
  }
}

class _RenderFlight extends RenderProxyBox {
  _RenderFlight(this._timeline, this.targetKey, this.markSize);

  LogoIntroTimeline _timeline;
  GlobalKey targetKey;
  double markSize;

  set timeline(LogoIntroTimeline v) {
    if (v.t == _timeline.t) return;
    _timeline = v;
    markNeedsPaint();
  }

  @override
  void performLayout() {
    child?.layout(const BoxConstraints(), parentUsesSize: true);
    size = constraints.biggest;
  }

  /// On-screen rect of the nav-bar logo, in this box's coordinates.
  Rect? _target() {
    final target = targetKey.currentContext?.findRenderObject() as RenderBox?;
    if (target == null || !target.attached || !target.hasSize) return null;
    return MatrixUtils.transformRect(
      target.getTransformTo(this),
      Offset.zero & target.size,
    );
  }

  static Offset _bezier(Offset a, Offset c, Offset b, double t) {
    final u = 1 - t;
    return a * (u * u) + c * (2 * u * t) + b * (t * t);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => false;

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final tl = _timeline;
    final nat = child.size;
    // Close-up: the emblem alone, big in the middle of the screen.
    final kBig =
        math.min(size.width * 0.62, size.height * 0.46) / markSize * tl.settle;
    // Wide shot: the whole lockup, large on desktop, inside narrow phones.
    final kWide = math.min(
      3.2,
      math.min(size.width * 0.74 / nat.width, size.height * 0.3 / nat.height),
    );
    final z = tl.zoom;
    final k0 = kBig * math.pow(kWide / kBig, z);
    final focus = Offset.lerp(
      Offset(markSize / 2, nat.height / 2),
      Offset(nat.width / 2, nat.height / 2),
      z,
    )!;
    final start = size.center(Offset.zero) - focus * k0;
    var pos = start;
    var k = k0;
    final target = tl.fly > 0 ? _target() : null;
    if (target != null) {
      final k1 = target.width / nat.width;
      final end = target.topLeft;
      // Rises first, then glides left into the slot.
      final ctrl = Offset(
        start.dx + (end.dx - start.dx) * 0.22,
        start.dy + (end.dy - start.dy) * 0.92,
      );
      pos = _bezier(start, ctrl, end, tl.fly);
      k = k0 * math.pow(k1 / k0, tl.fly);
    }
    context.pushTransform(
      needsCompositing,
      offset,
      Matrix4.translationValues(pos.dx, pos.dy, 0)..scaleByDouble(k, k, 1, 1),
      (context, offset) => context.paintChild(child, offset),
    );
  }
}

/// The light stage: the hero's own blueprint grid and brand glows, so the
/// intro already sits in the landing page's world. The grid draws out from
/// the centre, the glows drift slowly, and a soft spotlight sits behind
/// the emblem.
class _StagePainter extends CustomPainter {
  _StagePainter(this.tl);

  final LogoIntroTimeline tl;

  static const _step = 72.0;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    final c = size.center(Offset.zero);
    final m = math.max(size.width, size.height);
    canvas.drawRect(full, Paint()..color = BrandColors.offWhite);

    final a = tl.stage;
    final time = tl.ms / 1000;

    // Brand glows, placed like the hero's, drifting slowly.
    void glow(Offset at, double r, Color color, double alpha) {
      canvas.drawCircle(
        at,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha * a),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: at, radius: r)),
      );
    }

    glow(
      Offset(
        size.width * (0.15 + 0.04 * math.sin(time * 0.6)),
        size.height * (0.75 - 0.04 * math.cos(time * 0.5)),
      ),
      size.width * 0.38,
      BrandColors.lime,
      0.2,
    );
    glow(
      Offset(
        size.width * (0.88 - 0.04 * math.cos(time * 0.55)),
        size.height * (0.2 + 0.04 * math.sin(time * 0.7)),
      ),
      size.width * 0.33,
      BrandColors.electric,
      0.18,
    );

    // Blueprint grid drawing out from the centre: each line fades in as
    // the front reaches it.
    final reach = m * 0.75 * Curves.easeInOutCubic.transform(a);
    final line = Paint()..strokeWidth = 1;
    double fadeAt(double d) => ((reach - d) / 160).clamp(0.0, 1.0);
    for (var x = 0.0; x < size.width; x += _step) {
      final f = fadeAt((x - c.dx).abs());
      if (f <= 0) continue;
      line.color = BrandColors.ink.withValues(alpha: 0.045 * f);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    for (var y = 0.0; y < size.height; y += _step) {
      final f = fadeAt((y - c.dy).abs());
      if (f <= 0) continue;
      line.color = BrandColors.ink.withValues(alpha: 0.045 * f);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }

    // Soft white spotlight lifting the centre.
    final r = m * 0.42;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.9 * a),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_StagePainter old) => old.tl.t != tl.t;
}
