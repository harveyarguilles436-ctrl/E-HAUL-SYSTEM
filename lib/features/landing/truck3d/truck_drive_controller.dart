import 'dart:math' as math;

import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

/// Physics state of the scroll-driven truck.
///
/// The page scroll sets [target] (0 → 1 along the route). Each frame
/// [tick] eases [progress] towards it with a critically-damped spring, so
/// the truck accelerates and brakes smoothly instead of jumping with the
/// mouse wheel. Speed and acceleration then drive suspension bounce, body
/// pitch, headlight intensity and the telemetry readouts.
class TruckDriveController extends ChangeNotifier {
  TruckDriveController({double initial = 0})
    : _target = initial,
      _progress = initial;

  static const double _stiffness = 42;
  static final double _damping = 2 * math.sqrt(_stiffness) * 0.92;

  double _target;
  double _progress;
  double _velocity = 0; // progress units / second
  double _accel = 0;
  double _time = 0;
  double _pitch = 0;
  double _bounce = 0;

  /// Endless mode: the route repeats, so scenery for the next run is drawn
  /// ahead of the truck and the previous run's stops stay behind it.
  bool loop = false;

  /// Completed runs in [loop] mode. Wrapping progress from 1 back to 0 and
  /// bumping this keeps the world continuous (see TruckScenePainter).
  int lap = 0;

  /// Where the scroll position wants the truck (0..1).
  double get target => _target;
  set target(double v) => _target = v.clamp(0.0, 1.0);

  /// Smoothed position along the route (0..1).
  double get progress => _progress;

  /// Signed speed in progress units per second.
  double get velocity => _velocity;

  /// 0 (parked) → 1 (full speed).
  double get speed => (_velocity.abs() / 0.9).clamp(0.0, 1.0);

  /// Seconds since start — for idle engine vibration and light pulses.
  double get time => _time;

  /// Body pitch in radians-ish (nose dips when braking, lifts on throttle).
  double get pitch => _pitch;

  /// Vertical suspension offset of the body, in world units.
  double get bounce => _bounce;

  bool get isMoving => _velocity.abs() > 0.004;

  // ── Interaction ───────────────────────────────────────────────────────────

  double _userYaw = 0;
  double _userPitch = 0;
  bool _dragging = false;
  double _hoverYawTarget = 0, _hoverPitchTarget = 0;
  double _hoverYaw = 0, _hoverPitch = 0;
  double? _pingAge;

  /// Extra camera yaw from dragging + mouse hover (radians).
  double get yawOffset => _userYaw + _hoverYaw;

  /// Extra camera pitch from dragging + mouse hover (radians).
  double get pitchOffset => _userPitch + _hoverPitch;

  /// Seconds since the truck was last tapped, or null.
  double? get pingAge => _pingAge;

  /// 1 right after a tap, fading to 0 — flashes lights and beacon.
  double get pingFlash =>
      _pingAge == null ? 0 : (1 - _pingAge! / 0.6).clamp(0.0, 1.0);

  /// Orbit the camera by a drag delta (logical pixels).
  void dragBy(Offset delta) {
    _dragging = true;
    _userYaw = (_userYaw - delta.dx * 0.006).clamp(-0.6, 0.55);
    _userPitch = (_userPitch + delta.dy * 0.0025).clamp(-0.1, 0.22);
  }

  /// Release the drag; the camera eases back to its scroll-driven angle.
  void endDrag() => _dragging = false;

  /// Mouse position over the hero, normalised to -1..1 (or zero on exit).
  void hover(Offset normalized) {
    _hoverYawTarget = -normalized.dx * 0.16;
    _hoverPitchTarget = normalized.dy * 0.05;
  }

  /// Tap on the truck: horn, light flash and ping rings.
  void ping() => _pingAge = 0;

  /// Places the truck directly on the route without the spring — used by
  /// the page-to-page flight, which animates progress itself.
  void jumpTo(double progress, {double velocity = 0, double time = 0}) {
    _target = _progress = progress.clamp(0.0, 1.0);
    _velocity = velocity;
    _time = time;
    _bounce = math.sin(time * 23) * 0.03 * speed;
    notifyListeners();
  }

  void tick(double dt) {
    dt = dt.clamp(0.0, 1 / 30);
    _time += dt;

    final a = _stiffness * (_target - _progress) - _damping * _velocity;
    _velocity += a * dt;
    _progress += _velocity * dt;
    if ((_target - _progress).abs() < 0.0002 && _velocity.abs() < 0.0005) {
      _progress = _target;
      _velocity = 0;
    }
    _accel += (a - _accel) * math.min(1, dt * 10);

    // Body pitch follows acceleration with a little lag.
    final pitchTarget = (-_accel * 0.0035).clamp(-0.035, 0.035);
    _pitch += (pitchTarget - _pitch) * math.min(1, dt * 7);

    // Road bumps scale with speed; a faint idle shake when parked.
    _bounce =
        math.sin(_time * 23) * 0.035 * speed +
        math.sin(_time * 41 + 1.3) * 0.015 * speed +
        math.sin(_time * 62) * 0.004;

    // Interaction easing.
    final ease = math.min(1.0, dt * 5);
    _hoverYaw += (_hoverYawTarget - _hoverYaw) * ease;
    _hoverPitch += (_hoverPitchTarget - _hoverPitch) * ease;
    if (!_dragging) {
      final back = math.exp(-dt * 1.6);
      _userYaw *= back;
      _userPitch *= back;
    }
    if (_pingAge != null) {
      _pingAge = _pingAge! + dt;
      // A little jolt on the suspension.
      _bounce += math.sin(_pingAge! * 40) * 0.06 * math.exp(-_pingAge! * 6);
      if (_pingAge! > 1.6) _pingAge = null;
    }

    notifyListeners();
  }
}
