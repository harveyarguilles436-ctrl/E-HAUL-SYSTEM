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
        final arrived = p > 0.985 && !_drive.isMoving;
        final status = pinged
            ? 'DISPATCH PING · HORN'
            : arrived
            ? 'ARRIVED · DISPOSAL'
            : _drive.isMoving || p > 0.01
            ? 'DISPATCH ACTIVE'
            : 'SCROLL TO DISPATCH';
        final statusColor = pinged || arrived || _drive.isMoving
            ? BrandColors.lime
            : BrandColors.electric;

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
            Positioned(
              left: tagLeft,
              top: tagTop,
              width: tagW,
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
                bottom: widget.bottomInset + (compact ? 92 : 76),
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

            // Telemetry cluster.
            Positioned(
              left: 0,
              right: 0,
              bottom: widget.bottomInset,
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: math.min(640, size.width - 32),
                  ),
                  child: _TelemetryCluster(drive: _drive, compact: compact),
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
    return Positioned(
      left: flipLeft ? at.dx - cardW + 11 : at.dx - 11,
      top: at.dy - 11,
      width: cardW,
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
    return SizedBox.square(
      dimension: 22,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 10 + 14 * _c.value,
              height: 10 + 14 * _c.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: widget.color.withValues(alpha: 1 - _c.value),
                  width: 2,
                ),
              ),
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

/// Speed / route chips + the 4-stage route stepper in one glass panel.
class _TelemetryCluster extends StatelessWidget {
  const _TelemetryCluster({required this.drive, required this.compact});

  final TruckDriveController drive;
  final bool compact;

  static const _stages = ['DEPOT', 'PICKUP', 'TRANSFER', 'DISPOSAL'];

  @override
  Widget build(BuildContext context) {
    final p = drive.progress;
    final kmh = (drive.velocity.abs() * 95).clamp(0, 88).round();
    final pulse = (math.sin(drive.time * 6) + 1) / 2;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, compact ? 12 : 14),
      decoration: BoxDecoration(
        color: BrandColors.ink.withValues(alpha: 0.86),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: BrandColors.ink.withValues(alpha: 0.25),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _Dot(color: BrandColors.lime, alpha: 0.5 + 0.5 * pulse),
              const SizedBox(width: 8),
              Text(
                'LIVE ROUTE',
                style: AppText.micro(color: Colors.white, size: 9.5),
              ),
              const SizedBox(width: 8),
              Text(
                '${(p * 100).round().toString().padLeft(3, '0')}%',
                style: AppText.micro(color: BrandColors.lime, size: 9.5),
              ),
              const Spacer(),
              const _Dot(color: BrandColors.electric),
              const SizedBox(width: 8),
              if (!compact) ...[
                Text(
                  'E-HAUL FLEET',
                  style: AppText.micro(color: Colors.white, size: 9.5),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                '$kmh KM/H',
                style: AppText.micro(color: BrandColors.lime, size: 9.5),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                Expanded(
                  child: _StageStep(
                    label: _stages[i],
                    fill: i == 0 ? 1 : ((p - (i - 1) / 3) * 3).clamp(0.0, 1.0),
                    compact: compact,
                  ),
                ),
                if (i < 3) SizedBox(width: compact ? 6 : 10),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, this.alpha = 1});

  final Color color;
  final double alpha;

  @override
  Widget build(BuildContext context) => Container(
    width: 7,
    height: 7,
    decoration: BoxDecoration(
      color: color.withValues(alpha: alpha),
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 6),
      ],
    ),
  );
}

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

class _StageStep extends StatelessWidget {
  const _StageStep({
    required this.label,
    required this.fill,
    required this.compact,
  });

  final String label;
  final double fill;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final done = fill >= 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.clip,
          style: AppText.micro(
            color: done ? BrandColors.lime : BrandColors.textOnDarkMuted,
            size: compact ? 7.5 : 9,
          ),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: SizedBox(
            height: 3,
            width: double.infinity,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: fill,
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [BrandColors.electric, BrandColors.lime],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
