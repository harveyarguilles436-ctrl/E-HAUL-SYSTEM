import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/glide_text.dart';
import '../../../core/widgets/pill_button.dart';
import '../data/landing_content.dart';
import '../painters/light_grid_painter.dart';
import '../truck3d/truck_drive_controller.dart';
import '../truck3d/truck_stage.dart';

/// Light editorial hero with the scroll-driven 3D dispatch truck.
///
/// The hero is taller than the screen and its content stays pinned while
/// the first [_driveFactor] × viewport of scrolling happens. That scroll
/// distance is mapped to the truck's route progress (0 → 1); a damped
/// spring ([TruckDriveController]) turns it into smooth driving.
class HeroSection extends StatefulWidget {
  const HeroSection({
    super.key,
    required this.scrollController,
    required this.introDone,
    this.warming,
    required this.onAction,
  });

  final ScrollController scrollController;
  final ValueListenable<bool> introDone;

  /// While non-null, the entrance is held at this value so that state is
  /// rendered once behind the opening curtain (pre-warming text, layers and
  /// shaders); when it turns null the entrance resets to its start, ready
  /// to play.
  final ValueListenable<double?>? warming;
  final ValueChanged<LandingAction> onAction;

  @override
  State<HeroSection> createState() => _HeroSectionState();
}

