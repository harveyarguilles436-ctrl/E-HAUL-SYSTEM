import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/widgets/flight_clip.dart';
import 'truck_drive_controller.dart';
import 'truck_scene_painter.dart';

/// Hero tag shared by the landing-page truck and the login-page truck.
const Object kTruckHeroTag = 'e-haul-truck';

/// The 3D truck scene wrapped in a [Hero], so it glides from one page to
/// the other (landing ↔ login) instead of cutting.
///
/// During the flight the truck keeps "driving": a stand-in scene moves its
/// route progress from the first page's value to the second page's value,
/// so the road scrolls, the wheels turn and the zoom changes smoothly while
/// the scene's frame slides between the two layouts.
class TruckHero extends StatelessWidget {
  const TruckHero({super.key, required this.drive, this.logo, this.occluder});

  final TruckDriveController drive;
  final ui.Image? logo;

  /// A panel that must stay on top of the truck while it flies (e.g. the
  /// login form sliding in). Heroes fly in the overlay above both pages, so
  /// the flying scene is clipped at that panel's left edge every frame.
  final GlobalKey? occluder;

  @override
  Widget build(BuildContext context) {
    return Hero(
      tag: kTruckHeroTag,
      // Straight slide (the default Material tween arcs).
      createRectTween: (begin, end) => RectTween(begin: begin, end: end),
      flightShuttleBuilder: _shuttle,
      child: _TruckScene(drive: drive, logo: logo, occluder: occluder),
    );
  }

  static Widget _shuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    _TruckScene sceneOf(BuildContext c) =>
        (c.widget as Hero).child as _TruckScene;
    // `lower` is the page underneath (landing), `upper` the page on top
    // (login). The route animation runs 0 → 1 on push and 1 → 0 on pop.
    final push = direction == HeroFlightDirection.push;
    final lower = sceneOf(push ? fromHeroContext : toHeroContext);
    final upper = sceneOf(push ? toHeroContext : fromHeroContext);
    return FlightClip(
      occluder: upper.occluder ?? lower.occluder,
      animation: animation,
      child: _TruckFlight(
        animation: animation,
        from: lower.drive,
        to: upper.drive,
        logo: upper.logo ?? lower.logo,
      ),
    );
  }
}

class _TruckScene extends StatelessWidget {
  const _TruckScene({required this.drive, this.logo, this.occluder});

  final TruckDriveController drive;
  final ui.Image? logo;
  final GlobalKey? occluder;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: TruckScenePainter(drive: drive, logo: logo),
        size: Size.infinite,
      ),
    );
  }
}

class _TruckFlight extends StatefulWidget {
  const _TruckFlight({
    required this.animation,
    required this.from,
    required this.to,
    this.logo,
  });

  final Animation<double> animation;
  final TruckDriveController from;
  final TruckDriveController to;
  final ui.Image? logo;

  @override
  State<_TruckFlight> createState() => _TruckFlightState();
}

class _TruckFlightState extends State<_TruckFlight> {
  final TruckDriveController _drive = TruckDriveController();

  @override
  void initState() {
    super.initState();
    widget.animation.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(_TruckFlight old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation) {
      old.animation.removeListener(_sync);
      widget.animation.addListener(_sync);
    }
  }

  @override
  void dispose() {
    widget.animation.removeListener(_sync);
    _drive.dispose();
    super.dispose();
  }

  void _sync() {
    final t = widget.animation.value;
    final a = widget.from.progress, b = widget.to.progress;
    // Throttle up in the middle of the flight: speed streaks, brighter
    // headlights, road bumps — then settle as it arrives.
    final cruise = math.sin(math.pi * t.clamp(0.0, 1.0));
    _drive.jumpTo(
      a + (b - a) * t,
      velocity: 0.75 * cruise,
      time: widget.to.time + t * 1.5,
    );
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: TruckScenePainter(drive: _drive, logo: widget.logo),
        size: Size.infinite,
      ),
    );
  }
}
