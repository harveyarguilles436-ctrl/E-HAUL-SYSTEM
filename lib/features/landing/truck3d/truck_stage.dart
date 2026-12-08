import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/brand_logo.dart';
import 'camera3d.dart';
import 'truck_drive_controller.dart';
import 'truck_hero.dart';
import 'truck_scene_painter.dart';

/// Free-floating, interactive 3D truck scene (no card / background box).
///
/// * Scroll: drives the route and zooms the truck from small to full-width.
/// * Drag sideways (mouse or touch): orbit the camera around the truck.
/// * Hover (desktop): subtle parallax towards the cursor.
/// * Tap / click the truck: dispatch ping — lights flash, rings ripple.
/// * Hotspots: tap or hover to learn which E-Haul module powers each part.
class TruckShowcase extends StatefulWidget {
  const TruckShowcase({super.key, required this.drive, this.bottomInset = 22});

  final TruckDriveController drive;

  /// Space kept free below the telemetry cluster.
  final double bottomInset;

  @override
  State<TruckShowcase> createState() => _TruckShowcaseState();
}

class _TruckShowcaseState extends State<TruckShowcase> {
  ui.Image? _logo = BrandLogoImage.cached;
  bool _interacted = false;
  int? _openHotspot;

  TruckDriveController get _drive => widget.drive;

  @override
  void initState() {
    super.initState();
    if (_logo == null) {
      BrandLogoImage.load().then((img) {
        if (mounted && img != null) setState(() => _logo = img);
      });
    }
  }

