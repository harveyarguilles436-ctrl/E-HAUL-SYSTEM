import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Clips its child so nothing paints to the right of [occluder]'s current
/// on-screen left edge (follows the occluder as it slides).
class FlightClip extends SingleChildRenderObjectWidget {
  const FlightClip({
    super.key,
    required this.occluder,
    required this.animation,
    required super.child,
  });

  final GlobalKey? occluder;
  final Animation<double> animation;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderFlightClip(occluder, animation);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderFlightClip renderObject,
  ) => renderObject
    ..occluder = occluder
    ..animation = animation;
}

class RenderFlightClip extends RenderProxyBox {
  RenderFlightClip(this.occluder, this._animation);

  GlobalKey? occluder;
  Animation<double> _animation;

  set animation(Animation<double> v) {
    if (v == _animation) return;
    if (attached) _animation.removeListener(markNeedsPaint);
    _animation = v;
    if (attached) _animation.addListener(markNeedsPaint);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _animation.removeListener(markNeedsPaint);
    super.detach();
  }

  /// The occluder's left edge in this box's coordinates, or null.
  double? _limit() {
    final box = occluder?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final left = box.localToGlobal(Offset.zero).dx;
    return left - localToGlobal(Offset.zero).dx;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    // Always clip: painters (the truck scene's road, lane dashes and
    // beacons) can draw past their own box, which the overlay would
    // otherwise show on top of the occluder.
    final limit = math.min(_limit() ?? size.width, size.width);
    if (limit <= 0) return;
    context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & Size(limit, size.height),
      super.paint,
    );
  }
}