class _HeroSectionState extends State<HeroSection>
    with TickerProviderStateMixin {
  static const _driveFactor = 1.2;

  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  final TruckDriveController _drive = TruckDriveController();
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;

  /// Scroll distance the truck needs to complete its route.
  double _driveDistance = 1;

  /// Total height of the hero (pinned area + drive distance).
  double _total = 1;

  @override
  void initState() {
    super.initState();
    widget.introDone.addListener(_maybePlay);
    widget.warming?.addListener(_onWarming);
    _onWarming();
    _maybePlay();
    _ticker.start();
  }

  void _onWarming() {
    if (_entrance.isAnimating || widget.introDone.value) return;
    _entrance.value = widget.warming?.value ?? 0;
  }

  void _maybePlay() {
    // Intro replayed: back to the start of the entrance.
    if (!widget.introDone.value && widget.warming?.value == null) {
      _entrance.stop();
      _entrance.value = 0;
      return;
    }
    if (widget.introDone.value &&
        !_entrance.isAnimating &&
        _entrance.value == 0) {
      _entrance.forward();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final offset = widget.scrollController.hasClients
        ? widget.scrollController.offset
        : 0;
    if (offset > _total + 200) return; // off-screen: stop repainting
    _drive.target = offset / _driveDistance;
    _drive.tick(dt);
  }

  @override
  void dispose() {
    widget.introDone.removeListener(_maybePlay);
    widget.warming?.removeListener(_onWarming);
    _ticker.dispose();
    _entrance.dispose();
    _drive.dispose();
    super.dispose();
  }

  double _e(double begin, double end) => Interval(
    begin,
    end,
    curve: Curves.easeOutQuart,
  ).transform(_entrance.value);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final vh = MediaQuery.sizeOf(context).height;
        final mobile = Breakpoints.isMobile(w);
        final h = mobile ? math.max(vh, 640.0) : vh.clamp(640.0, 1100.0);
        _driveDistance = h * _driveFactor;
        _total = h + _driveDistance;

        return SizedBox(
          height: _total,
          child: AnimatedBuilder(
            animation: Listenable.merge([_entrance, widget.scrollController]),
            builder: (context, child) {
              final offset = widget.scrollController.hasClients
                  ? widget.scrollController.offset
                  : 0.0;
              final pinned = offset.clamp(0.0, _driveDistance);
              return Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: h,
                    // Pinned with a transform (composited) instead of
                    // changing `top`, so scrolling never re-lays out the
                    // hero — same position on screen.
                    child: Transform.translate(
                      offset: Offset(0, pinned),
                      // Hint/hotspot pulses pause while the hero is off
                      // screen; they resume where they were on return.
                      child: TickerMode(
                        enabled: offset < _total + 200,
                        // The truck only flies to the login page while the
                        // hero is on screen; further down it just fades.
                        child: HeroMode(
                          enabled: offset < _total - h * 0.4,
                          child: child!,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
            child: AnimatedBuilder(
              animation: _entrance,
              builder: (context, _) => _composition(w, h, mobile),
            ),
          ),
        );
      },
    );
  }

  /// The 3D truck stage, built once and reused: the entrance animation
  /// rebuilds the hero every frame, but only the fade and slide around the
  /// truck change — reusing the same widget lets Flutter skip rebuilding
  /// the whole stage (it repaints itself from the drive controller).
  Widget? _showcase;
  bool? _showcaseMobile;

  Widget _showcaseFor(bool mobile) {
    if (_showcase == null || _showcaseMobile != mobile) {
      _showcaseMobile = mobile;
      _showcase = RepaintBoundary(
        child: TruckShowcase(drive: _drive, bottomInset: mobile ? 92 : 22),
      );
    }
    return _showcase!;
  }

  Widget _composition(double w, double h, bool mobile) {
    final g = Breakpoints.gutter(w);
    final fs1 = mobile ? w * 0.15 : math.min(w * 0.108, 230.0);
    final fs2 = fs1 * 1.2;
    final top1 = mobile ? 96.0 : 104.0;
    final top2 = h - fs2 * (mobile ? 1.9 : 1.05) - (mobile ? 120 : 30);

    final line1In = _e(0.0, 0.55);
    final line2In = _e(0.12, 0.7);
    final sceneIn = _e(0.25, 0.95);
    final metaIn = _e(0.55, 1.0);

    // Headlines part ways as the truck grows to fill the screen.
    Widget headline(
      Object tag,
      String text,
      double fs,
      double top,
      double inT,
      double dir,
      TextStyle style,
    ) {
      return Positioned(
        left: 0,
        right: 0,
        top: top,
        height: fs * 0.95,
        child: IgnorePointer(
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _drive,
              builder: (context, child) {
                final z = Curves.easeInOutCubic.transform(_drive.progress);
                // Fade fully out over the first stretch of scrolling (as
                // the truck starts to grow), with a soft ease at both ends.
                final fade = Curves.easeInOut.transform(
                  ((_drive.progress - 0.02) / 0.3).clamp(0.0, 1.0),
                );
                return Opacity(
                  opacity: 1 - fade,
                  child: Transform.translate(
                    offset: Offset(
                      dir * z * w * 0.18,
                      fs * (1 - inT) + dir * z * fs * 0.25,
                    ),
                    child: child,
                  ),
                );
              },
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: g * 0.5),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: GlideText(tag: tag, text: text, style: style),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final sideW = math.min(260.0, w * 0.2);
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned.fill(child: CustomPaint(painter: LightGridPainter())),
        headline(
          GlideTags.weTransport,
          'WE TRANSPORT',
          fs1,
          top1,
          line1In,
          -1,
          AppText.display(fs1),
        ),
        headline(
          GlideTags.solutions,
          'SOLUTIONS',
          fs2,
          top2,
          line2In,
          1,
          AppText.display(fs2, color: BrandColors.royal),
        ),

        // Free-floating interactive 3D truck — no card behind it.
        Positioned.fill(
          child: Opacity(
            opacity: sceneIn,
            child: Transform.translate(
              offset: Offset(0, 60 * (1 - sceneIn)),
              child: _showcaseFor(mobile),
            ),
          ),
        ),

        // Side metadata fades out as the truck takes over.
        if (!mobile && w >= 1100) ...[
          Positioned(
            left: g,
            top: top1 + fs1 + 24,
            width: sideW,
            child: _FadeWithDrive(
              drive: _drive,
              base: metaIn,
              child: const _MetaBlock(
                lines: [LandingContent.company, '• SMART ECO-HAULING SYSTEM'],
                body: 'Scroll to dispatch, drag to rotate, click the truck.',
              ),
            ),
          ),
          Positioned(
            right: g,
            top: top1 + fs1 + 24,
            width: sideW,
            child: _FadeWithDrive(
              drive: _drive,
              base: metaIn,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '(EST.) E-HAUL-SYSTEM',
                    textAlign: TextAlign.right,
                    style: AppText.micro(
                      color: BrandColors.textMuted,
                      size: 10,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'DISPATCH · FLEET · DENR',
                    textAlign: TextAlign.right,
                    style: AppText.micro(size: 10),
                  ),
                  const SizedBox(height: 22),
                  PillButton(
                    label: 'EXPLORE SYSTEM',
                    showArrow: true,
                    onPressed: () =>
                        widget.onAction(LandingAction.exploreSystem),
                  ),
                ],
              ),
            ),
          ),
        ],

        if (mobile)
          Positioned(
            left: g,
            right: g,
            bottom: 28,
            child: Opacity(
              opacity: metaIn,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(
                      '${LandingContent.company}\nSMART ECO-HAULING SYSTEM',
                      style: AppText.micro(
                        color: BrandColors.textMuted,
                        size: 8.5,
                      ),
                    ),
                  ),
                  PillButton(
                    label: 'EXPLORE',
                    showArrow: true,
                    compact: true,
                    onPressed: () =>
                        widget.onAction(LandingAction.exploreSystem),
                  ),
                ],
              ),
            ),
          )
        else ...[
          Positioned(
            left: g,
            bottom: 26,
            child: _FadeWithDrive(
              drive: _drive,
              base: metaIn,
              child: Text(
                '© ${LandingContent.company}',
                style: AppText.micro(color: BrandColors.textMuted, size: 10),
              ),
            ),
          ),
          Positioned(
            right: g,
            bottom: 22,
            child: _FadeWithDrive(
              drive: _drive,
              base: metaIn,
              child: const _ScrollCue(),
            ),
          ),
        ],
      ],
    );
  }
}

