import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/brand_logo.dart';
import 'camera3d.dart';
import 'truck_drive_controller.dart';

/// Camera framing for the free-floating truck, shared by the painter and the
/// interactive overlay so both agree on where the truck is on screen.
///
/// As the route progresses the camera zooms in (the truck grows from small
/// to filling the screen width), swings round from a front 3/4 view to a
/// side view and lowers its angle. Drag / hover offsets from the
/// [TruckDriveController] are added on top.
class TruckSceneLayout {
  TruckSceneLayout._(this.size, this.camera, this.zoom);

  static const double rearX = -4.35;
  static const double frontX = 4.5;
  static const double wheelRadius = 0.58;

  /// Scenery that scrolls past the (stationary) truck over the full route.
  static const double sceneryTravel = 24;

  /// Half-length of the visible road.
  static const double roadHalf = 24;

  final Size size;
  final Camera3D camera;

  /// 0 = small/far, 1 = full-size (fitted to the screen).
  final double zoom;

  // ── Route choreography ────────────────────────────────────────────────────
  //
  // Scroll progress p (0 → 1) is split into four acts:
  //   0.00–0.24  drive from the depot to the pickup point
  //   0.24–0.46  parked: waste is loaded into the dump bed
  //   0.46–0.76  haul to the disposal facility
  //   0.76–1.00  parked: the bed tips and the load slides into the pit

  static const double _driveA = 0.24, _loadEnd = 0.46, _driveC = 0.76;

  /// Largest bed angle while tipping (radians, ~41°).
  static const double maxTilt = 0.72;

