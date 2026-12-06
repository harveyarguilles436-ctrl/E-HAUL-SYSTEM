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

  factory TruckSceneLayout.of(Size size, TruckDriveController d) {
    final e = Curves.easeInOutCubic.transform(d.progress);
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
    for (final x in [rearX - 0.2, frontX + 0.1]) {
      for (final y in [0.0, 3.8]) {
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
  double shift(double p) => -sceneryTravel * p;

  /// Ground distance covered at [p] — drives wheel rotation.
  double distance(double p) => sceneryTravel * p;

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

    _ground(canvas, size, cam, shift);
    _road(canvas, size, cam, shift);
    _routeTrail(canvas, size, cam, layout, p, shift);
    _beacons(canvas, cam, layout, p, shift);
    _shadow(canvas, cam);
    _ping(canvas, cam);
    _speedStreaks(canvas, cam);
    _headlightBeams(canvas, cam);
    _Truck(this, canvas, cam, layout, 0, p).paint();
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
    final startX = math.max(-h, layout.stageX(0) + shift - 6);
    final endX = math.min(h, layout.stageX(3) + shift);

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

  void _beacons(
    Canvas canvas,
    Camera3D cam,
    TruckSceneLayout layout,
    double p,
    double shift,
  ) {
    const z = -3.5;
    for (var i = 0; i < 4; i++) {
      final x = layout.stageX(i) + shift;
      if (x.abs() > TruckSceneLayout.roadHalf - 1) continue;
      final reached = p >= i / 3 - 0.004;
      final next = !reached && p >= (i - 1) / 3;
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
      canvas.drawCircle(
        top,
        orb * (2.6 + pulse),
        Paint()
          ..color = color.withValues(alpha: reached ? 0.35 : 0.2)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, orb),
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
    final s = drive.speed;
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

  static Color shade(Color c, double f) => f >= 1
      ? Color.lerp(c, Colors.white, (f - 1).clamp(0.0, 1.0))!
      : Color.lerp(Colors.black, c, f.clamp(0.0, 1.0))!;

  static double lambert(V3 n) => 0.62 + 0.5 * math.max(0, n.dot(_light));

  @override
  bool shouldRepaint(covariant TruckScenePainter old) => old.logo != logo;
}

/// One frame of the truck model. Coordinates are in truck space (x forward,
/// y up, z towards the viewer); [_b] applies suspension to body parts.
class _Truck {
  _Truck(this.owner, this.canvas, this.cam, this.layout, this.tx, this.p);

  final TruckScenePainter owner;
  final Canvas canvas;
  final Camera3D cam;
  final TruckSceneLayout layout;
  final double tx;
  final double p;

  TruckDriveController get drive => owner.drive;

  static const _cargo = [
    Offset(-4.35, 0.85),
    Offset(1.9, 0.85),
    Offset(1.9, 3.25),
    Offset(-3.95, 3.25),
    Offset(-4.35, 2.85),
  ];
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

  /// Body point (suspension + pitch applied).
  V3 _b(double x, double y, double z) =>
      V3(tx + x, y + drive.bounce + drive.pitch * x, z);

  /// Chassis point (half suspension).
  V3 _c(double x, double y, double z) => V3(tx + x, y + drive.bounce * 0.4, z);

  void paint() {
    final angle = -layout.distance(p) / _r;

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
    _cargoBody();
    _cabBody();
    _extras();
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
  Path _prism(
    List<Offset> profile,
    double z0,
    double z1,
    V3 Function(double x, double y, double z) map,
    Paint Function(V3 normal, Path path, Rect bounds) paintFor,
  ) {
    final faces = <(double, V3, Path)>[];
    for (var i = 0; i < profile.length; i++) {
      final a = profile[i];
      final b = profile[(i + 1) % profile.length];
      final n = V3(b.dy - a.dy, -(b.dx - a.dx), 0).normalized();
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

  // ── Cargo body ────────────────────────────────────────────────────────────

  void _cargoBody() {
    final near = _prism(_cargo, -1.25, 1.25, _b, (n, path, r) {
      if (n.z > 0.5) {
        return Paint()
          ..shader = ui.Gradient.linear(
            r.topCenter,
            r.bottomCenter,
            const [
              Color(0xFFB4F27A),
              BrandColors.lime,
              Color(0xFF4FAE24),
              BrandColors.leaf,
            ],
            const [0, 0.3, 0.75, 1],
          );
      }
      return _metal(
        n.y > 0.5 ? const Color(0xFF9BE15A) : BrandColors.leaf,
        n,
        r,
      );
    });

    canvas.save();
    canvas.clipPath(near);

    // Wheel arches.
    for (final x in _wheels.take(2)) {
      canvas.drawPath(
        cam.polygon([
          for (var k = 0; k <= 16; k++)
            _b(
              x + math.cos(k / 16 * math.pi) * _r * 1.22,
              _r + math.sin(k / 16 * math.pi) * _r * 1.22,
              1.251,
            ),
        ]),
        Paint()..color = const Color(0xFF0B0F17),
      );
    }

    // Royal-blue stripe + white pinstripe.
    canvas.drawPath(
      cam.polygon([
        _b(-4.4, 1.25, 1.252),
        _b(1.95, 1.25, 1.252),
        _b(1.95, 1.62, 1.252),
        _b(-4.4, 1.62, 1.252),
      ]),
      Paint()
        ..shader = ui.Gradient.linear(
          cam.project(_b(0, 1.62, 1.25)),
          cam.project(_b(0, 1.25, 1.25)),
          [BrandColors.electric, BrandColors.royal],
        ),
    );
    canvas.drawPath(
      cam.polygon([
        _b(-4.4, 1.66, 1.252),
        _b(1.95, 1.66, 1.252),
        _b(1.95, 1.7, 1.252),
        _b(-4.4, 1.7, 1.252),
      ]),
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );

    // Panel ribs.
    final rib = Paint()
      ..color = Colors.black.withValues(alpha: 0.12)
      ..strokeWidth = 1.2;
    for (var x = 0.75; x < 1.85; x += 0.36) {
      canvas.drawLine(
        cam.project(_b(x, 1.85, 1.252)),
        cam.project(_b(x, 3.1, 1.252)),
        rib,
      );
    }

    // Specular sweep.
    canvas.drawPath(
      cam.polygon([
        _b(-1.2, 3.3, 1.253),
        _b(-0.4, 3.3, 1.253),
        _b(-2.0, 0.8, 1.253),
        _b(-2.8, 0.8, 1.253),
      ]),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.1)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.2 * cam.scale),
    );

    // Decals: embossed emblem badge + lettering (drawn on the side plane).
    _withPlane(_b, -3.95, 3.05, 1.254, () {
      paintLogoEmblem(
        canvas,
        const Rect.fromLTWH(18, 6, 130, 130),
        image: owner.logo,
      );
      _Text.express.paint(canvas, const Offset(160, 22));
      _Text.wasteSolutions.paint(canvas, const Offset(164, 90));
      _Text.tagline.paint(canvas, const Offset(36, 146));
    });

    // Tail light.
    final tail = cam.polygon([
      _b(-4.34, 0.98, 1.255),
      _b(-4.12, 0.98, 1.255),
      _b(-4.12, 1.18, 1.255),
      _b(-4.34, 1.18, 1.255),
    ]);
    canvas.drawPath(tail, Paint()..color = const Color(0xFFFF3B3B));
    canvas.restore();
    final tl = cam.project(_b(-4.25, 1.08, 1.26));
    canvas.drawCircle(
      tl,
      0.35 * cam.scale,
      Paint()
        ..blendMode = BlendMode.plus
        ..color = const Color(0xFFFF2A2A).withValues(alpha: 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.25 * cam.scale),
    );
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
      canvas.drawCircle(
        c,
        r * 3.2,
        Paint()
          ..blendMode = BlendMode.plus
          ..color = const Color(0xFFFFF3C4)
              .withValues(alpha: (0.45 * glow).clamp(0.0, 1.0))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 1.4),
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
    canvas.drawCircle(
      bc,
      0.7 * cam.scale,
      Paint()
        ..blendMode = BlendMode.plus
        ..color = BrandColors.lime.withValues(alpha: 0.28 * on)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.4 * cam.scale),
    );

    // Exhaust stack (chrome).
    final ex0 = cam.project(_b(1.96, 1.0, 1.05));
    final ex1 = cam.project(_b(1.96, 3.75, 1.05));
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