/// Fades its child out over the first third of the drive.
class _FadeWithDrive extends StatelessWidget {
  const _FadeWithDrive({
    required this.drive,
    required this.base,
    required this.child,
  });

  final TruckDriveController drive;
  final double base;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: drive,
      builder: (context, child) {
        final o = base * (1 - drive.progress * 3).clamp(0.0, 1.0);
        return IgnorePointer(
          ignoring: o < 0.05,
          child: Opacity(opacity: o, child: child),
        );
      },
      child: child,
    );
  }
}

class _MetaBlock extends StatelessWidget {
  const _MetaBlock({required this.lines, this.body});

  final List<String> lines;
  final String? body;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, l) in lines.indexed) ...[
          Text(
            l,
            style: AppText.micro(
              size: 10,
              color: i == 0 ? BrandColors.ink : BrandColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
        ],
        if (body != null) ...[
          const SizedBox(height: 16),
          Text(body!, style: AppText.body(size: 14)),
        ],
      ],
    );
  }
}

class _ScrollCue extends StatefulWidget {
  const _ScrollCue();

  @override
  State<_ScrollCue> createState() => _ScrollCueState();
}

class _ScrollCueState extends State<_ScrollCue>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'SCROLL TO DISPATCH',
          style: AppText.micro(color: BrandColors.textMuted, size: 10),
        ),
        const SizedBox(width: 8),
        AnimatedBuilder(
          animation: _c,
          builder: (_, child) => Transform.translate(
            offset: Offset(0, 4 * Curves.easeInOut.transform(_c.value)),
            child: child,
          ),
          child: const Icon(
            Icons.south_rounded,
            size: 16,
            color: BrandColors.royal,
          ),
        ),
      ],
    );
  }
}