  static double smooth(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  /// Position along the route (0 = depot, 1/3 = pickup, 1 = disposal).
  static double route(double p) {
    if (p <= _driveA) return smooth(p / _driveA) / 3;
    if (p <= _loadEnd) return 1 / 3;
    if (p <= _driveC) {
      return 1 / 3 + 2 / 3 * smooth((p - _loadEnd) / (_driveC - _loadEnd));
    }
    return 1;
  }

  /// 0..1: how much the ground moves per unit of scroll (0 while parked).
  static double groundRate(double p) {
    double d(double t) => 6 * t * (1 - t);
    final double r;
    if (p < _driveA) {
      r = d(p / _driveA) / 3 / _driveA;
    } else if (p >= _loadEnd && p < _driveC) {
      r =
          d((p - _loadEnd) / (_driveC - _loadEnd)) *
          2 /
          3 /
          (_driveC - _loadEnd);
    } else {
      r = 0;
    }
    return (r / 2.5).clamp(0.0, 1.0);
  }

  /// 0..1 progress of loading at the pickup point.
  static double loading(double p) =>
      ((p - _driveA - 0.02) / (_loadEnd - _driveA - 0.04)).clamp(0.0, 1.0);

  /// 0..1 progress of the dump at the disposal facility.
  static double dumping(double p) =>
      ((p - _driveC - 0.01) / (1 - _driveC - 0.03)).clamp(0.0, 1.0);

  /// Bed tilt, tailgate swing and share of the load already dumped for a
  /// dump progress [d]: the bed rises, the gate swings open, the load
  /// slides out, then everything settles back down.
  static ({double tilt, double gate, double out}) dumpState(double d) {
    final up = smooth((d - 0.04) / 0.4);
    final down = smooth((d - 0.8) / 0.2);
    final open = smooth((d - 0.12) / 0.18);
    final shut = smooth((d - 0.8) / 0.15);
    return (
      tilt: maxTilt * up * (1 - down),
      gate: 0.95 * open * (1 - shut),
      out: smooth((d - 0.22) / 0.5),
    );
  }

  factory TruckSceneLayout.of(Size size, TruckDriveController d) {
    var e = Curves.easeInOutCubic.transform(d.progress);
    // Frame the raised bed and the disposal pit behind the truck too.
    final lift = dumpState(dumping(d.progress)).tilt / maxTilt;
    var bay = smooth((d.progress - 0.66) / 0.12);
    if (d.lap > 0) {
      // A new run starts from the last pit, still zoomed in: ease the
      // camera back out over the first leg instead of cutting.
      e = _lerp(1, e, smooth(d.progress / _driveA));
      bay = math.max(bay, 1 - smooth(d.progress / 0.12));
    }
    final yaw = (_lerp(0.66, 0.34, e) + d.yawOffset).clamp(0.06, 1.15);
    final pitch = (_lerp(0.28, 0.14, e) + d.pitchOffset).clamp(0.05, 0.5);

    final probe = Camera3D(
      scale: 1,
      origin: Offset.zero,
      yaw: yaw.toDouble(),
      pitch: pitch.toDouble(),
    );
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (final x in [rearX - 0.2 - 4.2 * bay, frontX + 0.1]) {
      for (final y in [0.0, 3.8 + 2.2 * lift]) {
        for (final z in [-1.4, 1.5]) {
          final o = probe.project(V3(x, y, z));
          minX = math.min(minX, o.dx);
          maxX = math.max(maxX, o.dx);
          minY = math.min(minY, o.dy);
          maxY = math.max(maxY, o.dy);
        }
      }
    }
    final portrait = size.height > size.width * 1.2;
    final fit = math.min(
      size.width * (portrait ? 0.94 : 0.88) / (maxX - minX),
      size.height * (portrait ? 0.42 : 0.6) / (maxY - minY),
    );
    final scale = fit * _lerp(portrait ? 0.62 : 0.42, 1.0, e);
    final ground = _lerp(portrait ? 0.66 : 0.7, portrait ? 0.74 : 0.86, e);
    final origin = Offset(
      size.width / 2 - (minX + maxX) / 2 * scale,
      size.height * ground - maxY * scale,
    );
    return TruckSceneLayout._(
      size,
      Camera3D(
        scale: scale,
        origin: origin,
        yaw: yaw.toDouble(),
        pitch: pitch.toDouble(),
      ),
      e,
    );
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  /// Truck x in world space (the truck stays put; the world moves).
  double truckX(double p) => 0;

  /// Scenery offset at [p] (road marks and beacons slide past).
  double shift(double p) => -sceneryTravel * route(p);

  /// Ground distance covered at [p] — drives wheel rotation.
  double distance(double p) => sceneryTravel * route(p);

  /// Scenery x of route stage [i] (0..3): the nose reaches it at p = i/3.
  double stageX(int i) => frontX + sceneryTravel * i / 3;

  /// Screen point above the cab roof, for the floating status tag.
  Offset tagAnchor(double p, double bounce) =>
      camera.project(V3(0.6, 4.3 + bounce, 0));

  /// Screen-space bounds of the truck (for tap hit-testing).
  Rect truckBounds(double bounce) {
    var r = Rect.zero;
    var first = true;
    for (final x in [rearX, frontX]) {
      for (final y in [0.0, 3.4 + bounce]) {
        for (final z in [-1.3, 1.35]) {
          final o = camera.project(V3(x, y, z));
          final pr = Rect.fromCenter(center: o, width: 1, height: 1);
          r = first ? pr : r.expandToInclude(pr);
          first = false;
        }
      }
    }
    return r;
  }
}

/// Paints the floating scene: an illuminated road that dissolves into the
/// page, route beacons, shadows, headlight beams and the 3D truck.
class TruckScenePainter extends CustomPainter {
  TruckScenePainter({required this.drive, this.logo}) : super(repaint: drive);

  final TruckDriveController drive;
  final ui.Image? logo;

  static final V3 _light = const V3(-0.35, 0.85, 0.45).normalized();

  /// Horizontal fade so scenery melts into the page instead of a box.
  static Shader _fade(Size size, Color c, [double a = 1]) => ui.Gradient.linear(
    Offset.zero,
    Offset(size.width, 0),
    [
      c.withValues(alpha: 0),
      c.withValues(alpha: a),
      c.withValues(alpha: a),
      c.withValues(alpha: 0),
    ],
    const [0, 0.2, 0.8, 1],
  );

  @override
  void paint(Canvas canvas, Size size) {
    final layout = TruckSceneLayout.of(size, drive);
    final cam = layout.camera;
    final p = drive.progress;
    final shift = layout.shift(p);
    const travel = TruckSceneLayout.sceneryTravel;
    final lap = drive.lap;
    // Road marks follow the total distance so they never jump on a wrap.
    final ground = shift - travel * lap;

    _ground(canvas, size, cam, ground);
    _road(canvas, size, cam, ground);
    _routeTrail(canvas, size, cam, layout, p, shift);

    // Runs whose stops can be on screen: the previous one (its pit is
    // where this run starts), this one, and the next one in loop mode.
    final runs = [
      for (var l = math.max(0, lap - 2); l <= lap + (drive.loop ? 1 : 0); l++)
        l,
    ];
    final route = TruckSceneLayout.route(p);
    for (final l in runs) {
      _beacons(
        canvas,
        cam,
        layout,
        route - (l - lap),
        shift + travel * (l - lap),
        first: l == 0,
      );
    }
    final truck = _Truck(this, canvas, cam, layout, 0, p);
    // Stops of other runs: finished (p = 1) behind, untouched (p = 0) ahead.
    _Truck stopsOf(int l) => l == lap
        ? truck
        : _Truck(this, canvas, cam, layout, 0, l < lap ? 1.0 : 0.0);
    for (final l in runs) {
      final t = stopsOf(l);
      final sh = shift + travel * (l - lap);
      t.disposalBay(sh);
      t.pickupPad(sh);
    }
    _shadow(canvas, cam);
    _ping(canvas, cam);
    _speedStreaks(canvas, cam);
    _headlightBeams(canvas, cam);
    truck.paint();
    for (final l in runs) {
      stopsOf(l).pickupFront(shift + travel * (l - lap));
    }
  }

  // ── Scenery ───────────────────────────────────────────────────────────────

  void _ground(Canvas canvas, Size size, Camera3D cam, double shift) {
    final line = Paint()
      ..shader = _fade(size, BrandColors.ink, 0.07)
      ..strokeWidth = 1;
    const h = TruckSceneLayout.roadHalf;
    for (final z in const [-9.0, -6.5, -4.6, 4.4, 6.0]) {
      canvas.drawLine(
        cam.project(V3(-h, 0, z)),
        cam.project(V3(h, 0, z)),
        line,
      );
    }
    final start = (shift % 4) - h;
    for (var x = start; x < h; x += 4) {
      canvas.drawLine(
        cam.project(V3(x, 0, -10)),
        cam.project(V3(x, 0, -3)),
        line,
      );
      canvas.drawLine(
        cam.project(V3(x, 0, 3)),
        cam.project(V3(x, 0, 6.5)),
        line,
      );
    }
  }

  void _road(Canvas canvas, Size size, Camera3D cam, double shift) {
    const half = 2.9;
    const h = TruckSceneLayout.roadHalf;
    final road = cam.polygon(const [
      V3(-h, 0, -half),
      V3(h, 0, -half),
      V3(h, 0, half),
      V3(-h, 0, half),
    ]);
    canvas.drawPath(
      road,
      Paint()..shader = _fade(size, const Color(0xFF101827), 0.94),
    );

    // Illuminated edges: electric blue far side, lime near side.
    for (final (z, color) in [
      (-half, BrandColors.electric),
      (half, BrandColors.lime),
    ]) {
      final a = cam.project(V3(-h, 0.01, z));
      final b = cam.project(V3(h, 0.01, z));
      canvas.drawLine(
        a,
        b,
        Paint()
          ..shader = _fade(size, color, 0.4)
          ..strokeWidth = 8
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawLine(
        a,
        b,
        Paint()
          ..shader = _fade(size, color)
          ..strokeWidth = 1.8,
      );
    }

    // Centre dashes scroll with the scenery.
    final dash = Paint()..shader = _fade(size, Colors.white, 0.35);
    final start = (shift % 3.2) - h;
    for (var x = start; x < h - 1.5; x += 3.2) {
      canvas.drawPath(
        cam.polygon([
          V3(x, 0.01, -0.07),
          V3(x + 1.5, 0.01, -0.07),
          V3(x + 1.5, 0.01, 0.07),
          V3(x, 0.01, 0.07),
        ]),
        dash,
      );
    }
  }

  void _routeTrail(
    Canvas canvas,
    Size size,
    Camera3D cam,
    TruckSceneLayout layout,
    double p,
    double shift,
  ) {
    const z = 1.95;
    const h = TruckSceneLayout.roadHalf;
    final loop = drive.loop;
    final startX = loop || drive.lap > 0
        ? -h
        : math.max(-h, layout.stageX(0) + shift - 6);
    final endX = loop ? h : math.min(h, layout.stageX(3) + shift);

    if (TruckSceneLayout.rearX > startX) {
      final a = cam.project(V3(startX, 0.02, z));
      final b = cam.project(const V3(TruckSceneLayout.rearX, 0.02, z));
      canvas.drawLine(
        a,
        b,
        Paint()
          ..color = BrandColors.lime.withValues(alpha: 0.45)
          ..strokeWidth = 10
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawLine(
        a,
        b,
        Paint()
          ..shader = ui.Gradient.linear(a, b, [
            BrandColors.electric.withValues(alpha: 0),
            BrandColors.lime,
          ])
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }

    final dash = Paint()
      ..color = BrandColors.electric.withValues(alpha: 0.8)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var x = TruckSceneLayout.frontX + 0.6; x < endX; x += 0.9) {
      canvas.drawLine(
        cam.project(V3(x, 0.02, z)),
        cam.project(V3(math.min(x + 0.45, endX), 0.02, z)),
        dash,
      );
    }
  }

  /// Route beacons of one run; [s] is the truck's route position relative
  /// to that run. Stage 0 doubles as the previous run's last stage, so only
  /// the very [first] run draws it.
  void _beacons(
    Canvas canvas,
    Camera3D cam,
    TruckSceneLayout layout,
    double s,
    double shift, {
    bool first = true,
  }) {
    const z = -3.5;
    for (var i = first ? 0 : 1; i < 4; i++) {
      final x = layout.stageX(i) + shift;
      if (x.abs() > TruckSceneLayout.roadHalf - 1) continue;
      final reached = s >= i / 3 - 0.004;
      final next = !reached && s >= (i - 1) / 3;
      final color = reached ? BrandColors.lime : BrandColors.electric;
      final pulse = next ? (math.sin(drive.time * 5) + 1) / 2 : 0.0;

      final rr = 0.55 + pulse * 0.25;
      canvas.drawPath(
        cam.polygon([
          for (var k = 0; k < 24; k++)
            V3(
              x + math.cos(k / 24 * math.pi * 2) * rr,
              0.02,
              z + math.sin(k / 24 * math.pi * 2) * rr,
            ),
        ]),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color.withValues(alpha: 0.8 - pulse * 0.4),
      );
      final base = cam.project(V3(x, 0, z));
      final top = cam.project(V3(x, 1.9, z));
      canvas.drawLine(
        base,
        top,
        Paint()
          ..color = color.withValues(alpha: 0.5)
          ..strokeWidth = 6
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawLine(
        base,
        top,
        Paint()
          ..color = color
          ..strokeWidth = 2,
      );
      final orb = 0.22 * cam.scale * cam.perspective(V3(x, 1.9, z));
      glow(
        canvas,
        top,
        orb * (2.6 + pulse),
        orb,
        color.withValues(alpha: reached ? 0.35 : 0.2),
      );
      canvas.drawCircle(top, orb, Paint()..color = Colors.white);
    }
  }

  void _shadow(Canvas canvas, Camera3D cam) {
    final blur = 0.28 * cam.scale;
    canvas.drawPath(
      cam.polygon(const [
        V3(-4.9, 0, -1.5),
        V3(4.9, 0, -1.5),
        V3(4.7, 0, 1.9),
        V3(-5.3, 0, 1.9),
      ]),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.6)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
    canvas.drawPath(
      cam.polygon(const [
        V3(-4.0, 0.01, -1.0),
        V3(4.2, 0.01, -1.0),
        V3(4.2, 0.01, 1.2),
        V3(-4.0, 0.01, 1.2),
      ]),
      Paint()
        ..color = BrandColors.lime.withValues(alpha: 0.12 + 0.12 * drive.speed)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur * 2),
    );
  }

  /// Expanding "dispatch ping" rings after the truck is tapped.
  void _ping(Canvas canvas, Camera3D cam) {
    final age = drive.pingAge;
    if (age == null) return;
    for (var k = 0; k < 3; k++) {
      final t = age - k * 0.18;
      if (t <= 0 || t > 1.2) continue;
      final r = 3 + t * 14;
      final alpha = (1 - t / 1.2).clamp(0.0, 1.0);
      canvas.drawPath(
        cam.polygon([
          for (var i = 0; i < 48; i++)
            V3(
              math.cos(i / 48 * math.pi * 2) * r * 1.2,
              0.03,
              math.sin(i / 48 * math.pi * 2) * r * 0.7,
            ),
        ]),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = (k.isEven ? BrandColors.lime : BrandColors.electric)
              .withValues(alpha: alpha),
      );
    }
  }

  void _speedStreaks(Canvas canvas, Camera3D cam) {
    final s = drive.speed * TruckSceneLayout.groundRate(drive.progress);
    if (s < 0.04) return;
    const rear = TruckSceneLayout.rearX - 0.2;
    for (final (y, z, len) in const [
      (0.9, 1.4, 1.0),
      (1.6, 1.35, 1.4),
      (2.4, 1.35, 0.8),
      (3.1, 1.3, 1.2),
      (1.2, -0.6, 0.9),
    ]) {
      final a = cam.project(V3(rear, y, z));
      final b = cam.project(V3(rear - len * (1.5 + 4 * s), y, z));
      canvas.drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.linear(a, b, [
            BrandColors.electric.withValues(alpha: 0.6 * s),
            BrandColors.electric.withValues(alpha: 0),
          ]),
      );
    }
  }

  void _headlightBeams(Canvas canvas, Camera3D cam) {
    const f = TruckSceneLayout.frontX - 0.1;
    final glow =
        (0.55 + 0.35 * drive.speed + 0.05 * math.sin(drive.time * 3)) *
        (1 + 1.4 * drive.pingFlash);
    const warm = Color(0xFFFFF3C4);
    final start = cam.project(const V3(f, 0, 0));
    final end = cam.project(const V3(f + 9, 0, 0));
    canvas.drawPath(
      cam.polygon(const [
        V3(f, 0.02, -1.0),
        V3(f + 9, 0.02, -3.0),
        V3(f + 9, 0.02, 3.0),
        V3(f, 0.02, 1.0),
      ]),
      Paint()
        ..blendMode = BlendMode.plus
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.3 * cam.scale)
        ..shader = ui.Gradient.linear(start, end, [
          warm.withValues(alpha: (0.5 * glow).clamp(0.0, 1.0)),
          warm.withValues(alpha: 0),
        ]),
    );
    final lamp = cam.project(const V3(f, 1.3, 0.85));
    final c1 = cam.project(const V3(f + 8, 0, 3.2));
    final c2 = cam.project(const V3(f + 8, 0, -0.6));
    canvas.drawPath(
      Path()
        ..moveTo(lamp.dx, lamp.dy)
        ..lineTo(c1.dx, c1.dy)
        ..lineTo(c2.dx, c2.dy)
        ..close(),
      Paint()
        ..blendMode = BlendMode.plus
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.25 * cam.scale)
        ..shader = ui.Gradient.linear(lamp, end, [
          warm.withValues(alpha: (0.26 * glow).clamp(0.0, 1.0)),
          warm.withValues(alpha: 0),
        ]),
    );
  }

  // ── Shading helpers ───────────────────────────────────────────────────────

  /// A filled circle of radius [core] with `MaskFilter.blur(normal,
  /// [sigma])`, drawn as a radial gradient whose stops follow the exact
  /// Gaussian-blurred-disc profile. Same pixels as the blur, but a plain
  /// fill for the GPU instead of an offscreen blur pass every frame.
  static void glow(
    Canvas canvas,
    Offset center,
    double core,
    double sigma,
    Color color, {
    BlendMode blendMode = BlendMode.srcOver,
  }) {
    if (core <= 0) return;
    if (sigma <= 0.01) {
      canvas.drawCircle(
        center,
        core,
        Paint()
          ..color = color
          ..blendMode = blendMode,
      );
      return;
    }
    final r = core + 3 * sigma;
    final profile = _blurProfile(core / sigma);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..blendMode = blendMode
        ..shader = ui.Gradient.radial(center, r, [
          for (final v in profile.$2) color.withValues(alpha: color.a * v),
        ], profile.$1),
    );
  }

  static final Map<int, (List<double>, List<double>)> _profiles = {};

  /// Radial intensity of a disc of radius k·σ blurred by a Gaussian σ,
  /// sampled out to k·σ + 3σ. Cached per k (quantised to 0.05).
  static (List<double>, List<double>) _blurProfile(double k) {
    final key = (k * 20).round().clamp(1, 4000);
    return _profiles.putIfAbsent(key, () {
      final a = key / 20; // disc radius in units of sigma
      final rMax = a + 3;
      const n = 20;
      final stops = <double>[];
      final values = <double>[];
      for (var i = 0; i <= n; i++) {
        stops.add(i / n);
        values.add(_discBlur(i / n * rMax, a).clamp(0.0, 1.0));
      }
      values[n] = 0;
      return (stops, values);
    });
  }

