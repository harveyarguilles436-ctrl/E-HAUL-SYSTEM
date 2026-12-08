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
  TruckSceneLayout._(
    this.size,
    this.camera,
    this.zoom, {
    this.turn = 0,
    this.site = 0,
    Camera3D? roadCamera,
    Camera3D? siteCamera,
  }) : roadCamera = roadCamera ?? camera,
       siteCamera = siteCamera ?? camera;

  static const double rearX = -4.35;
  static const double frontX = 4.5;
  static const double wheelRadius = 0.58;

  /// Scenery that scrolls past the (stationary) truck over the full route.
  static const double sceneryTravel = 24;

  /// Half-length of the visible road.
  static const double roadHalf = 24;

  final Size size;

  /// Camera for the truck (and everything attached to it). While the truck
  /// turns, it alone swings round; the surroundings keep their own view.
  final Camera3D camera;

  /// Fixed view of the road world.
  final Camera3D roadCamera;

  /// Fixed view of the disposal site, laid out for the turned-round truck.
  final Camera3D siteCamera;

  /// 0 = small/far, 1 = full-size (fitted to the screen).
  final double zoom;

  /// 0 = on the road, 1 = turned round to face the other way at the
  /// disposal site.
  final double turn;

  /// 0 = road surroundings, 1 = disposal-site surroundings.
  final double site;

  // ── Route choreography ────────────────────────────────────────────────────
  //
  // Scroll progress p (0 → 1) is split into four acts:
  //   0.00–0.24  drive from the depot to the pickup point
  //   0.24–0.46  parked: waste is loaded into the dump bed
  //   0.46–0.65  haul along the road, braking into the turn
  //   0.53–0.77  turn off the road: the camera swings round to the truck's
  //              other side while the road gives way to the disposal site
  //   0.65–0.76  reverse up to the tipping bunker
  //   0.81–1.00  parked: the bed tips and the load slides into the pit
  // The haul brakes straight into the reverse at the middle of the turn
  // (speed passes through zero without a pause), so the ground keeps
  // flowing the same way on screen and the move never stalls.
  // In loop mode the next run starts by turning back out onto the road.

  static const double _driveA = 0.24, _loadEnd = 0.46, _driveC = 0.65;
  static const double _turnA = 0.53, _turnB = 0.77;
  static const double _revA = _driveC, _revB = 0.76, _dumpA = 0.81;

  /// How far the truck reverses into the bunker.
  static const double reverseDist = 2.8;

  /// 0..1 progress of reversing into the bunker.
  static double reversing(double p) => smooth((p - _revA) / (_revB - _revA));

  /// 0..1 progress of the turn off the road (and, at the start of a looped
  /// run, back onto it).
  static double turnOf(double p, int lap) {
    // A long, evenly paced swing (smoothstep peaks at only 1.5x the
    // average rate) so no single scroll tick spins the truck far.
    final arrive = (p - _turnA) / (_turnB - _turnA);
    final leave = lap > 0 ? 1 - p / 0.16 : 0.0;
    return smooth(math.max(arrive, leave));
  }

  /// Road → disposal-site crossfade, centred on the middle of the turn
  /// (where the truck faces the camera head-on).
  static double siteOf(double turn) => smooth((turn - 0.2) / 0.6);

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
    } else if (p >= _revA && p < _revB) {
      r =
          d((p - _revA) / (_revB - _revA)) *
          reverseDist /
          sceneryTravel /
          (_revB - _revA);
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
      ((p - _dumpA) / (1 - _dumpA - 0.02)).clamp(0.0, 1.0);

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
    var bay = smooth((d.progress - _revA) / 0.12);
    if (d.lap > 0) {
      // A new run starts from the last pit, still zoomed in: ease the
      // camera back out over the first leg instead of cutting.
      e = _lerp(1, e, smooth(d.progress / _driveA));
      bay = math.max(bay, 1 - smooth(d.progress / 0.12));
    }
    final turn = turnOf(d.progress, d.lap);
    final site = siteOf(turn);
    final base = (_lerp(0.66, 0.34, e) + d.yawOffset).clamp(0.06, 1.15);
    // Swing from the near side, past the front, round to the far side.
    // Past the front the far side is drawn as the mirror of the near side.
    final swung = base + (math.pi - 2 * base) * turn;
    final mirror = swung > math.pi / 2;
    final yaw = mirror ? math.pi - swung : swung;
    final pitch = (_lerp(0.28, 0.14, e) + 0.05 * site + d.pitchOffset).clamp(
      0.05,
      0.5,
    );

    Rect bounds(double yaw, bool mirror) {
      final probe = Camera3D(
        scale: 1,
        origin: Offset.zero,
        yaw: yaw,
        pitch: pitch.toDouble(),
        mirror: mirror,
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
      return Rect.fromLTRB(minX, minY, maxX, maxY);
    }

    // The truck turns in place while the road and the site orbit with it,
    // so the whole world swings round as one. Sized from the un-turned view so the
    // truck keeps its size, and centred between the road framing and the
    // (mirrored) site framing.
    final sized = bounds(base.toDouble(), false);
    final portrait = size.height > size.width * 1.2;
    final fit = math.min(
      size.width * (portrait ? 0.94 : 0.88) / sized.width,
      size.height * (portrait ? 0.42 : 0.6) / sized.height,
    );
    final scale = fit * _lerp(portrait ? 0.62 : 0.42, 1.0, e);
    final ground = _lerp(portrait ? 0.66 : 0.7, portrait ? 0.74 : 0.86, e);
    Offset originFor(Rect b) => Offset(
      size.width / 2 - b.center.dx * scale,
      size.height * ground - b.bottom * scale,
    );
    final origin = turn == 0
        ? originFor(sized)
        : Offset.lerp(
            originFor(sized),
            originFor(bounds(base.toDouble(), true)),
            turn,
          )!;
    Camera3D view(double yaw, bool mirror) => Camera3D(
      scale: scale,
      origin: origin,
      yaw: yaw,
      pitch: pitch.toDouble(),
      mirror: mirror,
    );
    return TruckSceneLayout._(
      size,
      view(yaw.toDouble(), mirror),
      e,
      turn: turn,
      site: site,
      // The road and the site turn with the truck: the road is seen at the
      // truck's own swing, and the site (laid out for the far-side view) as
      // its reflection, which lands exactly on that view at the end.
      roadCamera: view(swung.toDouble(), false),
      siteCamera: Camera3D(
        scale: scale,
        origin: origin,
        yaw: swung.toDouble(),
        pitch: pitch.toDouble(),
        flipZ: true,
      ),
    );
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  /// Truck x in world space (the truck stays put; the world moves).
  double truckX(double p) => 0;

  /// Scenery offset at [p] (road marks and beacons slide past; they keep
  /// sliding with the reverse while the road fades out).
  double shift(double p) => -distance(p);

  /// Ground distance covered at [p] — drives wheel rotation (backwards
  /// while reversing into the bunker).
  double distance(double p) =>
      sceneryTravel * route(p) - reverseDist * reversing(p);

  /// Distance covered by one full run, for wheel rotation across laps.
  static const double lapDistance = sceneryTravel - reverseDist;

  /// X offset of the disposal site relative to its final parked position:
  /// it slides in as the truck reverses, and away as a looped run drives off.
  double siteOffset(double p) =>
      p > 0.5 ? -reverseDist * (1 - reversing(p)) : shift(p);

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

    final site = layout.site;
    final full = Offset.zero & size;

    // Fades a group of scenery in or out as one layer (only mid-crossfade).
    void faded(double alpha, void Function() draw) {
      if (alpha <= 0.001) return;
      if (alpha >= 0.999) return draw();
      canvas.saveLayer(
        full,
        Paint()..color = Colors.white.withValues(alpha: alpha),
      );
      draw();
      canvas.restore();
    }

    // Runs whose stops can be on screen: the previous one, this one, and
    // the next one in loop mode.
    final runs = [
      for (var l = math.max(0, lap - 2); l <= lap + (drive.loop ? 1 : 0); l++)
        l,
    ];
    final route = TruckSceneLayout.route(p);
    final truck = _Truck(this, canvas, cam, layout, 0, p);
    // Stops of other runs: finished (p = 1) behind, untouched (p = 0) ahead.
    final road = layout.roadCamera;
    _Truck stopsOf(int l) => _Truck(
      this,
      canvas,
      road,
      layout,
      0,
      l == lap ? p : (l < lap ? 1.0 : 0.0),
    );

    // The road world…
    faded(1 - site, () {
      _ground(canvas, size, road, ground);
      _road(canvas, size, road, ground);
      _routeTrail(canvas, size, road, layout, p, shift);
      for (final l in runs) {
        _beacons(
          canvas,
          road,
          layout,
          route - (l - lap),
          shift + travel * (l - lap),
          first: l == 0,
        );
      }
      for (final l in runs) {
        stopsOf(l).pickupPad(shift + travel * (l - lap));
      }
    });
    // …gives way to the disposal site as the truck turns off the road.
    // At the start of a looped run the bunker still holds the last load.
    final siteTruck = _Truck(
      this,
      canvas,
      layout.siteCamera,
      layout,
      0,
      p < 0.5 ? 1.0 : p,
    );
    faded(site, () {
      siteTruck.disposalSite(size, layout.siteOffset(p));
    });

    _shadow(canvas, cam);
    _ping(canvas, cam);
    _speedStreaks(canvas, cam);
    _headlightBeams(canvas, cam);
    truck.paint();
    faded(1 - site, () {
      for (final l in runs) {
        stopsOf(l).pickupFront(shift + travel * (l - lap));
      }
    });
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
        ..color = Colors.black.withValues(alpha: 0.28)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur * 0.8),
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
    // Trails stream behind a truck driving forward, not one reversing.
    if (TruckSceneLayout.reversing(drive.progress) > 0) return;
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
    final lamp = cam.project(const V3(f, 1.0, 0.92));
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

  /// Side profile of the cab-over cab (SHACMAN H3000 style): a near-vertical
  /// front with a tall, slightly raked windscreen and a flat roof.
  static const _cab = [
    Offset(2.15, 0.78),
    Offset(4.40, 0.78),
    Offset(4.46, 1.95),
    Offset(4.30, 3.18),
    Offset(4.12, 3.42),
    Offset(2.15, 3.42),
  ];

  /// Truck-space x of the cab's front face at height [y].
  static double _frontAt(double y) => y <= 1.95
      ? 4.40 + (y - 0.78) / 1.17 * 0.06
      : 4.46 - (y - 1.95) / 1.23 * 0.16;

  /// Point on the cab's front face (slightly proud of it).
  V3 _front(double y, double z, [double out = 0.004]) =>
      _b(_frontAt(y) + out, y, z);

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
        -(layout.distance(p) + TruckSceneLayout.lapDistance * drive.lap) / _r;

    for (final x in _wheels) {
      _farWheel(x);
    }
    for (final x in _wheels.take(2)) {
      _mudguard(x, far: true);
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
    // Far-side twins of the near-side fittings: the truck is symmetric,
    // so it looks the same however far it turns.
    _sideMirror(far: true);
    _chassisKit(far: true);
    _rearLights();
    _hydraulicRam();
    _dumpBed();
    // Rear axles go before the cab: seen head-on (mid-turn) the cab hides
    // them; from the side they never overlap it.
    for (final x in _wheels.take(2)) {
      _mudguard(x);
    }
    for (final x in _wheels.take(2)) {
      _nearWheel(x, angle);
    }
    _cabBody();
    _extras();
    _nearWheel(_wheels.last, angle);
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
    void Function() draw, {
    double? width,
  }) {
    final o = map(x, y, z);
    final m = cam.planeMatrix(
      o,
      (map(x + 1, y, z) - o),
      (map(x, y + 1, z) - o),
    );
    canvas.save();
    canvas.transform(m);
    if (cam.reflects && width != null) {
      // Seen from the other side: lettering still reads left to right.
      canvas.translate(width, 0);
      canvas.scale(-1, 1);
    }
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
    const ch = 0.34; // U-profile: the lower edge curves in under the body
    Paint inner(V3 n) => _flat(const Color(0xFF30353C), n);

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
      (n) => _flat(const Color(0xFF262A30), n),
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
      (n) => _flat(const Color(0xFF6B727C), n),
    );

    _tailgate();
    _bedLoad();

    // Curved lower edge of the U-body, turning in under the floor.
    _face(
      [
        _bed(r, fl, hz - ch),
        _bed(f, fl, hz - ch),
        _bed(f, fl + ch, hz),
        _bed(r, fl + ch, hz),
      ],
      _rotN(0, -0.7071, 0.7071),
      (n) => _flat(const Color(0xFF2E3238), n),
    );

    // Near wall (outer skin): dark metallic grey steel.
    final near = _prism(
      const [
        Offset(r, fl + ch),
        Offset(f, fl + ch),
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
                Color(0xFF7A818B),
                Color(0xFF545B64),
                Color(0xFF41474F),
                Color(0xFF2F343A),
              ],
              const [0, 0.22, 0.7, 1],
            );
        }
        return _metal(const Color(0xFF5C636D), n, rect, sheen: 0.3);
      },
      turn: (n) => _rotN(n.x, n.y, n.z),
    );

    canvas.save();
    canvas.clipPath(near);
    // Heavy top rail.
    canvas.drawPath(
      cam.polygon([
        _bed(r - 0.1, tp - 0.2, hz + 0.002),
        _bed(f + 0.1, tp - 0.2, hz + 0.002),
        _bed(f + 0.1, tp + 0.1, hz + 0.002),
        _bed(r - 0.1, tp + 0.1, hz + 0.002),
      ]),
      Paint()
        ..shader = ui.Gradient.linear(
          cam.project(_bed(0, tp, hz)),
          cam.project(_bed(0, tp - 0.2, hz)),
          const [Color(0xFF8D949E), Color(0xFF4A5058)],
        ),
    );
    // Raised side panel: highlight on its top and front edges, shadow on
    // its lower and rear edges.
    const px0 = -3.55, px1 = 0.95, py0 = fl + ch + 0.22, py1 = tp - 0.34;
    final lit = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..strokeWidth = 1.6;
    final dim = Paint()
      ..color = Colors.black.withValues(alpha: 0.32)
      ..strokeWidth = 1.8;
    V3 sp(double x, double y) => _bed(x, y, hz + 0.003);
    Offset pr(double x, double y) => cam.project(sp(x, y));
    canvas
      ..drawLine(pr(px0, py1), pr(px1, py1), lit)
      ..drawLine(pr(px1, py1), pr(px1, py0), lit)
      ..drawLine(pr(px0, py0), pr(px1, py0), dim)
      ..drawLine(pr(px0, py0), pr(px0, py1), dim);
    // Vertical stiffener posts at the rear and in front of the panel.
    for (final x in const [-4.1, 1.35]) {
      canvas.drawPath(
        cam.polygon([
          sp(x, fl + ch),
          sp(x + 0.16, fl + ch),
          sp(x + 0.16, tp - 0.2),
          sp(x, tp - 0.2),
        ]),
        Paint()
          ..shader = ui.Gradient.linear(
            pr(x, fl + 1),
            pr(x + 0.16, fl + 1),
            const [Color(0xFF6E757F), Color(0xFF363B42)],
          ),
      );
    }
    // Access ladder at the front of the body.
    final rung = Paint()
      ..color = const Color(0xFF9AA2AD)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final x in const [0.98, 1.28]) {
      canvas.drawLine(pr(x, fl + ch + 0.05), pr(x, tp - 0.24), rung);
    }
    for (var y = fl + ch + 0.2; y < tp - 0.25; y += 0.26) {
      canvas.drawLine(pr(0.98, y), pr(1.28, y), rung);
    }
    // Red / white reflective tape along the bottom of the body.
    for (var x = r; x < f; x += 0.3) {
      final red = ((x - r) / 0.3).round().isEven;
      canvas.drawPath(
        cam.polygon([
          sp(x, fl + ch + 0.06),
          sp(math.min(f, x + 0.3), fl + ch + 0.06),
          sp(math.min(f, x + 0.3), fl + ch + 0.15),
          sp(x, fl + ch + 0.15),
        ]),
        Paint()
          ..color = red ? const Color(0xFFD7262E) : const Color(0xFFF2F2F2),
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
        ..color = Colors.white.withValues(alpha: 0.07)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.2 * cam.scale),
    );
    // Company decal on the raised panel.
    _withPlane(_bed, -3.3, py1 - 0.08, hz + 0.004, () {
      canvas.scale(0.6);
      paintLogoEmblem(
        canvas,
        const Rect.fromLTWH(18, 6, 130, 130),
        image: owner.logo,
      );
      _Text.express.paint(canvas, const Offset(160, 22));
      _Text.wasteSolutions.paint(canvas, const Offset(164, 90));
      _Text.tagline.paint(canvas, const Offset(36, 146));
    }, width: _Text.bedDecalWidth * 0.6 / 0.74);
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
      (n) => _flat(const Color(0xFF8E959F), n),
    );
    _face(
      [
        _bed(f, fl, -hz),
        _bed(f, fl, hz),
        _bed(f, _headTop, hz),
        _bed(f, _headTop, -hz),
      ],
      _rotN(1, 0, 0),
      (n) => _flat(const Color(0xFF3E444C), n),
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
      (n, path, rect) => _metal(const Color(0xFF5E656F), n, rect, sheen: 0.35),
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
      _flat(inside ? const Color(0xFF30353C) : const Color(0xFF4A5058), n),
    );
    canvas.drawLine(
      cam.project(_bed(r, tp, hz)),
      cam.project(_bed(bx, by, hz)),
      Paint()
        ..color = const Color(0xFF8D949E)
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
    // The mirrored (far-side) view reflects z; reflect the random layout
    // too so the load looks the same from both sides of the turn.
    final flip = cam.reflects;
    int side(int j) => flip ? nz - j : j;
    V3 pt(int i, int j) {
      final w = j / nz * 2 - 1;
      final edge = i == 0 || i == nx || j == 0 || j == nz;
      final y =
          h[i] * (0.86 + 0.14 * (1 - w * w)) +
          (edge ? 0 : _lump(i, side(j)) * 0.22 * math.min(1.0, h[i] * 2));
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
        final base = _grime(i * 31 + (flip ? nz - 1 - j : j) * 7);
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
      final z = (_hash(k * 5 + 2) - 0.5) * 1.7 * (flip ? -1 : 1);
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

  void _mudguard(double x, {bool far = false}) {
    _prism(
      [
        Offset(x - 0.78, 1.18),
        Offset(x + 0.78, 1.18),
        Offset(x + 0.78, 1.24),
        Offset(x - 0.78, 1.24),
      ],
      far ? -1.38 : 0.9,
      far ? -0.9 : 1.38,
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
  /// Waste sprites are recorded once (at size 100, unrotated) and replayed
  /// with one draw call: far cheaper than re-issuing every shape per frame.
  static final _sprites = <int, ui.Picture>{};

  void _sprite(
    int key,
    Offset c,
    double s,
    double spin,
    void Function(_Truck t) draw,
  ) {
    final pic = _sprites[key] ??= () {
      final rec = ui.PictureRecorder();
      draw(_Truck(owner, Canvas(rec), cam, layout, tx, p));
      return rec.endRecording();
    }();
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(spin)
      ..scale(s / 100)
      ..drawPicture(pic)
      ..restore();
  }

  void _debris(Offset c, double s, int k, double spin) =>
      _sprite(k, c, s, spin, (t) => t._debrisShape(Offset.zero, 100, k, 0));

  void _drum(Offset c, double s, double spin) =>
      _sprite(-1, c, s, spin, (t) => t._drumShape(Offset.zero, 100, 0));

  void _debrisShape(Offset c, double s, int k, double spin) {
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
  void _drumShape(Offset c, double s, double spin) {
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

  /// The whole disposal site around the truck: compacted dirt yard, tyre
  /// tracks, landfill cells behind a perimeter fence with gulls wheeling
  /// over them, a floodlight mast and the tipping bunker. [off] slides it
  /// along as the truck reverses in (or drives away on a looped run).
  void disposalSite(Size size, double off) {
    final bx = TruckSceneLayout.rearX - 1.35 + off;
    const h = TruckSceneLayout.roadHalf;

    // Dirt yard: warm compacted soil fading into the page at the sides.
    // In perspective its near edge would run at a slant across the stage,
    // so the soil carries on down to the bottom of the stage, where it
    // fades out along a level line.
    final sz = layout.size;
    final nearL = cam.project(const V3(-h, 0.002, 8));
    final nearR = cam.project(const V3(h, 0.002, 8));
    final yard = Path.combine(
      PathOperation.union,
      cam.polygon([
        V3(-h, 0.002, -16),
        V3(h, 0.002, -16),
        V3(h, 0.002, 8),
        V3(-h, 0.002, 8),
      ]),
      Path()..addRect(
        Rect.fromLTRB(
          -sz.width,
          math.min(math.min(nearL.dy, nearR.dy), sz.height),
          sz.width * 2,
          sz.height + 2,
        ),
      ),
    );
    final bottom = Offset.zero & sz;
    canvas.saveLayer(bottom, Paint());
    canvas.drawPath(
      yard,
      Paint()
        ..shader = TruckScenePainter._fade(sz, const Color(0xFF9C8E76), 0.96),
    );
    final edge = math.min(90.0, sz.height * 0.12);
    canvas.drawRect(
      Rect.fromLTRB(0, sz.height - edge, sz.width, sz.height + 2),
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          Offset(0, sz.height - edge),
          Offset(0, sz.height),
          [Colors.white, Colors.white.withValues(alpha: 0)],
        ),
    );
    canvas.restore();
    // Darker, damp ground towards the landfill.
    canvas.drawPath(
      cam.polygon([
        V3(-h, 0.003, -16),
        V3(h, 0.003, -16),
        V3(h, 0.003, -5),
        V3(-h, 0.003, -5),
      ]),
      Paint()
        ..shader = TruckScenePainter._fade(
          layout.size,
          const Color(0xFF6E624F),
          0.55,
        ),
    );
    // Gravel and clods scattered over the yard (they slide with the ground).
    final dark = Path(), light = Path();
    for (var k = 0; k < 90; k++) {
      final x = ((_hash(k + 600) * 2 * h + off) % (2 * h)) - h;
      final z = -14 + _hash(k + 601) * 21;
      final pos = V3(x, 0.004, z);
      final c = cam.project(pos);
      final r =
          (0.05 + 0.1 * _hash(k + 602)) * cam.scale * cam.perspective(pos);
      (k.isEven ? dark : light).addOval(
        Rect.fromCenter(center: c, width: r * 2.2, height: r * 0.9),
      );
    }
    canvas.drawPath(
      dark,
      Paint()..color = const Color(0xFF5E5242).withValues(alpha: 0.5),
    );
    canvas.drawPath(
      light,
      Paint()..color = const Color(0xFFC2B59B).withValues(alpha: 0.5),
    );
    // Tyre tracks running from the bunker out to the haul road.
    for (final z in const [-0.95, 0.95]) {
      final x0 = bx + _pitHx + 0.3;
      canvas.drawPath(
        cam.polygon([
          V3(x0, 0.005, z - 0.3),
          V3(h, 0.005, z - 0.3),
          V3(h, 0.005, z + 0.3),
          V3(x0, 0.005, z + 0.3),
        ]),
        Paint()
          ..shader = TruckScenePainter._fade(
            layout.size,
            const Color(0xFF5A4E3E),
            0.4,
          ),
      );
      // Tread marks.
      final tread = Paint()
        ..color = const Color(0xFF3F362B).withValues(alpha: 0.35)
        ..strokeWidth = 1.2;
      final marks = Path();
      for (var x = x0 + ((off % 0.5) + 0.5) % 0.5; x < h; x += 0.5) {
        final a = cam.project(V3(x, 0.006, z - 0.28));
        final b = cam.project(V3(x + 0.18, 0.006, z + 0.28));
        marks
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy);
      }
      canvas.drawPath(marks, tread..style = PaintingStyle.stroke);
    }
    // Landfill cells beyond the fence, far ones first.
    final cells = <(V3, double, double, double, int)>[
      (V3(bx - 14, 0, -12.5), 5.0, 2.6, 2.4, 1),
      (V3(bx + 15, 0, -12), 4.2, 2.4, 2.1, 2),
      (V3(bx + 4, 0, -11.5), 6.0, 3.0, 3.2, 3),
      (V3(bx - 5, 0, -9.5), 4.0, 2.2, 1.9, 4),
      (V3(bx + 11, 0, -8.8), 2.8, 1.6, 1.2, 5),
    ]..sort((u, v) => cam.depth(u.$1).compareTo(cam.depth(v.$1)));
    for (final (c, rx, rz, height, seed) in cells) {
      if ((c.x).abs() > h + rx) continue;
      _heap(c, rx, rz, height, seed);
    }
    _gulls(bx);
    _fence(off);
    _floodlight(V3(bx - _pitHx - 1.6, 0, -3.4));

    disposalBay(bx);
  }

  /// Low-poly mound of refuse with litter on its surface.
  void _heap(V3 c, double rx, double rz, double height, int seed) {
    const rings = 4, segs = 12;
    V3 pt(int i, int j) {
      final rho = i / rings;
      final a = j / segs * math.pi * 2;
      final jj = j % segs;
      final bump = 1 + 0.14 * math.sin(a * 3 + seed) + 0.08 * _lump(seed, jj);
      final lump = i == 0 || i == rings ? 0.0 : _lump(i + seed * 5, jj) * 0.3;
      return V3(
        c.x + math.cos(a) * rho * rx * bump,
        height * math.pow(1 - rho * rho, 1.2).toDouble() + lump,
        c.z + math.sin(a) * rho * rz * bump,
      );
    }

    final quads = <(List<V3>, Color)>[];
    for (var i = 0; i < rings; i++) {
      for (var j = 0; j < segs; j++) {
        // Weathered cover soil on top, raw refuse on the flanks (a few
        // tones per heap so facets batch into a handful of draws).
        final raw = _grime(seed * 97 + (i * 19 + j * 3) % 5);
        final base = i == 0
            ? Color.lerp(raw, const Color(0xFF8A7C63), 0.55)!
            : raw;
        quads.add((
          [pt(i, j), pt(i + 1, j), pt(i + 1, j + 1), pt(i, j + 1)],
          Color.lerp(base, const Color(0xFFB9C2CC), 0.18)!,
        ));
      }
    }
    _drawMesh(quads, 0.06);
    final specks = <(Offset, double, int)>[];
    for (var k = 0; k < 6; k++) {
      final rho = math.sqrt(_hash(seed * 31 + k)) * 0.8;
      final a = _hash(seed * 31 + k + 7) * math.pi * 2;
      final pos = V3(
        c.x + math.cos(a) * rho * rx,
        height * math.pow(1 - rho * rho, 1.2).toDouble() * 0.9 - 0.08,
        c.z + math.sin(a) * rho * rz,
      );
      specks.add((
        cam.project(pos),
        cam.scale * cam.perspective(pos) * 0.6,
        seed * 7 + k,
      ));
    }
    _specks(specks);
  }

  /// Heightfield quads drawn in a few batched draws: facets turned away
  /// are skipped (a mound's visible facets don't overlap), the rest are
  /// grouped by their lit colour.
  void _drawMesh(List<(List<V3>, Color)> quads, double lift) {
    final bins = <int, Path>{};
    for (final (q, base) in quads) {
      final n = _upNormal(q[0], q[1], q[2], q[3]);
      if (!cam.faces(n)) continue;
      final l = (TruckScenePainter.lambert(n) * 24).round() / 24;
      final key = TruckScenePainter.shade(base, l + lift).toARGB32();
      var pts = [for (final v in q) cam.project(v)];
      var area = 0.0;
      for (var i = 0; i < 4; i++) {
        final u = pts[i], v = pts[(i + 1) % 4];
        area += u.dx * v.dy - v.dx * u.dy;
      }
      if (area < 0) pts = pts.reversed.toList();
      (bins[key] ??= Path()).addPolygon(pts, true);
    }
    bins.forEach((c, path) => canvas.drawPath(path, Paint()..color = Color(c)));
  }

  static const _speckColors = [
    Color(0xFF1E2622),
    Color(0xFFB08A5A),
    Color(0xFF2F5E2A),
    Color(0xFFE8E4DA),
    Color(0xFF34477A),
    Color(0xFF15171B),
  ];

  /// Distant litter: bags, boxes and scraps as simple shapes, batched by
  /// colour (too small to need the full sprites).
  void _specks(List<(Offset, double, int)> items) {
    final bins = <int, Path>{};
    for (final (c, s, k) in items) {
      final color = _speckColors[k % _speckColors.length];
      final r = s * (0.11 + 0.06 * _hash(k + 77));
      final path = bins[color.toARGB32()] ??= Path();
      if (color == _speckColors[1]) {
        path.addRect(
          Rect.fromCenter(center: c, width: r * 1.7, height: r * 1.25),
        );
      } else {
        path.addOval(Rect.fromCenter(center: c, width: r * 2, height: r * 1.6));
      }
    }
    bins.forEach((c, path) => canvas.drawPath(path, Paint()..color = Color(c)));
  }

  /// Gulls circling over the landfill, flapping lazily.
  void _gulls(double bx) {
    final ink = Paint()
      ..color = const Color(0xFF3A4150).withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final birds = Path();
    for (var k = 0; k < 7; k++) {
      final speed = 0.25 + 0.15 * _hash(k + 700);
      final a = drive.time * speed * (k.isEven ? 1 : -1) + k * 1.7;
      final r = 2.2 + 2.6 * _hash(k + 701);
      final pos = V3(
        bx + (k - 3) * 3.2 + math.cos(a) * r,
        4.6 + 1.6 * _hash(k + 702) + 0.3 * math.sin(a * 2),
        -10.5 + math.sin(a) * r * 0.5,
      );
      final c = cam.project(pos);
      final s = 0.32 * cam.scale * cam.perspective(pos);
      final flap = math.sin(drive.time * (6 + 3 * _hash(k + 703)) + k) * 0.5;
      ink.strokeWidth = math.max(1.0, s * 0.14);
      birds.addPath(
        Path()
          ..moveTo(c.dx - s, c.dy - s * (0.25 + flap))
          ..quadraticBezierTo(c.dx - s * 0.45, c.dy - s * 0.45, c.dx, c.dy)
          ..quadraticBezierTo(
            c.dx + s * 0.45,
            c.dy - s * 0.45,
            c.dx + s,
            c.dy - s * (0.25 + flap),
          ),
        Offset.zero,
      );
    }
    canvas.drawPath(birds, ink);
  }

  /// Chain-link perimeter fence between the yard and the landfill.
  void _fence(double off) {
    const z = -6.6, top = 1.7, h = TruckSceneLayout.roadHalf;
    final post = Paint()
      ..color = const Color(0xFF6B737E)
      ..strokeWidth = math.max(1.2, 0.05 * cam.scale);
    final rail = Paint()
      ..color = const Color(0xFF7D8590).withValues(alpha: 0.8)
      ..strokeWidth = math.max(1.0, 0.03 * cam.scale);
    // Mesh: a faint diagonal weave between the rails.
    final mesh = Paint()
      ..color = const Color(0xFF8D96A1).withValues(alpha: 0.28)
      ..strokeWidth = 0.8;
    canvas.drawLine(
      cam.project(V3(-h, top, z)),
      cam.project(V3(h, top, z)),
      rail,
    );
    canvas.drawLine(
      cam.project(V3(-h, 0.15, z)),
      cam.project(V3(h, 0.15, z)),
      rail,
    );
    final start = ((off % 3) + 3) % 3 - h;
    void seg(Path p, V3 a, V3 b) {
      final u = cam.project(a), v = cam.project(b);
      p
        ..moveTo(u.dx, u.dy)
        ..lineTo(v.dx, v.dy);
    }

    final weave = Path();
    for (var x = start; x < h; x += 0.5) {
      seg(weave, V3(x, 0.15, z), V3(x + 1.55, top, z));
      seg(weave, V3(x + 1.55, 0.15, z), V3(x, top, z));
    }
    canvas.drawPath(weave, mesh..style = PaintingStyle.stroke);
    final posts = Path();
    for (var x = start; x < h; x += 3) {
      seg(posts, V3(x, 0, z), V3(x, top + 0.15, z));
    }
    canvas.drawPath(posts, post..style = PaintingStyle.stroke);
  }

  /// Site floodlight mast with a warm lamp.
  void _floodlight(V3 foot) {
    const height = 5.2;
    final top = V3(foot.x, height, foot.z);
    canvas.drawLine(
      cam.project(foot),
      cam.project(top),
      Paint()
        ..color = const Color(0xFF4A5260)
        ..strokeWidth = math.max(1.5, 0.08 * cam.scale),
    );
    final head = cam.project(V3(foot.x + 0.3, height + 0.05, foot.z));
    final w = 0.55 * cam.scale * cam.perspective(top);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: head, width: w, height: w * 0.4),
        Radius.circular(w * 0.08),
      ),
      Paint()..color = const Color(0xFF2B313B),
    );
    TruckScenePainter.glow(
      canvas,
      head + Offset(0, w * 0.2),
      w * 1.4,
      w * 0.7,
      const Color(0xFFFFE7A8).withValues(alpha: 0.55),
    );
  }

  /// Pit, dumped pile, falling stream and dust (drawn before the truck).
  void disposalBay(double bx) {
    const hx = _pitHx, hz = _pitHz, depth = _pitDepth;
    V3 w(double x, double y, double z) => V3(x, y, z);

    // Concrete tipping apron: the road gives way to the facility here.
    const ax0 = -hx - 1.1, ax1 = hx + 1.6, az = 3.25;
    final apron = cam.polygon([
      V3(bx + ax0, 0.006, -az),
      V3(bx + ax1, 0.006, -az),
      V3(bx + ax1, 0.006, az),
      V3(bx + ax0, 0.006, az),
    ]);
    final ab = apron.getBounds();
    canvas.drawPath(
      apron,
      Paint()
        ..shader = ui.Gradient.linear(ab.topCenter, ab.bottomCenter, const [
          Color(0xFF8E96A1),
          Color(0xFFC3C9D1),
        ]),
    );
    // Expansion joints in the slab.
    final joint = Paint()
      ..color = const Color(0xFF5E6672).withValues(alpha: 0.45)
      ..strokeWidth = 1;
    for (final x in [ax0 + 0.9, hx + 0.8]) {
      canvas.drawLine(
        cam.project(V3(bx + x, 0.008, -az)),
        cam.project(V3(bx + x, 0.008, az)),
        joint,
      );
    }

    // Sunken pit: seen only through its opening.
    final pit = cam.polygon([
      V3(bx - hx, 0.012, -hz),
      V3(bx + hx, 0.012, -hz),
      V3(bx + hx, 0.012, hz),
      V3(bx - hx, 0.012, hz),
    ]);
    canvas.save();
    canvas.clipPath(pit);
    canvas.drawPath(pit, Paint()..color = const Color(0xFF07090D));
    // Inner walls (only those facing the camera), darker with depth.
    void innerWall(List<V3> pts, V3 n) {
      if (!cam.faces(n)) return;
      final top = cam.project(V3(pts[0].x, 0, pts[0].z));
      final bottom = cam.project(V3(pts[0].x, -depth, pts[0].z));
      canvas.drawPath(
        cam.polygon(pts),
        Paint()
          ..shader = ui.Gradient.linear(top, bottom, [
            TruckScenePainter.shade(
              const Color(0xFF6F7782),
              TruckScenePainter.lambert(n),
            ),
            const Color(0xFF0B0E13),
          ]),
      );
    }

    innerWall([
      w(bx - hx, 0, -hz),
      w(bx + hx, 0, -hz),
      w(bx + hx, -depth, -hz),
      w(bx - hx, -depth, -hz),
    ], const V3(0, 0, 1));
    innerWall([
      w(bx - hx, 0, hz),
      w(bx - hx, 0, -hz),
      w(bx - hx, -depth, -hz),
      w(bx - hx, -depth, hz),
    ], const V3(1, 0, 0));
    innerWall([
      w(bx + hx, 0, -hz),
      w(bx + hx, 0, hz),
      w(bx + hx, -depth, hz),
      w(bx + hx, -depth, -hz),
    ], const V3(-1, 0, 0));
    // Older refuse already lying on the pit floor.
    _specks([
      for (var k = 0; k < 10; k++)
        () {
          final pos = V3(
            bx + (_hash(k + 300) - 0.5) * 2 * hx * 0.9,
            -depth + 0.12 + _hash(k + 301) * 0.2,
            (_hash(k + 302) - 0.5) * 2 * hz * 0.9,
          );
          return (cam.project(pos), cam.scale * cam.perspective(pos), k + 40);
        }(),
    ]);
    canvas.restore();

    // Retaining walls on the far side and the back of the bunker.
    const wallH = 1.05, wt = 0.28;
    _block(bx - hx - wt, bx + hx + 0.5, 0, wallH, -hz - wt, -hz);
    _block(bx - hx - wt, bx - hx, 0, wallH, -hz, hz);
    _signBoard(bx - 1.3, -hz - wt);
    final done = TruckSceneLayout.smooth((_dumpT - 0.78) / 0.2);
    final glow = 0.4 + 0.6 * math.max(math.sin(math.pi * _dumpT), done);
    canvas.drawPath(
      pit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = BrandColors.lime.withValues(alpha: 0.5 * glow),
    );

    // The pile and the stream rise out of the pit: below ground they show
    // only through the opening, above it they show everywhere.
    final nl = cam.project(V3(bx - hx, 0, hz));
    final nr = cam.project(V3(bx + hx, 0, hz));
    final above = Path()
      ..moveTo(nl.dx - 400, nl.dy)
      ..lineTo(nl.dx, nl.dy)
      ..lineTo(nr.dx, nr.dy)
      ..lineTo(nr.dx + 400, nr.dy)
      ..lineTo(nr.dx + 400, -1e5)
      ..lineTo(nl.dx - 400, -1e5)
      ..close();
    canvas.save();
    // The opening lies above its near rim, so this half-plane covers it.
    canvas.clipPath(above);
    _dumpedPile(bx);
    _stream(bx);
    canvas.restore();

    // Low kerb on the near side with hazard stripes, and a wheel stop
    // where the truck reverses up to the edge.
    _block(bx - hx - wt, bx + hx, 0, 0.22, hz, hz + 0.22, stripes: true);
    _block(bx + hx + 0.12, bx + hx + 0.36, 0, 0.16, -1.3, 1.3, stripes: true);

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

  static const _pitHx = 1.75, _pitHz = 2.05, _pitDepth = 1.1;

  /// Top of the dumped heap: it starts on the old refuse at the bottom of
  /// the pit and ends up mounded above ground level.
  static double _pileBase() => -_pitDepth + 0.25;
  static double _pileHeight(double out) => (_pitDepth + 0.45) * out;

  /// Concrete box in world space; only faces turned to the camera are
  /// drawn, so no sorting is needed.
  void _block(
    double x0,
    double x1,
    double y0,
    double y1,
    double z0,
    double z1, {
    bool stripes = false,
  }) {
    const concrete = Color(0xFFB4BBC4);
    void face(List<V3> pts, V3 n) {
      if (!cam.faces(n)) return;
      final path = cam.polygon(pts);
      canvas.drawPath(
        path,
        Paint()
          ..color = TruckScenePainter.shade(
            concrete,
            TruckScenePainter.lambert(n),
          ),
      );
      if (!stripes || n.y != 0) return;
      // Yellow/black chevrons along the side faces (kept inside the face,
      // so no clip is needed).
      final horizontal = n.z != 0;
      final len = horizontal ? x1 - x0 : z1 - z0;
      final count = math.max(2, (len / 0.35).round());
      final lean = 0.18 / len;
      final stripe = Path();
      for (var i = 0; i < count; i += 2) {
        final t0 = i / count * (1 - lean), t1 = (i + 1) / count * (1 - lean);
        V3 at(double t, double y, double lean) => horizontal
            ? V3(x0 + (x1 - x0) * t + lean, y, n.z > 0 ? z1 : z0)
            : V3(n.x > 0 ? x1 : x0, y, z0 + (z1 - z0) * t + lean);
        stripe.addPolygon([
          for (final v in [
            at(t0, y1, 0),
            at(t1, y1, 0),
            at(t1, y0, 0.18),
            at(t0, y0, 0.18),
          ])
            cam.project(v),
        ], true);
      }
      canvas.drawPath(stripe, Paint()..color = const Color(0xFFFFC21A));
    }

    face([
      V3(x0, y1, z0),
      V3(x1, y1, z0),
      V3(x1, y1, z1),
      V3(x0, y1, z1),
    ], const V3(0, 1, 0));
    face([
      V3(x0, y1, z1),
      V3(x1, y1, z1),
      V3(x1, y0, z1),
      V3(x0, y0, z1),
    ], const V3(0, 0, 1));
    face([
      V3(x1, y1, z0),
      V3(x0, y1, z0),
      V3(x0, y0, z0),
      V3(x1, y0, z0),
    ], const V3(0, 0, -1));
    face([
      V3(x1, y1, z1),
      V3(x1, y1, z0),
      V3(x1, y0, z0),
      V3(x1, y0, z1),
    ], const V3(1, 0, 0));
    face([
      V3(x0, y1, z0),
      V3(x0, y1, z1),
      V3(x0, y0, z1),
      V3(x0, y0, z0),
    ], const V3(-1, 0, 0));
  }

  /// "DISPOSAL SITE" board on two posts behind the far wall.
  void _signBoard(double x, double z) {
    const w = 2.6, h = 0.62, y = 1.45;
    for (final px in [x - w / 2 + 0.25, x + w / 2 - 0.25]) {
      canvas.drawLine(
        cam.project(V3(px, 0, z - 0.1)),
        cam.project(V3(px, y, z - 0.1)),
        Paint()
          ..color = const Color(0xFF3A4250)
          ..strokeWidth = math.max(1.5, 0.07 * cam.scale),
      );
    }
    final board = cam.polygon([
      V3(x - w / 2, y + h, z),
      V3(x + w / 2, y + h, z),
      V3(x + w / 2, y, z),
      V3(x - w / 2, y, z),
    ]);
    canvas.drawPath(board, Paint()..color = BrandColors.ink);
    canvas.drawPath(
      cam.polygon([
        V3(x - w / 2, y + 0.07, z + 0.001),
        V3(x + w / 2, y + 0.07, z + 0.001),
        V3(x + w / 2, y, z + 0.001),
        V3(x - w / 2, y, z + 0.001),
      ]),
      Paint()..color = BrandColors.lime,
    );
    final label = _Text.disposal;
    _withPlane(
      (a, b, c) => V3(a, b, c),
      x - label.width / 200,
      y + h - 0.1,
      z + 0.002,
      () => label.paint(canvas, Offset.zero),
      width: label.width,
    );
  }

  /// Mound in the pit; grows with the share of the load dumped.
  void _dumpedPile(double bx) {
    final out = _dump.out;
    if (out <= 0.002) return;
    final base = _pileBase();
    final height = _pileHeight(out);
    final rx = 0.6 + 1.0 * math.sqrt(out), rz = rx * 1.05;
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
        base + height * math.pow(1 - rho * rho, 1.3).toDouble() + lump,
        math.sin(a) * rho * rz * bump,
      );
    }

    final quads = <(List<V3>, Color)>[];
    for (var i = 0; i < rings; i++) {
      for (var j = 0; j < segs; j++) {
        quads.add((
          [pt(i, j), pt(i + 1, j), pt(i + 1, j + 1), pt(i, j + 1)],
          _grime((i * 19 + j * 3) % 7),
        ));
      }
    }
    _drawMesh(quads, 0.04);

    // Refuse on the mound: more of it shows as the pile grows.
    final items = <(double, V3, int)>[];
    final count = (14 * out).floor();
    for (var k = 0; k < count; k++) {
      final rho = math.sqrt(_hash(k * 3 + 400)) * 0.85;
      final a = _hash(k * 3 + 401) * math.pi * 2;
      final pos = V3(
        cx + math.cos(a) * rho * rx,
        base + 0.04 + height * math.pow(1 - rho * rho, 1.3).toDouble(),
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
    final pileTop = _pileBase() + _pileHeight(out);

    // Bulk sheet of material sliding off the lip.
    final l0 = _bed(_bedRear - 0.05, _bedFloor + 0.1, -1.0);
    final l1 = _bed(_bedRear - 0.05, _bedFloor + 0.1, 1.0);
    final g0 = V3(bx + 0.2, pileTop - 0.1, -0.9);
    final g1 = V3(bx + 0.2, pileTop - 0.1, 0.9);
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
      if (pos.y < pileTop - 0.15) continue;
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
        math.max(pileTop, 0.0) + ph * 1.8,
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
    // Dark metallic grey cab.
    final near = _prism(_cab, -1.22, 1.22, _b, (n, path, r) {
      final windscreen = n.x > 0.9 && n.y > 0.05;
      if (windscreen) return _glass(r);
      if (n.z > 0.5) {
        return Paint()
          ..shader = ui.Gradient.linear(
            r.topCenter,
            r.bottomCenter,
            const [
              Color(0xFF8A919B),
              Color(0xFF636A74),
              Color(0xFF474D56),
              Color(0xFF2C3137),
            ],
            const [0, 0.3, 0.72, 1],
          );
      }
      return _metal(const Color(0xFF5F6670), n, r, sheen: 0.4);
    });

    canvas.save();
    canvas.clipPath(near);
    const zs = 1.222;
    V3 sd(double x, double y) => _b(x, y, zs);
    // Front wheel arch with black plastic flare.
    final fx = _wheels.last;
    canvas.drawPath(
      cam.polygon([
        for (var k = 0; k <= 16; k++)
          _b(
            fx + math.cos(k / 16 * math.pi) * _r * 1.3,
            _r + math.sin(k / 16 * math.pi) * _r * 1.3,
            zs,
          ),
      ]),
      Paint()..color = const Color(0xFF16191E),
    );
    canvas.drawPath(
      cam.polygon([
        for (var k = 0; k <= 16; k++)
          _b(
            fx + math.cos(k / 16 * math.pi) * _r * 1.22,
            _r + math.sin(k / 16 * math.pi) * _r * 1.22,
            zs + 0.001,
          ),
      ]),
      Paint()..color = const Color(0xFF0A0C10),
    );
    // Black lower sill.
    canvas.drawPath(
      cam.polygon([sd(2.1, 0.76), sd(4.5, 0.76), sd(4.5, 0.98), sd(2.1, 0.98)]),
      Paint()..color = const Color(0xFF1E2227),
    );
    // Door window (front edge follows the A-pillar) with a reflection.
    final win = cam.polygon([
      sd(3.1, 2.12),
      sd(4.22, 2.12),
      sd(4.1, 3.06),
      sd(3.1, 3.06),
    ]);
    canvas.drawPath(win, _glass(win.getBounds()));
    canvas.save();
    canvas.clipPath(win);
    canvas.drawPath(
      cam.polygon([sd(3.55, 3.1), sd(3.8, 3.1), sd(3.45, 2.05), sd(3.2, 2.05)]),
      Paint()..color = Colors.white.withValues(alpha: 0.22),
    );
    canvas.restore();
    // Rear quarter window.
    final rear = cam.polygon([
      sd(2.45, 2.32),
      sd(2.82, 2.32),
      sd(2.82, 2.98),
      sd(2.45, 2.98),
    ]);
    canvas.drawPath(rear, _glass(rear.getBounds()));
    // Air intake behind the door.
    canvas.drawPath(
      cam.polygon([
        sd(2.3, 1.38),
        sd(2.88, 1.38),
        sd(2.88, 2.06),
        sd(2.3, 2.06),
      ]),
      Paint()..color = const Color(0xFF1A1D22),
    );
    final slat = Paint()
      ..color = const Color(0xFF545B64)
      ..strokeWidth = 1.1;
    for (var y = 1.46; y < 2.02; y += 0.09) {
      canvas.drawLine(cam.project(sd(2.34, y)), cam.project(sd(2.84, y)), slat);
    }
    // Door shut lines, handle and grab handle.
    final seam = Paint()
      ..color = Colors.black.withValues(alpha: 0.45)
      ..strokeWidth = 1.2;
    canvas
      ..drawLine(cam.project(sd(3.0, 1.32)), cam.project(sd(3.0, 3.18)), seam)
      ..drawLine(cam.project(sd(3.0, 1.32)), cam.project(sd(4.33, 1.32)), seam)
      ..drawLine(cam.project(sd(3.0, 3.18)), cam.project(sd(4.12, 3.18)), seam)
      ..drawLine(
        cam.project(sd(3.12, 1.95)),
        cam.project(sd(3.36, 1.95)),
        Paint()
          ..color = const Color(0xFFC9D0D9)
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      )
      ..drawLine(
        cam.project(sd(2.95, 1.45)),
        cam.project(sd(2.95, 2.0)),
        Paint()
          ..color = const Color(0xFF15181C)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
    // Fleet lettering on the door.
    _withPlane(_b, 3.15, 1.72, zs + 0.002, () {
      canvas.scale(0.85);
      _Text.door.paint(canvas, Offset.zero);
    }, width: _Text.door.width * 0.85);
    canvas.restore();

    // ── Front face ──
    // Windscreen frame, centre wipers and the A-pillars.
    final pillar = Paint()
      ..color = const Color(0xFF2A2E34)
      ..strokeWidth = 0.07 * cam.scale
      ..strokeCap = StrokeCap.round;
    for (final z in const [-1.16, 1.16]) {
      canvas.drawLine(
        cam.project(_front(1.98, z)),
        cam.project(_front(3.16, z)),
        pillar,
      );
    }
    final wiper = Paint()
      ..color = const Color(0xFF15181C)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final z in const [-0.7, 0.25]) {
      canvas.drawLine(
        cam.project(_front(2.02, z)),
        cam.project(_front(2.35, z + 0.6)),
        wiper,
      );
    }
    // Black trapezoid grille with chrome bars.
    final grille = cam.polygon([
      _front(1.22, -0.68),
      _front(1.22, 0.68),
      _front(1.9, 0.8),
      _front(1.9, -0.8),
    ]);
    canvas.drawPath(grille, Paint()..color = const Color(0xFF0C0E12));
    final bar = Paint()
      ..color = const Color(0xFFD5DBE3)
      ..strokeWidth = 1.5;
    for (final y in const [1.36, 1.52, 1.76]) {
      final w = 0.68 + (y - 1.22) / 0.68 * 0.12 - 0.04;
      canvas.drawLine(
        cam.project(_front(y, -w, 0.006)),
        cam.project(_front(y, w, 0.006)),
        bar,
      );
    }
    // Round chrome badge in the middle of the grille.
    final badge = cam.project(_front(1.64, 0, 0.008));
    final br = 0.11 * cam.scale * cam.perspective(_front(1.64, 0));
    final face = cam.depth(const V3(1, 0, 0)).clamp(0.15, 1.0);
    canvas
      ..drawOval(
        Rect.fromCenter(center: badge, width: br * 2 * face, height: br * 2),
        Paint()
          ..shader = ui.Gradient.linear(
            badge.translate(0, -br),
            badge.translate(0, br),
            const [Color(0xFFF4F6F9), Color(0xFF8B95A3)],
          ),
      )
      ..drawOval(
        Rect.fromCenter(
          center: badge,
          width: br * 1.3 * face,
          height: br * 1.3,
        ),
        Paint()..color = const Color(0xFF2B3038),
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

  // ── Extras: sun visor, mirrors, chassis fittings, bumper ─────────────────

  void _extras() {
    // Sun visor over the windscreen with amber roof marker lights.
    _prism(
      const [
        Offset(4.0, 3.36),
        Offset(4.5, 3.29),
        Offset(4.5, 3.36),
        Offset(4.02, 3.45),
      ],
      -1.16,
      1.16,
      _b,
      (n, path, r) => _metal(const Color(0xFF3A3F46), n, r, sheen: 0.3),
    );
    for (var k = 0; k < 5; k++) {
      final z = -0.7 + 0.35 * k;
      final c = cam.project(_b(4.505, 3.33, z));
      canvas.drawCircle(
        c,
        0.035 * cam.scale,
        Paint()..color = const Color(0xFFFFB347),
      );
    }
    _sideMirror();
    _chassisKit();
  }

  /// Main and wide-angle mirrors on their arms at side [far] or near.
  void _sideMirror({bool far = false}) {
    final s = far ? -1.0 : 1.0;
    final arm = Paint()
      ..color = const Color(0xFF1B1E23)
      ..strokeWidth = 0.05 * cam.scale
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(
        cam.project(_b(4.3, 2.95, 1.2 * s)),
        cam.project(_b(4.56, 2.9, 1.42 * s)),
        arm,
      )
      ..drawLine(
        cam.project(_b(4.36, 2.1, 1.2 * s)),
        cam.project(_b(4.56, 2.02, 1.42 * s)),
        arm,
      );
    for (final (y0, y1) in const [(2.05, 2.9), (1.7, 1.98)]) {
      _prism(
        [Offset(4.5, y0), Offset(4.62, y0), Offset(4.62, y1), Offset(4.5, y1)],
        far ? -1.52 : 1.36,
        far ? -1.36 : 1.52,
        _b,
        (n, path, r) => _flat(const Color(0xFF1E2228), n),
      );
    }
  }

  /// Side under-run guard (red / white striped rails), battery box and
  /// aluminium fuel tank between the axles on side [far] or near.
  void _chassisKit({bool far = false}) {
    // Battery box.
    _prism(
      const [
        Offset(-0.35, 0.56),
        Offset(0.45, 0.56),
        Offset(0.45, 1.02),
        Offset(-0.35, 1.02),
      ],
      far ? -1.22 : 0.92,
      far ? -0.92 : 1.22,
      _c,
      (n, path, r) => _flat(const Color(0xFF1C2026), n),
    );
    // Fuel tank with straps.
    _prism(
      const [
        Offset(0.65, 0.54),
        Offset(1.95, 0.54),
        Offset(1.95, 1.06),
        Offset(0.65, 1.06),
      ],
      far ? -1.26 : 0.92,
      far ? -0.92 : 1.26,
      _c,
      (n, path, r) => _metal(const Color(0xFFC3CAD4), n, r, sheen: 0.55),
    );
    if (!far) {
      final strap = Paint()
        ..color = const Color(0xFF2A2E34)
        ..strokeWidth = 0.05 * cam.scale;
      for (final x in const [0.95, 1.65]) {
        canvas.drawLine(
          cam.project(_c(x, 0.54, 1.262)),
          cam.project(_c(x, 1.06, 1.262)),
          strap,
        );
      }
    }
    // Two guard rails.
    for (final (y0, y1) in const [(0.4, 0.5), (0.62, 0.72)]) {
      final rail = _prism(
        [
          Offset(-1.12, y0),
          Offset(2.5, y0),
          Offset(2.5, y1),
          Offset(-1.12, y1),
        ],
        far ? -1.34 : 1.28,
        far ? -1.28 : 1.34,
        _c,
        (n, path, r) => _flat(const Color(0xFFF1F1F1), n),
      );
      if (far) continue;
      canvas.save();
      canvas.clipPath(rail);
      final red = Path();
      for (var x = -1.12; x < 2.5; x += 0.4) {
        red.addPolygon([
          cam.project(_c(x, y0, 1.342)),
          cam.project(_c(x + 0.2, y0, 1.342)),
          cam.project(_c(x + 0.28, y1, 1.342)),
          cam.project(_c(x + 0.08, y1, 1.342)),
        ], true);
      }
      canvas.drawPath(red, Paint()..color = const Color(0xFFD7262E));
      canvas.restore();
    }
  }

  void _bumper() {
    // Heavy steel bumper with the headlamp units in its corners.
    _prism(
      const [
        Offset(4.34, 0.42),
        Offset(4.58, 0.42),
        Offset(4.58, 1.2),
        Offset(4.4, 1.2),
      ],
      -1.24,
      1.24,
      _c,
      (n, path, r) => _metal(const Color(0xFF4B5159), n, r, sheen: 0.35),
    );
    const fx = 4.583;
    V3 bf(double y, double z) => _c(fx, y, z);
    // Lower step / skid plate.
    canvas.drawPath(
      cam.polygon([
        bf(0.42, -1.2),
        bf(0.42, 1.2),
        bf(0.56, 1.2),
        bf(0.56, -1.2),
      ]),
      Paint()..color = const Color(0xFF23272D),
    );
    // Plate.
    canvas.drawPath(
      cam.polygon([bf(0.6, -0.3), bf(0.6, 0.3), bf(0.78, 0.3), bf(0.78, -0.3)]),
      Paint()..color = const Color(0xFFEDEFF2),
    );
    final glow =
        (0.75 + 0.25 * drive.speed + 0.06 * math.sin(drive.time * 4)) *
        (1 + 1.2 * drive.pingFlash);
    for (final s in const [-1.0, 1.0]) {
      // Headlamp housing.
      final housing = cam.polygon([
        bf(0.86, s * 0.68),
        bf(0.86, s * 1.14),
        bf(1.14, s * 1.14),
        bf(1.14, s * 0.68),
      ]);
      final hb = housing.getBounds();
      canvas.drawPath(housing, Paint()..color = const Color(0xFF15181D));
      canvas.drawPath(
        cam.polygon([
          bf(0.9, s * 0.72),
          bf(0.9, s * 1.1),
          bf(1.1, s * 1.1),
          bf(1.1, s * 0.72),
        ]),
        Paint()
          ..shader = ui.Gradient.linear(
            hb.topLeft,
            hb.bottomRight,
            const [Color(0xFFF7FAFF), Color(0xFFB9C7D8), Color(0xFF6F7E91)],
            const [0, 0.5, 1],
          ),
      );
      // LED daytime strip.
      canvas.drawLine(
        cam.project(bf(1.12, s * 0.7)),
        cam.project(bf(1.12, s * 1.12)),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 1.6,
      );
      final c = cam.project(bf(1.0, s * 0.92));
      final r = 0.16 * cam.scale * cam.perspective(bf(1.0, s * 0.92));
      TruckScenePainter.glow(
        canvas,
        c,
        r * 2.6,
        r * 1.3,
        const Color(0xFFFFF3C4).withValues(alpha: (0.4 * glow).clamp(0.0, 1.0)),
        blendMode: BlendMode.plus,
      );
      // Fog lamp.
      final fog = cam.project(bf(0.66, s * 0.95));
      canvas.drawCircle(
        fog,
        0.06 * cam.scale,
        Paint()..color = const Color(0xFFDDE4EE),
      );
      // Amber side marker.
      canvas.drawCircle(
        cam.project(_c(4.5, 1.1, s * 1.245)),
        0.045 * cam.scale,
        Paint()..color = const Color(0xFFFFB020),
      );
    }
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

  /// Solid rolling surface of a tyre between [z0] and [z1]: what shows of
  /// it when the wheel is seen edge-on.
  void _tread(double x, double z0, double z1, Color color) {
    // From the side the stacked rings already show the tyre's width.
    if (_wheelFacing > 0.9) return;
    final a = [for (final v in _ring(x, _r, z0, n: 20)) cam.project(v)];
    final b = [for (final v in _ring(x, _r, z1, n: 20)) cam.project(v)];
    // One path; every quad wound the same way so overlaps add up instead
    // of cancelling.
    final band = Path();
    for (var k = 0; k < 20; k++) {
      final j = (k + 1) % 20;
      var q = [a[k], a[j], b[j], b[k]];
      var area = 0.0;
      for (var i = 0; i < 4; i++) {
        final u = q[i], v = q[(i + 1) % 4];
        area += u.dx * v.dy - v.dx * u.dy;
      }
      if (area.abs() < 0.01) continue;
      if (area < 0) q = q.reversed.toList();
      band.addPolygon(q, true);
    }
    canvas.drawPath(band, Paint()..color = color);
  }

  void _farWheel(double x) {
    _tread(x, -1.34, -0.92, const Color(0xFF0C0F15));
    // Stacked rings give the tyre its width when seen from the front.
    for (var i = 0; i <= 4; i++) {
      canvas.drawPath(
        cam.polygon(_ring(x, _r, -1.34 + 0.42 * i / 4)),
        Paint()
          ..color = Color.lerp(
            const Color(0xFF06080C),
            const Color(0xFF0B0E14),
            i / 4,
          )!,
      );
    }
  }

  /// How squarely the wheel's outer face points at the camera (0 = edge-on).
  double get _wheelFacing =>
      (cam.depth(const V3(0, 0, 1)) / math.cos(cam.pitch)).clamp(0.0, 1.0);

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

    _tread(x, zIn, zOut, const Color(0xFF0C0F15));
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
    tread.style = PaintingStyle.stroke;
    final blocks = Path();
    for (var k = 0; k < 22; k++) {
      final a = angle + k / 22 * math.pi * 2;
      final ca = math.cos(a), sa = math.sin(a);
      if (sa < -0.2 && ca.abs() < 0.6) continue; // hidden by the ground
      final p0 = cam.project(V3(tx + x + ca * _r, _r + sa * _r, zIn + 0.03));
      final p1 = cam.project(V3(tx + x + ca * _r, _r + sa * _r, zOut - 0.02));
      blocks
        ..moveTo(p0.dx, p0.dy)
        ..lineTo(p1.dx, p1.dy);
    }
    canvas.drawPath(blocks, tread);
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
    // Face details flatten (and fade) as the wheel turns edge-on.
    final facing = _wheelFacing;
    if (facing < 0.12) return;
    final detail = ((facing - 0.12) / 0.25).clamp(0.0, 1.0);
    // Sidewall tread notches spinning at the rim of the tyre.
    final notch = Paint()
      ..color = const Color(0xFF454C59)
      ..strokeWidth = 1.4;
    notch.style = PaintingStyle.stroke;
    final notches = Path();
    for (var k = 0; k < 22; k++) {
      final a = angle + k / 22 * math.pi * 2;
      final d = V3(math.cos(a), math.sin(a), 0);
      final n0 = cam.project(V3(tx + x, _r, zOut + 0.001) + d * (_r * 0.86));
      final n1 = cam.project(V3(tx + x, _r, zOut + 0.001) + d * (_r * 0.98));
      notches
        ..moveTo(n0.dx, n0.dy)
        ..lineTo(n1.dx, n1.dy);
    }
    canvas.drawPath(notches, notch);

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
          const [Color(0xFFEEF1F4), Color(0xFFBFC6CF), Color(0xFF7E8894)],
          const [0, 0.5, 1],
        ),
    );
    canvas.drawPath(
      cam.polygon(_ring(x, _r * 0.44, zOut + 0.008)),
      Paint()..color = const Color(0xFF8A95A6),
    );
    // Spoke windows + lug nuts rotate with the wheel.
    final slots = Path(), nuts = Path();
    for (var k = 0; k < 10; k++) {
      final a = angle + k / 10 * math.pi * 2;
      final d = V3(math.cos(a), math.sin(a), 0);
      slots.addOval(
        Rect.fromCenter(
          center: cam.project(hub + d * (_r * 0.36)),
          width: 0.075 * cam.scale * facing,
          height: 0.075 * cam.scale,
        ),
      );
      nuts.addOval(
        Rect.fromCenter(
          center: cam.project(hub + d * (_r * 0.24)),
          width: 0.05 * cam.scale * facing,
          height: 0.05 * cam.scale,
        ),
      );
    }
    canvas
      ..drawPath(
        slots,
        Paint()..color = const Color(0xFF2B313C).withValues(alpha: detail),
      )
      ..drawPath(
        nuts,
        Paint()..color = const Color(0xFFE6EAF0).withValues(alpha: detail),
      );
    canvas.drawOval(
      Rect.fromCenter(
        center: cam.project(hub),
        width: 0.2 * cam.scale * facing,
        height: 0.2 * cam.scale,
      ),
      Paint()..color = const Color(0xFF5A626D).withValues(alpha: detail),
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
      color: BrandColors.lime,
    ),
  );
  static final wasteSolutions = _tp(
    'WASTE SOLUTIONS, INC.',
    const TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w800,
      letterSpacing: 2,
      color: Colors.white,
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

  /// Width of the bed decal (emblem + lettering) at its 0.74 scale.
  static final bedDecalWidth =
      0.74 *
      [
        148.0,
        160 + express.width,
        164 + wasteSolutions.width,
        36 + tagline.width,
      ].reduce(math.max);

  static final disposal = _tp(
    'DISPOSAL SITE',
    const TextStyle(
      fontSize: 34,
      fontWeight: FontWeight.w900,
      letterSpacing: 3,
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
