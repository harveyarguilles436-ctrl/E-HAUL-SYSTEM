import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Minimal 3D point (y is up, x is the truck's driving direction,
/// z points towards the viewer).
@immutable
class V3 {
  const V3(this.x, this.y, this.z);

  final double x;
  final double y;
  final double z;

  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double k) => V3(x * k, y * k, z * k);

  double dot(V3 o) => x * o.x + y * o.y + z * o.z;

  V3 normalized() {
    final l = math.sqrt(x * x + y * y + z * z);
    return l == 0 ? this : V3(x / l, y / l, z / l);
  }
}

/// A fixed 3/4 perspective camera: yaw shows the truck's front and near
/// side, pitch looks down onto the roof, [focal] adds perspective depth.
class Camera3D {
  Camera3D({
    required this.scale,
    required this.origin,
    this.yaw = 0.42,
    this.pitch = 0.2,
    this.focal = 34,
    this.mirror = false,
    this.flipZ = false,
  }) : _cy = math.cos(yaw),
       _sy = math.sin(yaw),
       _cp = math.cos(pitch),
       _sp = math.sin(pitch);

  final double yaw;
  final double pitch;
  final double focal;
  final double scale;
  final Offset origin;

  /// Mirrors the picture left-right. For a truck that is symmetric across
  /// its length this is exactly the view from the other side (yaw π - yaw),
  /// so the camera can swing all the way round without a second model.
  final bool mirror;

  /// Reflects the world across the truck's length (z → -z) before
  /// viewing it. A [flipZ] camera at yaw π - a shows exactly what a
  /// [mirror] camera at yaw a shows, but its yaw can swing continuously
  /// from one side to the other — so scenery can orbit with the truck.
  final bool flipZ;

  /// Whether the picture is a reflection of the world (lettering drawn
  /// onto surfaces must be flipped back to read left to right).
  bool get reflects => mirror != flipZ;

  final double _cy, _sy, _cp, _sp;

  /// Camera-space depth; larger = closer to the viewer.
  double depth(V3 p) =>
      p.y * _sp + (p.x * _sy + (flipZ ? -p.z : p.z) * _cy) * _cp;

  /// Perspective factor at [p] (1 at the world origin).
  double perspective(V3 p) => focal / (focal - depth(p));

  Offset project(V3 p) {
    final z = flipZ ? -p.z : p.z;
    final x1 = p.x * _cy - z * _sy;
    final z1 = p.x * _sy + z * _cy;
    final y2 = p.y * _cp - z1 * _sp;
    final z2 = p.y * _sp + z1 * _cp;
    final k = focal / (focal - z2);
    return origin + Offset((mirror ? -x1 : x1) * k * scale, -y2 * k * scale);
  }

  /// Whether a face with outward normal [n] faces the camera.
  bool faces(V3 n) => depth(n) > 0.001;

  Path polygon(List<V3> pts) {
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final o = project(pts[i]);
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    return path..close();
  }

  /// Affine transform that maps a flat 2D drawing onto a plane in 3D.
  ///
  /// Local canvas coords (u → right, v → down) in units of 1/[unitsPerWorld]
  /// map onto the plane through [origin3] spanned by [axisU] and [axisUp]
  /// (both unit length in world space). Accurate for small decals.
  Float64List planeMatrix(
    V3 origin3,
    V3 axisU,
    V3 axisUp, {
    double unitsPerWorld = 100,
  }) {
    final o = project(origin3);
    final pu = project(origin3 + axisU) - o;
    final pv = o - project(origin3 + axisUp); // v grows downwards
    final k = 1 / unitsPerWorld;
    return Float64List.fromList([
      pu.dx * k, pu.dy * k, 0, 0, //
      pv.dx * k, pv.dy * k, 0, 0, //
      0, 0, 1, 0, //
      o.dx, o.dy, 0, 1,
    ]);
  }
}