  /// Share of a unit Gaussian centred at distance r that falls inside a
  /// disc of radius a: ∫₀ᵃ ρ·exp(-(r-ρ)²/2)·I₀(rρ)e^(-rρ) dρ (Simpson).
  static double _discBlur(double r, double a) {
    const m = 64;
    final h = a / m;
    var sum = 0.0;
    for (var j = 0; j <= m; j++) {
      final rho = j * h;
      final f = rho * math.exp(-(r - rho) * (r - rho) / 2) * _i0e(r * rho);
      sum += f * (j == 0 || j == m ? 1 : (j.isOdd ? 4 : 2));
    }
    return sum * h / 3;
  }

  /// I₀(x)·e^(-x) for x ≥ 0 (Abramowitz & Stegun 9.8.1 / 9.8.2).
  static double _i0e(double x) {
    if (x < 3.75) {
      final t = (x / 3.75) * (x / 3.75);
      final i0 =
          1 +
          t *
              (3.5156229 +
                  t *
                      (3.0899424 +
                          t *
                              (1.2067492 +
                                  t *
                                      (0.2659732 +
                                          t * (0.0360768 + t * 0.0045813)))));
      return i0 * math.exp(-x);
    }
    final t = 3.75 / x;
    final p =
        0.39894228 +
        t *
            (0.01328592 +
                t *
                    (0.00225319 +
                        t *
                            (-0.00157565 +
                                t *
                                    (0.00916281 +
                                        t *
                                            (-0.02057706 +
                                                t *
                                                    (0.02635537 +
                                                        t *
                                                            (-0.01647633 +
                                                                t * 0.00392377)))))));
    return p / math.sqrt(x);
  }

  static Color shade(Color c, double f) => f >= 1
      ? Color.lerp(c, Colors.white, (f - 1).clamp(0.0, 1.0))!
      : Color.lerp(Colors.black, c, f.clamp(0.0, 1.0))!;

  static double lambert(V3 n) => 0.62 + 0.5 * math.max(0, n.dot(_light));

  @override
  bool shouldRepaint(covariant TruckScenePainter old) => old.logo != logo;
}

/// Deterministic pseudo-random 0..1 for particle layouts.
double _hash(int i) {
  final v = math.sin(i * 12.9898 + 78.233) * 43758.5453;
  return v - v.floorToDouble();
}

/// Waste colours: soil, black / green / blue bags, rubble grey.
const _wastePalette = [
  Color(0xFF4A4436),
  Color(0xFF1E2622),
  Color(0xFF2F5E2A),
  Color(0xFF5A5F66),
  Color(0xFF34477A),
  Color(0xFF6B5B3A),
  Color(0xFF26302A),
];

/// Mixed-refuse surface colour for mesh cell [seed]: grimy brown-grey with
/// a faint tint of whatever is in it (bags, soil, rubble), never a pure hue.
Color _grime(int seed) {
  final base = Color.lerp(
    const Color(0xFF3B372F),
    const Color(0xFF615A4A),
    _hash(seed),
  )!;
  final tint =
      _wastePalette[(_hash(seed + 500) * _wastePalette.length).floor() %
          _wastePalette.length];
  return Color.lerp(base, tint, 0.35 * _hash(seed + 900))!;
}

/// Small lumpy height offset for mesh vertex (i, j) so heaps look piled,
/// not smooth.
double _lump(int i, int j) => (_hash(i * 13 + j * 29 + 7) - 0.5);

/// One frame of the dump truck model. Coordinates are in truck space
/// (x forward, y up, z towards the viewer); [_b] applies suspension to body
/// parts and [_bed] additionally tips the dump bed about its rear hinge.
class _Truck {
  _Truck(this.owner, this.canvas, this.cam, this.layout, this.tx, this.p)
    : _rate = TruckSceneLayout.groundRate(p),
      _load = TruckSceneLayout.loading(p),
      _dumpT = TruckSceneLayout.dumping(p) {
    _dump = TruckSceneLayout.dumpState(_dumpT);
    _ct = math.cos(_dump.tilt);
    _st = math.sin(_dump.tilt);
  }

  final TruckScenePainter owner;
  final Canvas canvas;
  final Camera3D cam;
  final TruckSceneLayout layout;
  final double tx;
  final double p;

  /// Ground speed factor (0 while parked) — wheels, bumps and pitch follow it.
  final double _rate;

  /// Loading (0..1) at the pickup point and dump progress (0..1).
  final double _load, _dumpT;
  late final ({double tilt, double gate, double out}) _dump;
  late final double _ct, _st;

  TruckDriveController get drive => owner.drive;

  static const _cab = [
    Offset(2.05, 0.75),
    Offset(4.3, 0.75),
    Offset(4.38, 1.55),
    Offset(4.3, 1.95),
    Offset(4.05, 2.05),
    Offset(3.6, 3.05),
    Offset(2.05, 3.05),
  ];
  static const _wheels = [-3.0, -1.78, 3.25];
  static const _r = TruckSceneLayout.wheelRadius;

  // Dump bed (truck space, before tipping).
  static const _bedRear = -4.35, _bedFront = 1.85;
  static const _bedFloor = 1.25, _bedTop = 3.0, _bedHalf = 1.25;
  static const _headTop = 3.38;
  static const _pivot = Offset(-4.15, 1.25);

  double get _bounce => drive.bounce * (0.3 + 0.7 * _rate);

  /// Body point (suspension + pitch applied).
  V3 _b(double x, double y, double z) =>
      V3(tx + x, y + _bounce + drive.pitch * _rate * x, z);

  /// Chassis point (half suspension).
  V3 _c(double x, double y, double z) => V3(tx + x, y + _bounce * 0.4, z);

  /// Dump-bed point: tipped about the rear hinge, then suspended.
  V3 _bed(double x, double y, double z) {
    final dx = x - _pivot.dx, dy = y - _pivot.dy;
    return _b(
      _pivot.dx + dx * _ct - dy * _st,
      _pivot.dy + dx * _st + dy * _ct,
      z,
    );
  }

  /// Rotates a bed-space normal by the tilt.
  V3 _rotN(double x, double y, double z) =>
      V3(x * _ct - y * _st, x * _st + y * _ct, z);

  void paint() {
    final angle =
        -(layout.distance(p) + TruckSceneLayout.sceneryTravel * drive.lap) / _r;

    for (final x in _wheels) {
      _farWheel(x);
    }
    _prism(
      [
        const Offset(-4.2, 0.42),
        const Offset(4.3, 0.42),
        const Offset(4.3, 0.85),
        const Offset(-4.2, 0.85),
      ],
      -1.0,
      1.0,
      _c,
      (n, path, rect) => _flat(const Color(0xFF1A2130), n),
    );
    // Sub-frame rails the bed rests on.
    _prism(
      [
        const Offset(-4.2, 0.85),
        const Offset(1.85, 0.85),
        const Offset(1.85, 1.22),
        const Offset(-4.2, 1.22),
      ],
      -0.75,
      0.75,
      _c,
      (n, path, rect) => _flat(const Color(0xFF242C3A), n),
    );
    _rearLights();
    _hydraulicRam();
    _dumpBed();
    _cabBody();
    _extras();
    for (final x in _wheels.take(2)) {
      _mudguard(x);
    }
    for (final x in _wheels) {
      _nearWheel(x, angle);
    }
    _bumper();
  }

  // ── Generic geometry ──────────────────────────────────────────────────────

  Paint _flat(Color c, V3 n) =>
      Paint()..color = TruckScenePainter.shade(c, TruckScenePainter.lambert(n));

  Paint _metal(Color c, V3 n, Rect r, {double sheen = 0.25}) {
    final l = TruckScenePainter.lambert(n);
    return Paint()
      ..shader = ui.Gradient.linear(
        r.topCenter,
        r.bottomCenter,
        [
          TruckScenePainter.shade(c, l + sheen),
          TruckScenePainter.shade(c, l),
          TruckScenePainter.shade(c, l * 0.72),
        ],
        const [0, 0.45, 1],
      );
  }

  /// Extrudes a CCW (x, y) [profile] between [z0] and [z1], draws the
  /// camera-facing faces back-to-front and returns the near-side path.
  /// [turn] rotates face normals (for the tipped bed).
  Path _prism(
    List<Offset> profile,
    double z0,
    double z1,
    V3 Function(double x, double y, double z) map,
    Paint Function(V3 normal, Path path, Rect bounds) paintFor, {
    V3 Function(V3 n)? turn,
  }) {
    final faces = <(double, V3, Path)>[];
    for (var i = 0; i < profile.length; i++) {
      final a = profile[i];
      final b = profile[(i + 1) % profile.length];
      var n = V3(b.dy - a.dy, -(b.dx - a.dx), 0).normalized();
      if (turn != null) n = turn(n);
      if (!cam.faces(n)) continue;
      final quad = [
        map(a.dx, a.dy, z0),
        map(b.dx, b.dy, z0),
        map(b.dx, b.dy, z1),
        map(a.dx, a.dy, z1),
      ];
      final mid = quad.reduce((u, v) => u + v) * 0.25;
      faces.add((cam.depth(mid), n, cam.polygon(quad)));
    }
    faces.sort((u, v) => u.$1.compareTo(v.$1));
    for (final f in faces) {
      canvas.drawPath(f.$3, paintFor(f.$2, f.$3, f.$3.getBounds()));
    }
    final near = cam.polygon([for (final o in profile) map(o.dx, o.dy, z1)]);
    const n = V3(0, 0, 1);
    canvas.drawPath(near, paintFor(n, near, near.getBounds()));
    return near;
  }

  /// Draws a flat polygon if its normal faces the camera.
  void _face(List<V3> pts, V3 normal, Paint Function(V3 n) paintFor) {
    if (!cam.faces(normal)) return;
    canvas.drawPath(cam.polygon(pts), paintFor(normal));
  }

  /// Unit normal of the quad a-b-c-d, flipped to point upwards.
  static V3 _upNormal(V3 a, V3 b, V3 c, V3 d) {
    final u = c - a, v = d - b;
    final n = V3(
      u.y * v.z - u.z * v.y,
      u.z * v.x - u.x * v.z,
      u.x * v.y - u.y * v.x,
    ).normalized();
    return n.y < 0 ? n * -1 : n;
  }

