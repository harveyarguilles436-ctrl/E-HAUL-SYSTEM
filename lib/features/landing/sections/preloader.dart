import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/brand_logo.dart';
import '../data/landing_content.dart';
import '../painters/ripple_ring_painter.dart';

/// Dark brand intro: logo + tagline surrounded by animated ripple rings.
///
/// [progress] (0→1) is the loading timeline owned by the parent shell;
/// [exit] (0→1) plays while the preloader is being revealed away.
class Preloader extends StatefulWidget {
  const Preloader({
    super.key,
    required this.progress,
    required this.exit,
    this.onSkip,
  });

  final Animation<double> progress;
  final Animation<double> exit;
  final VoidCallback? onSkip;

  @override
  State<Preloader> createState() => _PreloaderState();
}

class _PreloaderState extends State<Preloader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final ring = (size.shortestSide * 0.85).clamp(260.0, 560.0);
    final pad = Breakpoints.gutter(size.width);

    return GestureDetector(
      onTap: widget.onSkip,
      child: ColoredBox(
        color: BrandColors.ink,
        child: AnimatedBuilder(
          animation: Listenable.merge([widget.progress, widget.exit]),
          builder: (context, _) {
            final p = Curves.easeInOut.transform(widget.progress.value);
            final e = Curves.easeInCubic.transform(widget.exit.value);
            final intro = Curves.easeOutCubic.transform(
              (widget.progress.value / 0.35).clamp(0.0, 1.0),
            );
            return Stack(
              children: [
                // Ripple ring + logo, scaled up as it exits.
                Center(
                  child: Transform.scale(
                    scale: 0.9 + 0.1 * intro + e * 0.6,
                    child: Opacity(
                      opacity: (1 - e).clamp(0.0, 1.0),
                      child: SizedBox.square(
                        dimension: ring,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: RippleRingPainter(
                                  loop: _loop,
                                  progress: p,
                                ),
                              ),
                            ),
                            Opacity(
                              opacity: intro,
                              child: BrandLogoMark(size: ring * 0.26),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // Company name + tagline.
                Align(
                  alignment: const Alignment(0, 0.78),
                  child: Opacity(
                    opacity: (intro * (1 - e * 2)).clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0, 24 * (1 - intro)),
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: pad),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                LandingContent.company,
                                style: AppText.heading(
                                  28,
                                  color: BrandColors.white,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '"${LandingContent.tagline}"',
                                style: AppText.micro(
                                  color: BrandColors.lime,
                                  size: 13,
                                  weight: FontWeight.w800,
                                ).copyWith(letterSpacing: 6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // Corner micro-metadata.
                Positioned(
                  left: pad,
                  top: pad * 0.6 + 8,
                  child: Text(
                    LandingContent.system,
                    style: AppText.micro(
                      color: BrandColors.textOnDarkMuted,
                      size: 10,
                    ),
                  ),
                ),
                Positioned(
                  right: pad,
                  top: pad * 0.6 + 8,
                  child: Text(
                    'SMART ECO-HAULING',
                    style: AppText.micro(
                      color: BrandColors.textOnDarkMuted,
                      size: 10,
                    ),
                  ),
                ),
                Positioned(
                  left: pad,
                  right: pad,
                  bottom: pad * 0.6 + 8,
                  child: Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: p,
                            minHeight: 2,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.08,
                            ),
                            valueColor: const AlwaysStoppedAnimation(
                              BrandColors.lime,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Text(
                        '${(p * 100).round().toString().padLeft(3, '0')}%',
                        style: AppText.micro(color: BrandColors.white),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Clips away an expanding circle so the page underneath is revealed.
class RevealHoleClipper extends CustomClipper<Path> {
  RevealHoleClipper(this.t);

  final double t;

  @override
  Path getClip(Size size) {
    final radius = size.longestSide * 0.75 * t;
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(
        Rect.fromCircle(center: size.center(Offset.zero), radius: radius),
      );
  }

  @override
  bool shouldReclip(covariant RevealHoleClipper old) => old.t != t;
}