  void _markInteracted() {
    if (!_interacted) setState(() => _interacted = true);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final size = Size(c.maxWidth, c.maxHeight);
        return MouseRegion(
          cursor: SystemMouseCursors.grab,
          onHover: (e) => _drive.hover(
            Offset(
              (e.localPosition.dx / size.width) * 2 - 1,
              (e.localPosition.dy / size.height) * 2 - 1,
            ),
          ),
          onExit: (_) => _drive.hover(Offset.zero),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragUpdate: (d) {
              _drive.dragBy(d.delta);
              _markInteracted();
            },
            onHorizontalDragEnd: (_) => _drive.endDrag(),
            onHorizontalDragCancel: _drive.endDrag,
            onTapUp: (d) {
              final layout = TruckSceneLayout.of(size, _drive);
              if (layout
                  .truckBounds(_drive.bounce)
                  .inflate(12)
                  .contains(d.localPosition)) {
                _drive.ping();
                _markInteracted();
              } else if (_openHotspot != null) {
                setState(() => _openHotspot = null);
              }
            },
            child: Stack(
              children: [
                Positioned.fill(
                  child: TruckHero(drive: _drive, logo: _logo),
                ),
                Positioned.fill(child: _overlay(size)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _overlay(Size size) {
    final compact = size.width < 620;
    return AnimatedBuilder(
      animation: _drive,
      builder: (context, _) {
        final layout = TruckSceneLayout.of(size, _drive);
        final cam = layout.camera;
        final p = _drive.progress;
        final pinged = _drive.pingAge != null;
        final load = TruckSceneLayout.loading(p);
        final dump = TruckSceneLayout.dumping(p);
        final route = TruckSceneLayout.route(p);
        String pct(double v) => '${(v * 100).round()}%';
        final (status, active) = pinged
            ? ('DISPATCH PING · HORN', true)
            : dump >= 1
            ? ('DISPOSED · PROCESSED', true)
            : dump > 0
            ? ('TIPPING LOAD · ${pct(dump)}', true)
            : load >= 1 && layout.turn > 0.5
            ? (
                TruckSceneLayout.reversing(p) > 0
                    ? 'REVERSING · TO PIT'
                    : 'ARRIVING · DISPOSAL SITE',
                true,
              )
            : load >= 1 && route <= 1
            ? ('HAULING · TO FACILITY', true)
            : load > 0
            ? ('LOADING WASTE · ${pct(load)}', true)
            : p > 0.01
            ? ('EN ROUTE · PICKUP', true)
            : ('SCROLL TO DISPATCH', false);
        final statusColor = active ? BrandColors.lime : BrandColors.electric;

        // Status tag above the cab.
        final anchor = layout.tagAnchor(p, _drive.bounce);
        const tagW = 220.0;
        final tagLeft = (anchor.dx - tagW / 2)
            .clamp(8.0, math.max(8.0, size.width - tagW - 8))
            .toDouble();
        final tagTop = (anchor.dy - 40)
            .clamp(80.0, size.height - 140)
            .toDouble();

        final hotspotAlpha = ((layout.zoom - 0.15) / 0.3).clamp(0.0, 1.0);

        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Follows the cab with a transform so the tag never re-lays
            // out just because it moved.
            Positioned(
              left: 0,
              top: 0,
              width: tagW,
              child: Transform.translate(
                offset: Offset(tagLeft, tagTop),
                child: IgnorePointer(
                  child: Center(
                    child: _StatusTag(
                      text: status,
                      color: statusColor,
                      glow: math.max(_drive.speed, _drive.pingFlash),
                    ),
                  ),
                ),
              ),
            ),

            // 3D-anchored hotspots.
            if (hotspotAlpha > 0)
              for (final (i, h) in _hotspots.indexed)
                _positionHotspot(
                  i,
                  h,
                  cam.project(
                    V3(h.point.x, h.point.y + _drive.bounce, h.point.z),
                  ),
                  size,
                  hotspotAlpha,
                ),

            // Interaction hint (desktop/tablet only — on phones the
            // headline sits here and the pulsing hotspots carry the cue).
            if (!compact)
              Positioned(
                left: 0,
                right: 0,
                bottom: widget.bottomInset + 16,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 400),
                    opacity: _interacted ? 0 : 1,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        textAlign: TextAlign.center,
                        compact
                            ? 'SWIPE SIDEWAYS TO ROTATE · TAP THE TRUCK'
                            : 'DRAG TO ROTATE  ·  CLICK THE TRUCK  ·  '
                                  'HOVER THE HOTSPOTS',
                        style: AppText.micro(
                          color: BrandColors.textMuted,
                          size: 9.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _positionHotspot(
    int i,
    _HotspotData h,
    Offset at,
    Size size,
    double alpha,
  ) {
    final open = _openHotspot == i;
    final flipLeft = at.dx > size.width * 0.62;
    const cardW = 210.0;
    // Positioned at the origin and moved with a transform each frame, so
    // tracking the truck is a compositing change, not a relayout.
    return Positioned(
      left: 0,
      top: 0,
      width: cardW,
      child: Transform.translate(
        offset: Offset(flipLeft ? at.dx - cardW + 11 : at.dx - 11, at.dy - 11),
        child: Opacity(
          opacity: alpha,
          child: Align(
            alignment: flipLeft ? Alignment.topRight : Alignment.topLeft,
            child: _Hotspot(
              data: h,
              open: open,
              flipLeft: flipLeft,
              onToggle: () {
                _markInteracted();
                setState(() => _openHotspot = open ? null : i);
              },
              onHover: (v) => setState(() => _openHotspot = v ? i : null),
            ),
          ),
        ),
      ),
    );
  }
}

class _HotspotData {
  const _HotspotData(this.point, this.title, this.body, this.color);

  final V3 point;
  final String title;
  final String body;
  final Color color;
}

const _hotspots = <_HotspotData>[
  _HotspotData(
    V3(2.95, 3.35, 0.2),
    'LIVE GPS',
    'Every truck on the dispatch map in real time.',
    BrandColors.lime,
  ),
  _HotspotData(
    V3(-1.3, 3.35, 0.6),
    'DENR MANIFEST',
    'Manifests & certificates filed for each load.',
    BrandColors.electric,
  ),
  _HotspotData(
    V3(3.25, 0.6, 1.4),
    'ODOMETER & FUEL CAM',
    'Driver app captures readings on every trip.',
    BrandColors.lime,
  ),
  _HotspotData(
    V3(-4.3, 1.5, 1.3),
    'TRIP TICKET',
    '4-stage stepper from depot to disposal.',
    BrandColors.electric,
  ),
];

class _Hotspot extends StatelessWidget {
  const _Hotspot({
    required this.data,
    required this.open,
    required this.flipLeft,
    required this.onToggle,
    required this.onHover,
  });

  final _HotspotData data;
  final bool open;
  final bool flipLeft;
  final VoidCallback onToggle;
  final ValueChanged<bool> onHover;

  @override
  Widget build(BuildContext context) {
    final dot = _PulseDot(color: data.color);
    final card = AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      child: open
          ? Container(
              width: 180,
              margin: EdgeInsets.only(
                left: flipLeft ? 0 : 8,
                right: flipLeft ? 8 : 0,
              ),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: BrandColors.ink.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: data.color.withValues(alpha: 0.7)),
                boxShadow: [
                  BoxShadow(
                    color: data.color.withValues(alpha: 0.25),
                    blurRadius: 18,
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    data.title,
                    style: AppText.micro(color: data.color, size: 9.5),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    data.body,
                    style: AppText.body(
                      color: Colors.white,
                      size: 12.5,
                    ).copyWith(height: 1.35),
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(),
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onToggle,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: flipLeft ? [card, dot] : [dot, card],
        ),
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot({required this.color});

  final Color color;

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The expanding ring is painted straight from the controller
    // (repaint only — no rebuild or relayout per frame); same geometry as
    // a circle Container with a 2px inside border.
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: 22,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _PulseRingPainter(_c, widget.color)),
            ),
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: widget.color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PulseRingPainter extends CustomPainter {
  _PulseRingPainter(this.t, this.color) : super(repaint: t);

  final Animation<double> t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    // The old Container was capped by the 22px box it sat in.
    final d = math.min(10 + 14 * v, size.shortestSide);
    canvas.drawCircle(
      size.center(Offset.zero),
      d / 2 - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color.withValues(alpha: 1 - v),
    );
  }

  @override
  bool shouldRepaint(covariant _PulseRingPainter old) =>
      old.color != color || old.t != t;
}

/// Speed / route chips + the 4-stage route stepper in one glass panel.
class _StatusTag extends StatelessWidget {
  const _StatusTag({
    required this.text,
    required this.color,
    required this.glow,
  });

  final String text;
  final Color color;
  final double glow;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: BrandColors.ink.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color.withValues(alpha: 0.85)),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.25 + 0.4 * glow),
                blurRadius: 12 + 16 * glow,
              ),
            ],
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Text(
              text,
              key: ValueKey(text),
              maxLines: 1,
              style: AppText.micro(color: color, size: 9.5),
            ),
          ),
        ),
        Container(width: 1.4, height: 12, color: color.withValues(alpha: 0.7)),
      ],
    );
  }
}