  /// Draws a list of (depth, path, colour) quads back to front.
  void _drawSorted(List<(double, Path, Color)> quads) {
    quads.sort((u, v) => u.$1.compareTo(v.$1));
    for (final q in quads) {
      canvas.drawPath(q.$2, Paint()..color = q.$3);
    }
  }

  void _withPlane(
    V3 Function(double, double, double) map,
    double x,
    double y,
    double z,
    void Function() draw,
  ) {
    final o = map(x, y, z);
    final m = cam.planeMatrix(
      o,
      (map(x + 1, y, z) - o),
      (map(x, y + 1, z) - o),
    );
    canvas.save();
    canvas.transform(m);
    draw();
    canvas.restore();
  }

  // ── Dump bed ──────────────────────────────────────────────────────────────

  void _hydraulicRam() {
    if (_dump.tilt < 0.01) return;
    final base = cam.project(_c(0.9, 0.9, 0));
    final top = cam.project(_bed(0.2, _bedFloor, 0));
    final mid = Offset.lerp(base, top, 0.5)!;
    final w = 0.16 * cam.scale;
    canvas.drawLine(
      base,
      mid,
      Paint()
        ..strokeWidth = w * 1.6
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF2B3340),
    );
    canvas.drawLine(
      mid,
      top,
      Paint()
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
          mid.translate(-w, 0),
          mid.translate(w, 0),
          const [Color(0xFF8C96A6), Colors.white, Color(0xFF5B6475)],
          const [0, 0.45, 1],
          TileMode.mirror,
        ),
    );
  }

  void _dumpBed() {
    const r = _bedRear, f = _bedFront, fl = _bedFloor, tp = _bedTop;
    const hz = _bedHalf, t = 0.09;
    Paint inner(V3 n) => _flat(const Color(0xFF3A4350), n);

    // Interior: far wall, floor, headboard, far top rail.
    _face(
      [
        _bed(r, fl, -hz + t),
        _bed(f, fl, -hz + t),
        _bed(f, _headTop, -hz + t),
        _bed(r, tp, -hz + t),
      ],
      _rotN(0, 0, 1),
      inner,
    );
    _face(
      [
        _bed(r, fl + 0.04, -hz),
        _bed(f, fl + 0.04, -hz),
        _bed(f, fl + 0.04, hz),
        _bed(r, fl + 0.04, hz),
      ],
      _rotN(0, 1, 0),
      (n) => _flat(const Color(0xFF2C333E), n),
    );
    _face(
      [
        _bed(f - t, fl, -hz),
        _bed(f - t, fl, hz),
        _bed(f - t, _headTop, hz),
        _bed(f - t, _headTop, -hz),
      ],
      _rotN(-1, 0, 0),
      inner,
    );
    _face(
      [
        _bed(r, tp, -hz),
        _bed(f - 0.4, tp, -hz),
        _bed(f - 0.4, tp, -hz + t),
        _bed(r, tp, -hz + t),
      ],
      _rotN(0, 1, 0),
      (n) => _flat(const Color(0xFF9BE15A), n),
    );

    _tailgate();
    _bedLoad();

    // Near wall (outer skin with the livery).
    final near = _prism(
      const [
        Offset(r, fl),
        Offset(f, fl),
        Offset(f, _headTop),
        Offset(f - 0.32, _headTop),
        Offset(f - 0.42, tp),
        Offset(r, tp),
      ],
      hz - t,
      hz,
      _bed,
      (n, path, rect) {
        if (n.z > 0.5) {
          return Paint()
            ..shader = ui.Gradient.linear(
              rect.topCenter,
              rect.bottomCenter,
              const [
                Color(0xFFB4F27A),
                BrandColors.lime,
                Color(0xFF4FAE24),
                BrandColors.leaf,
              ],
              const [0, 0.3, 0.75, 1],
            );
        }
        return _metal(const Color(0xFF9BE15A), n, rect);
      },
      turn: (n) => _rotN(n.x, n.y, n.z),
    );

    canvas.save();
    canvas.clipPath(near);
    // Royal-blue stripe + white pinstripe along the bottom.
    canvas.drawPath(
      cam.polygon([
        _bed(r - 0.1, fl, hz + 0.002),
        _bed(f + 0.1, fl, hz + 0.002),
        _bed(f + 0.1, fl + 0.24, hz + 0.002),
        _bed(r - 0.1, fl + 0.24, hz + 0.002),
      ]),
      Paint()
        ..shader = ui.Gradient.linear(
          cam.project(_bed(0, fl + 0.24, hz)),
          cam.project(_bed(0, fl, hz)),
          [BrandColors.electric, BrandColors.royal],
        ),
    );
    canvas.drawPath(
      cam.polygon([
        _bed(r - 0.1, fl + 0.28, hz + 0.002),
        _bed(f + 0.1, fl + 0.28, hz + 0.002),
        _bed(f + 0.1, fl + 0.32, hz + 0.002),
        _bed(r - 0.1, fl + 0.32, hz + 0.002),
      ]),
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );
    // Vertical stiffener ribs.
    final rib = Paint()
      ..color = Colors.black.withValues(alpha: 0.16)
      ..strokeWidth = 1.4;
    for (var x = -0.45; x < f - 0.2; x += 0.42) {
      canvas.drawLine(
        cam.project(_bed(x, fl + 0.36, hz + 0.003)),
        cam.project(_bed(x, tp - 0.06, hz + 0.003)),
        rib,
      );
    }
    // Specular sweep.
    canvas.drawPath(
      cam.polygon([
        _bed(-1.2, tp + 0.1, hz + 0.003),
        _bed(-0.4, tp + 0.1, hz + 0.003),
        _bed(-2.0, fl, hz + 0.003),
        _bed(-2.8, fl, hz + 0.003),
      ]),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.1)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.2 * cam.scale),
    );
    // Decals: emblem + lettering on the side plane.
    _withPlane(_bed, -4.05, tp - 0.1, hz + 0.004, () {
      canvas.scale(0.74);
      paintLogoEmblem(
        canvas,
        const Rect.fromLTWH(18, 6, 130, 130),
        image: owner.logo,
      );
      _Text.express.paint(canvas, const Offset(160, 22));
      _Text.wasteSolutions.paint(canvas, const Offset(164, 90));
      _Text.tagline.paint(canvas, const Offset(36, 146));
    });
    canvas.restore();

    // Near top rail, then the headboard front and the canopy over the cab.
    _face(
      [
        _bed(r, tp, hz - t),
        _bed(f - 0.42, tp, hz - t),
        _bed(f - 0.42, tp, hz),
        _bed(r, tp, hz),
      ],
      _rotN(0, 1, 0),
      (n) => _flat(const Color(0xFFC8F59A), n),
    );
    _face(
      [
        _bed(f, fl, -hz),
        _bed(f, fl, hz),
        _bed(f, _headTop, hz),
        _bed(f, _headTop, -hz),
      ],
      _rotN(1, 0, 0),
      (n) => _flat(BrandColors.leaf, n),
    );
    _prism(
      const [
        Offset(f - 0.32, _headTop - 0.07),
        Offset(f + 0.6, _headTop - 0.07),
        Offset(f + 0.6, _headTop),
        Offset(f - 0.32, _headTop),
      ],
      -hz,
      hz,
      _bed,
      (n, path, rect) => _metal(const Color(0xFF8FD452), n, rect, sheen: 0.35),
      turn: (n) => _rotN(n.x, n.y, n.z),
    );
  }

  /// Rear gate, hinged along its top edge; swings out while tipping.
  void _tailgate() {
    const r = _bedRear, fl = _bedFloor, tp = _bedTop, hz = _bedHalf;
    const len = tp - fl;
    final g = _dump.gate;
    final bx = r - len * math.sin(g), by = tp - len * math.cos(g);
    final pts = [
      _bed(r, tp, -hz),
      _bed(r, tp, hz),
      _bed(bx, by, hz),
      _bed(bx, by, -hz),
    ];
    final innerN = _rotN(math.cos(g), -math.sin(g), 0);
    final inside = cam.faces(innerN);
    final n = inside ? innerN : _rotN(-math.cos(g), math.sin(g), 0);
    canvas.drawPath(
      cam.polygon(pts),
      _flat(inside ? const Color(0xFF3A4350) : BrandColors.leaf, n),
    );
    canvas.drawLine(
      cam.project(_bed(r, tp, hz)),
      cam.project(_bed(bx, by, hz)),
      Paint()
        ..color = const Color(0xFF7CC444)
        ..strokeWidth = 0.08 * cam.scale,
    );
  }

  /// Load height above the bed floor at [n] + 1 samples from rear to front.
  List<double> _loadProfile(int n) {
    final remain = 1 - _dump.out;
    final mound = [
      for (var i = 0; i <= n; i++)
        0.12 +
            1.55 * _load +
            0.45 * _load * (1 - math.pow(i / n * 2 - 1, 2).toDouble()),
    ];
    if (_dump.tilt < 0.001 && remain >= 1) return mound;
    // Tipped: the surface stays level in the world, so the load slumps
    // towards the hinge; solve its level so the remaining volume matches.
    final slope = math.tan(_dump.tilt);
    final target = mound.reduce((a, b) => a + b) * remain;
    const xLen = _bedFront - _bedRear;
    List<double> at(double c) => [
      for (var i = 0; i <= n; i++)
        (c - i / n * xLen * slope).clamp(0.0, _bedTop - _bedFloor - 0.05),
    ];
    var lo = 0.0, hi = 12.0;
    for (var k = 0; k < 18; k++) {
      final mid = (lo + hi) / 2;
      if (at(mid).reduce((a, b) => a + b) > target) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    final slumped = at((lo + hi) / 2);
    final blend = (_dump.tilt / 0.12).clamp(0.0, 1.0);
    return [
      for (var i = 0; i <= n; i++)
        mound[i] * remain + (slumped[i] - mound[i] * remain) * blend,
    ];
  }

  /// The waste heap inside the bed.
  void _bedLoad() {
    if (_load <= 0.001 || _dump.out >= 0.999) return;
    const nx = 12, nz = 4;
    final h = _loadProfile(nx);
    const x0 = _bedRear + 0.12, x1 = _bedFront - 0.14;
    const z0 = -_bedHalf + 0.12, z1 = _bedHalf - 0.12;
    V3 pt(int i, int j) {
      final w = j / nz * 2 - 1;
      final edge = i == 0 || i == nx || j == 0 || j == nz;
      final y =
          h[i] * (0.86 + 0.14 * (1 - w * w)) +
          (edge ? 0 : _lump(i, j) * 0.22 * math.min(1.0, h[i] * 2));
      return _bed(
        x0 + (x1 - x0) * i / nx,
        _bedFloor + y,
        z0 + (z1 - z0) * j / nz,
      );
    }

    final quads = <(double, Path, Color)>[];
    for (var i = 0; i < nx; i++) {
      for (var j = 0; j < nz; j++) {
        if (h[i] < 0.02 && h[i + 1] < 0.02) continue;
        final a = pt(i, j), b = pt(i + 1, j), c = pt(i + 1, j + 1);
        final d = pt(i, j + 1);
        final base = _grime(i * 31 + j * 7);
        quads.add((
          cam.depth((a + c) * 0.5),
          cam.polygon([a, b, c, d]),
          TruckScenePainter.shade(
            base,
            TruckScenePainter.lambert(_upNormal(a, b, c, d)) + 0.04,
          ),
        ));
      }
    }
    _drawSorted(quads);
    // Bags, boxes, bottles and tyres sticking out of the heap; they ride
    // the heap as it slumps and drop away once their spot has emptied.
    final items = <(double, V3, int)>[];
    for (var k = 0; k < 16; k++) {
      if (_load < (k + 1) / 17) continue;
      final i = (1 + _hash(k * 5 + 1) * (nx - 2)).floor();
      if (h[i] < 0.18) continue;
      final z = (_hash(k * 5 + 2) - 0.5) * 1.7;
      final pos = _bed(
        x0 + (x1 - x0) * (i + _hash(k * 5 + 3) - 0.5) / nx,
        _bedFloor + h[i] * 0.95 + 0.05,
        z,
      );
      items.add((cam.depth(pos), pos, k));
    }
    items.sort((u, v) => u.$1.compareTo(v.$1));
    for (final (_, pos, k) in items) {
      _debris(
        cam.project(pos),
        cam.scale * cam.perspective(pos) * (0.8 + 0.35 * _hash(k + 300)),
        k,
        (_hash(k + 200) - 0.5) * 1.2 - _dump.tilt,
      );
    }
  }

  void _mudguard(double x) {
    _prism(
      [
        Offset(x - 0.78, 1.18),
        Offset(x + 0.78, 1.18),
        Offset(x + 0.78, 1.24),
        Offset(x - 0.78, 1.24),
      ],
      0.9,
      1.38,
      _c,
      (n, path, r) => _flat(const Color(0xFF151A24), n),
    );
  }

  void _rearLights() {
    final hazard = _dumpT > 0 && _dumpT < 1 && math.sin(drive.time * 9) > 0;
    for (final z in const [-0.95, 0.95]) {
      final c = cam.project(_c(-4.22, 0.66, z));
      final color = hazard ? const Color(0xFFFFB020) : const Color(0xFFFF3B3B);
      canvas.drawCircle(c, 0.09 * cam.scale, Paint()..color = color);
      TruckScenePainter.glow(
        canvas,
        c,
        0.38 * cam.scale,
        0.25 * cam.scale,
        color.withValues(alpha: hazard ? 0.55 : 0.3),
        blendMode: BlendMode.plus,
      );
    }
  }

  // ── Waste items ───────────────────────────────────────────────────────────

  /// A piece of mixed refuse at screen point [c] ([s] = pixels per metre):
  /// mostly rubbish bags, plus cardboard, bottles, tyres, paper and cans.
  void _debris(Offset c, double s, int k, double spin) {
    switch (k % 9) {
      case 2:
      case 7:
        _box(c, s, k, spin);
      case 4:
        _bottle(c, s, k, spin);
      case 5:
        _tyre(c, s, spin);
      case 8:
        _paper(c, s, k, spin);
      case 6:
        _can(c, s, k, spin);
      default:
        _bag(c, s, k, spin);
    }
  }

  /// A tied rubbish bag: lumpy plastic with a knot, creases and sheen.
  void _bag(Offset c, double s, int k, double spin) {
    const colors = [
      Color(0xFF15181D), // black bin liner
      Color(0xFF1F2A1E), // dark green
      Color(0xFF15181D),
      Color(0xFF3B4250), // grey
      Color(0xFF2D3A5C), // blue recycling
      Color(0xFFD8D4C8), // white kitchen bag
    ];
    final base = colors[(k * 7 + 3) % colors.length];
    final w = (0.42 + 0.12 * _hash(k + 11)) * s;
    final h = (0.36 + 0.1 * _hash(k + 12)) * s;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(spin);
    // Lumpy outline: an ellipse with irregular bulges, flatter at the base.
    final body = Path();
    const n = 14;
    for (var i = 0; i <= n; i++) {
      final a = i / n * math.pi * 2;
      final bulge = 1 + 0.1 * (_hash(k * 17 + i % n) - 0.5) * 2;
      final flat = math.sin(a) > 0 ? 0.85 : 1.0;
      final pt = Offset(
        math.cos(a) * w / 2 * bulge,
        math.sin(a) * h / 2 * bulge * flat,
      );
      if (i == 0) {
        body.moveTo(pt.dx, pt.dy);
      } else {
        final pa = (i - 0.5) / n * math.pi * 2;
        final ctrl = Offset(
          math.cos(pa) * w / 2 * (bulge + 0.08),
          math.sin(pa) * h / 2 * (bulge + 0.08) * flat,
        );
        body.quadraticBezierTo(ctrl.dx, ctrl.dy, pt.dx, pt.dy);
      }
    }
    body.close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(-0.25 * w, -0.3 * h),
          0.75 * w,
          [
            TruckScenePainter.shade(base, 1.35),
            base,
            TruckScenePainter.shade(base, 0.55),
          ],
          const [0, 0.45, 1],
        ),
    );
    // Creases.
    final crease = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, 0.012 * s)
      ..strokeCap = StrokeCap.round
      ..color = TruckScenePainter.shade(base, 0.45).withValues(alpha: 0.8);
    for (var i = 0; i < 3; i++) {
      final x = (-0.25 + 0.25 * i + (_hash(k + i + 30) - 0.5) * 0.1) * w;
      canvas.drawPath(
        Path()
          ..moveTo(x * 0.6, -0.42 * h)
          ..quadraticBezierTo(x + 0.06 * w, 0, x * 1.1, 0.32 * h),
        crease,
      );
    }
    // Plastic sheen.
    canvas.drawPath(
      Path()
        ..moveTo(-0.32 * w, -0.05 * h)
        ..quadraticBezierTo(-0.28 * w, -0.32 * h, -0.05 * w, -0.4 * h),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, 0.03 * s)
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.28),
    );
    // Knot with two ears.
    final knot = Paint()..color = TruckScenePainter.shade(base, 0.8);
    canvas.drawPath(
      Path()
        ..moveTo(-0.05 * w, -0.44 * h)
        ..lineTo(0.05 * w, -0.44 * h)
        ..lineTo(0.02 * w, -0.56 * h)
        ..lineTo(-0.02 * w, -0.56 * h)
        ..close(),
      knot,
    );
    for (final side in const [-1.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(0, -0.55 * h)
          ..quadraticBezierTo(
            side * 0.16 * w,
            -0.78 * h,
            side * 0.2 * w,
            -0.6 * h,
          )
          ..quadraticBezierTo(side * 0.1 * w, -0.6 * h, 0, -0.55 * h),
        Paint()..color = TruckScenePainter.shade(base, 1.1),
      );
    }
    canvas.restore();
  }

  /// A battered cardboard box with tape.
  void _box(Offset c, double s, int k, double spin) {
    final w = (0.34 + 0.12 * _hash(k + 40)) * s;
    final h = (0.24 + 0.1 * _hash(k + 41)) * s;
    final d = 0.12 * s;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(spin);
    const card = Color(0xFFA57A45);
    final front = Rect.fromLTWH(-w / 2, -h / 2 + d / 2, w, h);
    canvas.drawRect(front, Paint()..color = card);
    canvas.drawPath(
      Path()
        ..moveTo(front.left, front.top)
        ..lineTo(front.left + d, front.top - d)
        ..lineTo(front.right + d, front.top - d)
        ..lineTo(front.right, front.top)
        ..close(),
      Paint()..color = TruckScenePainter.shade(card, 1.2),
    );
    canvas.drawPath(
      Path()
        ..moveTo(front.right, front.top)
        ..lineTo(front.right + d, front.top - d)
        ..lineTo(front.right + d, front.bottom - d)
        ..lineTo(front.right, front.bottom)
        ..close(),
      Paint()..color = TruckScenePainter.shade(card, 0.7),
    );
    // Tape strip and a dented corner.
    canvas.drawRect(
      Rect.fromLTWH(-0.04 * w + d / 2, front.top - d, 0.08 * w, d),
      Paint()..color = const Color(0xFFD9C79A),
    );
    canvas.drawLine(
      Offset(front.left + 0.15 * w, front.bottom),
      Offset(front.left + 0.3 * w, front.top + 0.4 * h),
      Paint()
        ..strokeWidth = math.max(0.6, 0.01 * s)
        ..color = TruckScenePainter.shade(card, 0.6),
    );
    canvas.restore();
  }

  /// A crushed plastic bottle.
  void _bottle(Offset c, double s, int k, double spin) {
    final l = 0.3 * s, r = 0.055 * s;
    final tint = k.isEven ? const Color(0xFF9CC7E0) : const Color(0xFFB8D9B0);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(spin + 0.6);
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(-l / 2, -r, l * 0.78, 2 * r),
      Radius.circular(r * 0.8),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, -r),
          Offset(0, r),
          [
            Colors.white.withValues(alpha: 0.9),
            tint.withValues(alpha: 0.85),
            TruckScenePainter.shade(tint, 0.6).withValues(alpha: 0.9),
          ],
          const [0, 0.35, 1],
        ),
    );
    // Neck and cap.
    canvas.drawRect(
      Rect.fromLTWH(l * 0.28, -r * 0.5, l * 0.12, r),
      Paint()..color = tint.withValues(alpha: 0.85),
    );
    canvas.drawRect(
      Rect.fromLTWH(l * 0.4, -r * 0.6, l * 0.08, r * 1.2),
      Paint()..color = const Color(0xFF1F5FD0),
    );
    // Label.
    canvas.drawRect(
      Rect.fromLTWH(-l * 0.25, -r, l * 0.25, 2 * r),
      Paint()..color = const Color(0xFFD23A2E).withValues(alpha: 0.85),
    );
    canvas.restore();
  }

  /// An old tyre.
  void _tyre(Offset c, double s, double spin) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(spin);
    canvas.scale(1, 0.55);
    final r = 0.26 * s;
    canvas.drawCircle(
      Offset.zero,
      r * 0.78,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.45
        ..color = const Color(0xFF1A1B1D),
    );
    canvas.drawCircle(
      Offset.zero,
      r * 0.78,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.6, r * 0.06)
        ..color = const Color(0xFF3A3C40),
    );
    canvas.restore();
  }

  /// A crumpled sheet of paper / newspaper.
  void _paper(Offset c, double s, int k, double spin) {
    final r = 0.15 * s;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(spin);
    final path = Path();
    for (var i = 0; i < 9; i++) {
      final a = i / 9 * math.pi * 2;
      final rr = r * (0.65 + 0.45 * _hash(k * 9 + i + 60));
      final pt = Offset(math.cos(a) * rr, math.sin(a) * rr * 0.7);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFE4DFD2));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.5, 0.01 * s)
        ..color = const Color(0xFF9C968A),
    );
    canvas.restore();
  }

  /// A dented drink can.
  void _can(Offset c, double s, int k, double spin) {
    final w = 0.09 * s, h = 0.16 * s;
    final col = k.isEven ? const Color(0xFFC8242B) : const Color(0xFF9EA6AF);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(spin + 1.2);
    final body = Rect.fromCenter(center: Offset.zero, width: w, height: h);
    canvas.drawRect(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          body.centerLeft,
          body.centerRight,
          [
            TruckScenePainter.shade(col, 0.6),
            TruckScenePainter.shade(col, 1.4),
            col,
          ],
          const [0, 0.35, 1],
        ),
    );
    canvas.drawRect(
      Rect.fromLTWH(body.left, body.top - 0.015 * s, w, 0.02 * s),
      Paint()..color = const Color(0xFFCDD2D8),
    );
    canvas.restore();
  }

  /// A yellow hazardous-waste drum.
  void _drum(Offset c, double s, double spin) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(spin);
    final body = Rect.fromCenter(
      center: Offset.zero,
      width: 0.32 * s,
      height: 0.42 * s,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, Radius.circular(0.04 * s)),
      Paint()
        ..shader = ui.Gradient.linear(
          body.centerLeft,
          body.centerRight,
          const [Color(0xFFB98500), Color(0xFFFFD233), Color(0xFFC99200)],
          const [0, 0.4, 1],
        ),
    );
    final band = Paint()
      ..color = const Color(0xFF2A2A2A)
      ..strokeWidth = 0.025 * s;
    for (final y in const [-0.12, 0.12]) {
      canvas.drawLine(Offset(-0.16 * s, y * s), Offset(0.16 * s, y * s), band);
    }
    canvas.drawCircle(
      Offset.zero,
      0.05 * s,
      Paint()..color = const Color(0xFF1A1A1A),
    );
    canvas.restore();
  }

  // ── Pickup point (act 2) ──────────────────────────────────────────────────

  static const _items = 12;
  static const _pickupZ = 3.75;

  /// Collection point x for the current scenery shift (beside the bed when
  /// the truck is parked at the pickup stage).
  double _pickupX(double shift) => layout.stageX(1) + shift - 3.9;

  V3 _itemSource(int k, double xs) {
    final layer = k ~/ 5;
    return V3(
      xs + (_hash(k * 3 + 11) - 0.5) * 1.3,
      0.2 + layer * 0.3 + _hash(k) * 0.05,
      _pickupZ + (_hash(k * 3 + 12) - 0.5) * 0.6,
    );
  }

  V3 _itemTarget(int k) {
    final start = (_items - 1 - k) / _items * 0.82;
    return _b(
      -3.6 + _hash(k * 7 + 3) * 4.6,
      _bedFloor + 0.3 + 1.6 * (start + 0.1),
      (_hash(k * 7 + 4) - 0.5) * 1.2,
    );
  }

  /// 0 = waiting on the pad, 1 = landed in the bed. Top of the pile first.
  double _itemFlight(int k) {
    final start = (_items - 1 - k) / _items * 0.82;
    return ((_load - start) / 0.18).clamp(0.0, 1.0);
  }

  V3 _itemAt(int k, double xs, double t) {
    final src = _itemSource(k, xs);
    if (t <= 0) return src;
    return src + (_itemTarget(k) - src) * t + V3(0, 3.2 * 4 * t * (1 - t), 0);
  }

  /// Ground pad of the collection point (drawn before the truck).
  void pickupPad(double shift) {
    final xs = _pickupX(shift);
    if (xs.abs() > TruckSceneLayout.roadHalf - 2) return;
    const z0 = 3.1, z1 = 4.45;
    final pad = [
      V3(xs - 1.9, 0.005, z0),
      V3(xs + 1.9, 0.005, z0),
      V3(xs + 1.9, 0.005, z1),
      V3(xs - 1.9, 0.005, z1),
    ];
    canvas.drawPath(cam.polygon(pad), Paint()..color = const Color(0xFFDCE3EC));
    final active = math.sin(math.pi * _load);
    canvas.drawPath(
      cam.polygon(pad),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 + 3 * active
        ..color = BrandColors.lime.withValues(alpha: 0.55 + 0.45 * active),
    );
  }

  /// Bins, the waste pile and items flying into the bed (after the truck).
  void pickupFront(double shift) {
    final xs = _pickupX(shift);
    if (xs.abs() > TruckSceneLayout.roadHalf - 2) return;
    final active = math.sin(math.pi * _load);

    // Guided pickup arc: a glowing dashed path from the pile into the bed.
    if (active > 0.02) {
      final a = cam.project(V3(xs, 0.6, _pickupZ));
      final b = cam.project(_b(-1.2, _bedTop + 0.4, 0));
      final ctrl = cam.project(V3((xs - 1.2) / 2, 5.2, _pickupZ / 2));
      final arc = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(ctrl.dx, ctrl.dy, b.dx, b.dy);
      canvas.drawPath(
        arc,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..color = BrandColors.lime.withValues(alpha: 0.18 * active)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      final dash = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = BrandColors.lime.withValues(alpha: 0.85 * active);
      final off = (drive.time * 60) % 18;
      for (final m in arc.computeMetrics()) {
        for (var d = off; d < m.length; d += 18) {
          canvas.drawPath(m.extractPath(d, math.min(d + 8, m.length)), dash);
        }
      }
    }

    // Wheelie bins with lids that flip open while loading.
    _bin(xs - 1.45, const Color(0xFF2F7A2A), active);
    _bin(xs + 1.45, const Color(0xFF1F4FB8), active);

    // Waste items: waiting on the pad, in flight, or already in the bed.
    final order = [for (var k = 0; k < _items; k++) k]
      ..sort(
        (a, b) => cam
            .depth(_itemAt(a, xs, _itemFlight(a)))
            .compareTo(cam.depth(_itemAt(b, xs, _itemFlight(b)))),
      );
    for (final k in order) {
      final t = _itemFlight(k);
      if (t >= 1) continue;
      final pos = _itemAt(k, xs, t);
      final s = cam.scale * cam.perspective(pos);
      final spin = t * math.pi * 2 * (_hash(k + 40) > 0.5 ? 1 : -1);
      if (t > 0 && t < 0.9) {
        final prev = _itemAt(k, xs, math.max(0.0, t - 0.08));
        canvas.drawLine(
          cam.project(prev),
          cam.project(pos),
          Paint()
            ..strokeWidth = 0.1 * s
            ..strokeCap = StrokeCap.round
            ..color = BrandColors.lime.withValues(alpha: 0.35),
        );
      }
      final fade = t > 0.86;
      if (fade) {
        canvas.saveLayer(
          null,
          Paint()..color = Colors.white.withValues(alpha: (1 - t) / 0.14),
        );
      }
      if (k % 6 == 0) {
        _drum(cam.project(pos), s, spin);
      } else {
        _debris(cam.project(pos), s, k, spin);
      }
      if (fade) canvas.restore();
    }
  }

  void _bin(double x, Color color, double open) {
    const z0 = _pickupZ - 0.32, z1 = _pickupZ + 0.32;
    const h = 1.05;
    final x0 = x - 0.32, x1 = x + 0.32;
    Paint shade(V3 n) => _flat(color, n);
    _face(
      [V3(x1, 0, z0), V3(x1, 0, z1), V3(x1, h, z1), V3(x1, h, z0)],
      const V3(1, 0, 0),
      shade,
    );
    _face(
      [V3(x0, 0, z0), V3(x0, 0, z1), V3(x0, h, z1), V3(x0, h, z0)],
      const V3(-1, 0, 0),
      shade,
    );
    _face(
      [V3(x0, 0, z1), V3(x1, 0, z1), V3(x1, h, z1), V3(x0, h, z1)],
      const V3(0, 0, 1),
      shade,
    );
    // White recycling band.
    canvas.drawPath(
      cam.polygon([
        V3(x0, 0.62, z1 + 0.002),
        V3(x1, 0.62, z1 + 0.002),
        V3(x1, 0.74, z1 + 0.002),
        V3(x0, 0.74, z1 + 0.002),
      ]),
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );
    // Lid hinged at the back edge, swinging up and back.
    final a = open * 1.9;
    final ly = h + 0.64 * math.sin(a), lz = z0 + 0.64 * math.cos(a);
    canvas.drawPath(
      cam.polygon([
        V3(x0, h, z0),
        V3(x1, h, z0),
        V3(x1, ly, lz),
        V3(x0, ly, lz),
      ]),
      _flat(
        TruckScenePainter.shade(color, 0.75),
        V3(0, math.cos(a), -math.sin(a) + 0.001),
      ),
    );
  }

  // ── Disposal facility (act 4) ─────────────────────────────────────────────

  /// Centre x of the tipping pit, just behind the truck once it is parked.
  double _bayX(double shift) =>
      layout.stageX(3) +
      shift -
      (TruckSceneLayout.frontX - TruckSceneLayout.rearX) -
      1.35;

  /// Pit, dumped pile, falling stream and dust (drawn before the truck).
  void disposalBay(double shift) {
    final bx = _bayX(shift);
    if (bx.abs() > TruckSceneLayout.roadHalf - 1) return;
    const hx = 1.75, hz = 2.05;

    // Recessed pit.
    final pit = cam.polygon([
      V3(bx - hx, 0.012, -hz),
      V3(bx + hx, 0.012, -hz),
      V3(bx + hx, 0.012, hz),
      V3(bx - hx, 0.012, hz),
    ]);
    final pb = pit.getBounds();
    canvas.drawPath(
      pit,
      Paint()
        ..shader = ui.Gradient.radial(pb.center, pb.longestSide * 0.6, const [
          Color(0xFF05070B),
          Color(0xFF131B28),
        ]),
    );
    // Hazard-striped rim.
    final stripe = Paint()..color = const Color(0xFFFFC21A);
    const step = 2 * hx / 14;
    for (var i = 0; i < 14; i += 2) {
      final x = bx - hx + i * step;
      for (final z in const [hz, -hz]) {
        final dz = z > 0 ? -0.16 : 0.16;
        canvas.drawPath(
          cam.polygon([
            V3(x, 0.014, z),
            V3(x + step, 0.014, z),
            V3(x + step - 0.1, 0.014, z + dz),
            V3(x - 0.1, 0.014, z + dz),
          ]),
          stripe,
        );
      }
    }
    final done = TruckSceneLayout.smooth((_dumpT - 0.78) / 0.2);
    final glow = 0.4 + 0.6 * math.max(math.sin(math.pi * _dumpT), done);
    canvas.drawPath(
      pit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = BrandColors.lime.withValues(alpha: 0.5 * glow),
    );

    _dumpedPile(bx);
    _stream(bx);

    // Processed: expanding eco scan rings and rising sparks.
    if (done <= 0) return;
    for (var k = 0; k < 2; k++) {
      final ph = (drive.time * 0.5 + k * 0.5) % 1;
      final rr = 1.2 + ph * 2.6;
      canvas.drawPath(
        cam.polygon([
          for (var i = 0; i < 36; i++)
            V3(
              bx + math.cos(i / 36 * math.pi * 2) * rr,
              0.03,
              math.sin(i / 36 * math.pi * 2) * rr * 0.9,
            ),
        ]),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = BrandColors.lime.withValues(alpha: (1 - ph) * 0.7 * done),
      );
    }
    for (var k = 0; k < 14; k++) {
      final ph = (drive.time * 0.35 + _hash(k + 90)) % 1;
      final pos = V3(
        bx + (_hash(k + 91) - 0.5) * 2.4,
        0.4 + ph * 3.2,
        (_hash(k + 92) - 0.5) * 2.4,
      );
      canvas.drawCircle(
        cam.project(pos),
        (0.05 + 0.04 * _hash(k)) * cam.scale,
        Paint()
          ..color = (k.isEven ? BrandColors.lime : const Color(0xFF9BE15A))
              .withValues(alpha: (1 - ph) * 0.8 * done),
      );
    }
  }

  /// Mound in the pit; grows with the share of the load dumped.
  void _dumpedPile(double bx) {
    final out = _dump.out;
    if (out <= 0.002) return;
    final height = 1.15 * out;
    final rx = 0.45 + 1.15 * math.sqrt(out), rz = rx * 0.95;
    const rings = 5, segs = 18;
    final cx = bx - 0.15;
    V3 pt(int i, int j) {
      final rho = i / rings;
      final a = j / segs * math.pi * 2;
      final bump = 1 + 0.12 * math.sin(a * 3 + i);
      final jj = j % segs;
      final lump = i == 0 || i == rings ? 0.0 : _lump(i, jj) * 0.18 * out;
      return V3(
        cx + math.cos(a) * rho * rx * bump,
        0.02 + height * math.pow(1 - rho * rho, 1.3).toDouble() + lump,
        math.sin(a) * rho * rz * bump,
      );
    }

    final quads = <(double, Path, Color)>[];
    for (var i = 0; i < rings; i++) {
      for (var j = 0; j < segs; j++) {
        final a = pt(i, j), b = pt(i + 1, j), c = pt(i + 1, j + 1);
        final d = pt(i, j + 1);
        final base = _grime(i * 19 + j * 3);
        quads.add((
          cam.depth((a + c) * 0.5),
          cam.polygon([a, b, c, d]),
          TruckScenePainter.shade(
            base,
            TruckScenePainter.lambert(_upNormal(a, b, c, d)) + 0.04,
          ),
        ));
      }
    }
    _drawSorted(quads);

    // Refuse on the mound: more of it shows as the pile grows.
    final items = <(double, V3, int)>[];
    final count = (22 * out).floor();
    for (var k = 0; k < count; k++) {
      final rho = math.sqrt(_hash(k * 3 + 400)) * 0.85;
      final a = _hash(k * 3 + 401) * math.pi * 2;
      final pos = V3(
        cx + math.cos(a) * rho * rx,
        0.06 + height * math.pow(1 - rho * rho, 1.3).toDouble(),
        math.sin(a) * rho * rz,
      );
      items.add((cam.depth(pos), pos, k + 3));
    }
    items.sort((u, v) => u.$1.compareTo(v.$1));
    for (final (_, pos, k) in items) {
      _debris(
        cam.project(pos),
        cam.scale * cam.perspective(pos) * (0.75 + 0.35 * _hash(k + 410)),
        k,
        (_hash(k + 420) - 0.5) * 2.4,
      );
    }
  }

  /// Load pouring off the tipped bed, plus dust where it lands.
  void _stream(double bx) {
    final out = _dump.out;
    final flow = (out > 0.005 && out < 0.995 && _dump.tilt > 0.2)
        ? math.min(1.0, math.sin(math.pi * out) * 2.2)
        : 0.0;
    if (flow <= 0) return;
    final pileTop = 0.02 + 1.15 * out;

    // Bulk sheet of material sliding off the lip.
    final l0 = _bed(_bedRear - 0.05, _bedFloor + 0.1, -1.0);
    final l1 = _bed(_bedRear - 0.05, _bedFloor + 0.1, 1.0);
    final g0 = V3(bx + 0.2, pileTop * 0.7, -0.9);
    final g1 = V3(bx + 0.2, pileTop * 0.7, 0.9);
    canvas.drawPath(
      cam.polygon([l0, l1, g1, g0]),
      Paint()
        ..shader = ui.Gradient.linear(cam.project(l0), cam.project(g0), [
          const Color(0xFF3F3A2E).withValues(alpha: 0.85 * flow),
          const Color(0xFF2A2A24).withValues(alpha: 0.55 * flow),
        ]),
    );

    // Tumbling chunks.
    for (var j = 0; j < 36; j++) {
      final ph = (drive.time * 1.2 + _hash(j)) % 1;
      final tt = ph * 0.7;
      final e = _bed(
        _bedRear - 0.05,
        _bedFloor + 0.1 + _hash(j + 70) * 0.5,
        (_hash(j + 50) - 0.5) * 1.9,
      );
      final pos = V3(
        e.x - (1.0 + _hash(j + 60) * 1.4) * tt,
        e.y + 0.4 * tt - 4.9 * tt * tt,
        e.z,
      );
      if (pos.y < pileTop * 0.6) continue;
      final s = cam.scale * cam.perspective(pos);
      if (j % 3 == 0) {
        // Bags, boxes and bottles tumbling out with the bulk.
        _debris(
          cam.project(pos),
          s * (0.7 + 0.3 * _hash(j + 81)),
          j,
          tt * 6 * (_hash(j + 82) > 0.5 ? 1 : -1),
        );
      } else {
        // Loose dirt and small scraps.
        canvas.drawCircle(
          cam.project(pos),
          (0.035 + 0.05 * _hash(j + 80)) * s,
          Paint()..color = _grime(j + 700).withValues(alpha: flow),
        );
      }
    }

    // Dust billowing from the pit.
    for (var k = 0; k < 7; k++) {
      final ph = (drive.time * 0.55 + k / 7) % 1;
      final pos = V3(
        bx + math.cos(k * 2.1) * 1.1,
        pileTop * 0.6 + ph * 1.8,
        math.sin(k * 2.1) * 1.1,
      );
      final rad = (0.35 + ph * 0.95) * cam.scale;
      TruckScenePainter.glow(
        canvas,
        cam.project(pos),
        rad,
        rad * 0.5,
        const Color(0xFFB9AC8E).withValues(alpha: 0.22 * (1 - ph) * flow),
      );
    }
  }

  // ── Cab ───────────────────────────────────────────────────────────────────

  void _cabBody() {
    final near = _prism(_cab, -1.2, 1.2, _b, (n, path, r) {
      final windshield = n.x > 0.8 && n.y > 0.35;
      if (windshield) return _glass(r);
      if (n.z > 0.5) {
        return Paint()
          ..shader = ui.Gradient.linear(
            r.topCenter,
            r.bottomCenter,
            const [
              Color(0xFF4D8DFF),
              BrandColors.electric,
              BrandColors.royal,
              Color(0xFF002B8A),
            ],
            const [0, 0.25, 0.7, 1],
          );
      }
      return _metal(BrandColors.electric, n, r, sheen: 0.35);
    });

    canvas.save();
    canvas.clipPath(near);
    // Front wheel arch.
    final fx = _wheels.last;
    canvas.drawPath(
      cam.polygon([
        for (var k = 0; k <= 16; k++)
          _b(
            fx + math.cos(k / 16 * math.pi) * _r * 1.22,
            _r + math.sin(k / 16 * math.pi) * _r * 1.22,
            1.201,
          ),
      ]),
      Paint()..color = const Color(0xFF0B0F17),
    );
    // Side window with reflection.
    final win = cam.polygon([
      _b(2.3, 2.1, 1.202),
      _b(3.85, 2.1, 1.202),
      _b(3.5, 2.88, 1.202),
      _b(2.3, 2.88, 1.202),
    ]);
    canvas.drawPath(win, _glass(win.getBounds()));
    canvas.save();
    canvas.clipPath(win);
    canvas.drawPath(
      cam.polygon([
        _b(2.9, 2.95, 1.203),
        _b(3.15, 2.95, 1.203),
        _b(2.75, 2.0, 1.203),
        _b(2.5, 2.0, 1.203),
      ]),
      Paint()..color = Colors.white.withValues(alpha: 0.28),
    );
    canvas.restore();
    // Door seam + handle.
    final seam = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..strokeWidth = 1.2;
    canvas.drawLine(
      cam.project(_b(2.2, 1.0, 1.202)),
      cam.project(_b(2.2, 2.95, 1.202)),
      seam,
    );
    canvas.drawLine(
      cam.project(_b(3.95, 1.0, 1.202)),
      cam.project(_b(3.95, 2.05, 1.202)),
      seam,
    );
    canvas.drawLine(
      cam.project(_b(2.45, 1.85, 1.204)),
      cam.project(_b(2.75, 1.85, 1.204)),
      Paint()
        ..color = const Color(0xFFDCE3EE)
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
    // Door lettering.
    _withPlane(_b, 2.4, 1.6, 1.204, () {
      _Text.door.paint(canvas, Offset.zero);
    });
    canvas.restore();

    // Grille + headlights on the front face.
    final grille = cam.polygon([
      _b(4.345, 0.95, -0.6),
      _b(4.345, 0.95, 0.6),
      _b(4.37, 1.45, 0.6),
      _b(4.37, 1.45, -0.6),
    ]);
    canvas.drawPath(grille, Paint()..color = const Color(0xFF0A0E16));
    final bar = Paint()
      ..color = const Color(0xFFB8C2D2)
      ..strokeWidth = 1.2;
    for (var y = 1.02; y < 1.45; y += 0.1) {
      final x = 4.345 + (y - 0.95) / 0.5 * 0.025 + 0.002;
      canvas.drawLine(
        cam.project(_b(x, y, -0.58)),
        cam.project(_b(x, y, 0.58)),
        bar,
      );
    }
    final glow =
        (0.75 + 0.25 * drive.speed + 0.06 * math.sin(drive.time * 4)) *
        (1 + 1.2 * drive.pingFlash);
    for (final z in const [-0.88, 0.88]) {
      final c = cam.project(_b(4.37, 1.3, z));
      final r = 0.16 * cam.scale * cam.perspective(_b(4.37, 1.3, z));
      TruckScenePainter.glow(
        canvas,
        c,
        r * 3.2,
        r * 1.4,
        const Color(0xFFFFF3C4)
            .withValues(alpha: (0.45 * glow).clamp(0.0, 1.0)),
        blendMode: BlendMode.plus,
      );
      canvas.drawOval(
        Rect.fromCenter(center: c, width: r * 1.2, height: r * 1.7),
        Paint()..color = Colors.white,
      );
    }
    // Amber marker light.
    final amber = cam.project(_b(4.33, 0.9, 1.15));
    canvas.drawCircle(
      amber,
      0.06 * cam.scale,
      Paint()..color = const Color(0xFFFFB020),
    );
  }

  Paint _glass(Rect r) => Paint()
    ..shader = ui.Gradient.linear(
      r.topLeft,
      r.bottomRight,
      const [
        Color(0xFFBFE0FF),
        Color(0xFF3D6FB8),
        Color(0xFF0A1730),
        Color(0xFF203A66),
      ],
      const [0, 0.32, 0.7, 1],
    );

  // ── Extras: roof beacon, mirror, exhaust, fuel tank ──────────────────────

  void _extras() {
    // Roof LED dispatch beacon.
    final on = math.max(
      drive.pingFlash,
      drive.isMoving
          ? (math.sin(drive.time * 10) > 0 ? 1.0 : 0.35)
          : 0.5 + 0.2 * math.sin(drive.time * 2.5),
    );
    _prism(
      [
        const Offset(2.55, 3.05),
        const Offset(3.35, 3.05),
        const Offset(3.3, 3.2),
        const Offset(2.6, 3.2),
      ],
      -0.75,
      0.75,
      _b,
      (n, path, r) => Paint()
        ..color = Color.lerp(
          const Color(0xFF1F3B12),
          BrandColors.lime,
          on.clamp(0.0, 1.0),
        )!,
    );
    final bc = cam.project(_b(2.95, 3.2, 0.4));
    TruckScenePainter.glow(
      canvas,
      bc,
      0.7 * cam.scale,
      0.4 * cam.scale,
      BrandColors.lime.withValues(alpha: 0.28 * on),
      blendMode: BlendMode.plus,
    );

    // Exhaust stack (chrome).
    final ex0 = cam.project(_b(1.96, 1.0, 1.05));
    final ex1 = cam.project(_b(1.96, 3.26, 1.05));
    final w = 0.11 * cam.scale;
    canvas.drawLine(
      ex0,
      ex1,
      Paint()
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
          ex0.translate(-w, 0),
          ex0.translate(w, 0),
          const [Color(0xFF7D8796), Colors.white, Color(0xFF5B6475)],
          const [0, 0.45, 1],
          TileMode.mirror,
        ),
    );

    // Side mirror.
    _prism(
      [
        const Offset(3.92, 2.0),
        const Offset(4.02, 2.0),
        const Offset(4.02, 2.6),
        const Offset(3.92, 2.6),
      ],
      1.2,
      1.48,
      _b,
      (n, path, r) => _flat(const Color(0xFF1B2232), n),
    );

    // Fuel tank (chrome).
    _prism(
      [
        const Offset(1.9, 0.5),
        const Offset(2.55, 0.5),
        const Offset(2.55, 0.92),
        const Offset(1.9, 0.92),
      ],
      0.95,
      1.28,
      _c,
      (n, path, r) => _metal(const Color(0xFFC9D1DD), n, r, sheen: 0.5),
    );
  }

  void _bumper() {
    _prism(
      [
        const Offset(4.28, 0.5),
        const Offset(4.5, 0.5),
        const Offset(4.5, 0.86),
        const Offset(4.28, 0.86),
      ],
      -1.25,
      1.25,
      _c,
      (n, path, r) => _metal(const Color(0xFF9AA4B3), n, r, sheen: 0.45),
    );
  }

  // ── Wheels ────────────────────────────────────────────────────────────────

  List<V3> _ring(double cx, double radius, double z, {int n = 30}) => [
    for (var k = 0; k < n; k++)
      V3(
        tx + cx + math.cos(k / n * math.pi * 2) * radius,
        _r + math.sin(k / n * math.pi * 2) * radius,
        z,
      ),
  ];

  void _farWheel(double x) {
    canvas.drawPath(
      cam.polygon(_ring(x, _r, -1.3)),
      Paint()..color = const Color(0xFF06080C),
    );
    canvas.drawPath(
      cam.polygon(_ring(x, _r, -0.95)),
      Paint()..color = const Color(0xFF0B0E14),
    );
  }

  void _nearWheel(double x, double angle) {
    const zIn = 0.92, zOut = 1.34;

    // Contact shadow.
    canvas.drawOval(
      Rect.fromCenter(
        center: cam.project(V3(tx + x, 0, (zIn + zOut) / 2)),
        width: _r * 2.4 * cam.scale,
        height: _r * 0.5 * cam.scale,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.6)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.1 * cam.scale),
    );

    // Tyre body: stacked rings fake the cylinder.
    for (var i = 0; i <= 6; i++) {
      final z = zIn + (zOut - zIn) * i / 6;
      canvas.drawPath(
        cam.polygon(_ring(x, _r, z)),
        Paint()
          ..color = Color.lerp(
            const Color(0xFF07090D),
            const Color(0xFF1B1F27),
            i / 6,
          )!,
      );
    }
    // Tread blocks across the tyre width, rotating with the wheel.
    final tread = Paint()
      ..color = const Color(0xFF3A404C)
      ..strokeWidth = 1.6;
    for (var k = 0; k < 22; k++) {
      final a = angle + k / 22 * math.pi * 2;
      final ca = math.cos(a), sa = math.sin(a);
      if (sa < -0.2 && ca.abs() < 0.6) continue; // hidden by the ground
      final p0 = V3(tx + x + ca * _r, _r + sa * _r, zIn + 0.03);
      final p1 = V3(tx + x + ca * _r, _r + sa * _r, zOut - 0.02);
      canvas.drawLine(cam.project(p0), cam.project(p1), tread);
    }
    // Outer sidewall.
    final side = cam.polygon(_ring(x, _r, zOut));
    canvas.drawPath(
      side,
      Paint()
        ..shader = ui.Gradient.radial(
          cam.project(V3(tx + x, _r, zOut)),
          _r * cam.scale,
          const [Color(0xFF2A2F39), Color(0xFF14171D), Color(0xFF22262E)],
          const [0.55, 0.85, 1],
        ),
    );
    // Sidewall tread notches spinning at the rim of the tyre.
    final notch = Paint()
      ..color = const Color(0xFF454C59)
      ..strokeWidth = 1.4;
    for (var k = 0; k < 22; k++) {
      final a = angle + k / 22 * math.pi * 2;
      final d = V3(math.cos(a), math.sin(a), 0);
      canvas.drawLine(
        cam.project(V3(tx + x, _r, zOut + 0.001) + d * (_r * 0.86)),
        cam.project(V3(tx + x, _r, zOut + 0.001) + d * (_r * 0.98)),
        notch,
      );
    }

    // Rim.
    final hub = V3(tx + x, _r, zOut + 0.01);
    final rim = cam.polygon(_ring(x, _r * 0.58, zOut + 0.005));
    final rb = rim.getBounds();
    canvas.drawPath(
      rim,
      Paint()
        ..shader = ui.Gradient.linear(
          rb.topLeft,
          rb.bottomRight,
          const [Color(0xFFF2F5FA), Color(0xFFA6B0BF), Color(0xFF6B7585)],
          const [0, 0.5, 1],
        ),
    );
    canvas.drawPath(
      cam.polygon(_ring(x, _r * 0.44, zOut + 0.008)),
      Paint()..color = const Color(0xFF8A95A6),
    );
    // Spoke windows + lug nuts rotate with the wheel.
    for (var k = 0; k < 6; k++) {
      final a = angle + k / 6 * math.pi * 2;
      final d = V3(math.cos(a), math.sin(a), 0);
      final slot = cam.project(hub + d * (_r * 0.34));
      canvas.drawCircle(
        slot,
        0.07 * cam.scale,
        Paint()..color = const Color(0xFF2B313C),
      );
      final nut = cam.project(hub + d * (_r * 0.2));
      canvas.drawCircle(
        nut,
        0.035 * cam.scale,
        Paint()..color = const Color(0xFFE6EAF0),
      );
    }
    canvas.drawCircle(
      cam.project(hub),
      0.06 * cam.scale,
      Paint()..color = BrandColors.lime,
    );
  }
}

/// Cached text layouts for the truck livery (drawn at 100 units / metre).
abstract final class _Text {
  static TextPainter _tp(String s, TextStyle style) => TextPainter(
    text: TextSpan(text: s, style: style),
    textDirection: TextDirection.ltr,
  )..layout();

  static final express = _tp(
    'EXPRESS',
    const TextStyle(
      fontSize: 62,
      fontWeight: FontWeight.w900,
      letterSpacing: -2,
      color: Color(0xFF0B2A0C),
    ),
  );
  static final wasteSolutions = _tp(
    'WASTE SOLUTIONS, INC.',
    const TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w800,
      letterSpacing: 2,
      color: BrandColors.royal,
    ),
  );
  static final tagline = _tp(
    'WE TRANSPORT SOLUTIONS',
    const TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w800,
      letterSpacing: 6,
      color: Colors.white,
    ),
  );
  static final door = _tp(
    'E-HAUL FLEET',
    const TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w800,
      letterSpacing: 2,
      color: Colors.white,
    ),
  );
}
