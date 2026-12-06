import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/glide_text.dart';
import '../../landing/painters/light_grid_painter.dart';
import '../../landing/truck3d/truck_drive_controller.dart';
import '../../landing/truck3d/truck_hero.dart';

/// Light brand panel beside the sign-in form: headline plus the same 3D
/// truck as the landing page, running the whole job on a loop: drive to
/// the pickup, load the waste, haul it, tip it into the disposal pit, then
/// drive straight on to the next pickup without a cut.
/// Drag to rotate it, click it to flash the lights.
class LoginShowcase extends StatefulWidget {
  const LoginShowcase({super.key, this.occluder});

  /// The form panel; the truck never paints over it while flying in/out.
  final GlobalKey? occluder;

  @override
  State<LoginShowcase> createState() => _LoginShowcaseState();
}

class _LoginShowcaseState extends State<LoginShowcase>
    with SingleTickerProviderStateMixin {
  final TruckDriveController _drive = TruckDriveController(initial: 0.55);
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;

  /// Seconds for one pass over the full route (pickup → load → haul → dump).
  static const double _driveSecs = 20;

  /// Short rest at the pit with the bed back down before driving on.
  static const double _holdSecs = 1.2;

  /// Loop clock; starts where the controller starts so there is no lurch.
  double _clock = 0.55 * _driveSecs;
  ui.Image? _logo = BrandLogoImage.cached;

  @override
  void initState() {
    super.initState();
    _drive.loop = true;
    _ticker.start();
    if (_logo == null) {
      BrandLogoImage.load().then((img) {
        if (mounted && img != null) setState(() => _logo = img);
      });
    }
  }

  void _onTick(Duration elapsed) {
    // Cap dt so a backgrounded tab doesn't skip the whole job at once.
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.1);
    _last = elapsed;
    _clock += dt;
    if (_clock >= _driveSecs + _holdSecs) {
      // Seamless loop: the pit we just emptied into becomes the start of
      // the next run, so the truck simply drives on to the next pickup.
      _clock -= _driveSecs + _holdSecs;
      _drive.lap++;
      _drive.jumpTo(0, time: _drive.time);
    }
    _drive.target = (_clock / _driveSecs).clamp(0.0, 1.0);
    _drive.tick(dt);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _drive.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final size = Size(c.maxWidth, c.maxHeight);
        final pad = c.maxWidth < 700 ? 32.0 : 56.0;
        // Everything except the truck fades in with the page transition;
        // the truck itself arrives as a Hero from the landing page.
        final route =
            ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation;
        final fade = route.drive(
          CurveTween(curve: const Interval(0.3, 1, curve: Curves.easeOut)),
        );
        return Stack(
          children: [
            Positioned.fill(
              child: FadeTransition(
                opacity: fade,
                child: ColoredBox(
                  color: BrandColors.offWhite,
                  child: CustomPaint(painter: LightGridPainter()),
                ),
              ),
            ),
            // Truck.
            Positioned.fill(
              top: size.height * 0.3,
              bottom: pad * 0.8 + 44,
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                onHover: (e) => _drive.hover(
                  Offset(
                    e.localPosition.dx / size.width * 2 - 1,
                    e.localPosition.dy / size.height * 2 - 1,
                  ),
                ),
                onExit: (_) => _drive.hover(Offset.zero),
                child: GestureDetector(
                  onHorizontalDragUpdate: (d) => _drive.dragBy(d.delta),
                  onHorizontalDragEnd: (_) => _drive.endDrag(),
                  onTap: _drive.ping,
                  child: TruckHero(
                    drive: _drive,
                    logo: _logo,
                    occluder: widget.occluder,
                  ),
                ),
              ),
            ),
            // Headline.
            Positioned(
              left: pad,
              right: pad,
              top: pad,
              child: IgnorePointer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FadeTransition(
                      opacity: fade,
                      child: Text(
                        'E-HAUL-SYSTEM',
                        style: AppText.micro(color: BrandColors.leaf),
                      ),
                    ),
                    const SizedBox(height: 18),
                    // These two lines glide in from the landing page's
                    // giant headline (and back) — see GlideText.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GlideText(
                            tag: GlideTags.weTransport,
                            text: 'WE TRANSPORT',
                            style: AppText.display(84),
                            occluder: widget.occluder,
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GlideText(
                                tag: GlideTags.solutions,
                                text: 'SOLUTIONS',
                                style: AppText.display(
                                  84,
                                  color: BrandColors.royal,
                                ),
                                occluder: widget.occluder,
                              ),
                              FadeTransition(
                                opacity: fade,
                                child: Text(
                                  '.',
                                  style: AppText.display(
                                    84,
                                    color: BrandColors.lime,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Footer stats.
            Positioned(
              left: pad,
              right: pad,
              bottom: pad * 0.8,
              child: IgnorePointer(
                child: FadeTransition(
                  opacity: fade,
                  child: Wrap(
                    spacing: 28,
                    runSpacing: 12,
                    children: const [
                      _Stat(value: 'LIVE', label: 'GPS TRACKING'),
                      _Stat(value: 'DENR', label: 'COMPLIANT MANIFESTS'),
                      _Stat(value: '24/7', label: 'DISPATCH'),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            color: BrandColors.lime,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 10),
        Text(value, style: AppText.heading(16)),
        const SizedBox(width: 8),
        Text(
          label,
          style: AppText.micro(color: BrandColors.textMuted, size: 9),
        ),
      ],
    );
  }
}
