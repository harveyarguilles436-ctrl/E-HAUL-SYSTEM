import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/interactive.dart';
import '../../../core/widgets/hover_builder.dart';
import '../../../core/widgets/scroll_progress_builder.dart';
import '../../../core/widgets/section_label.dart';
import '../data/landing_content.dart';

/// Dark "Operations & Impact" track.
///
/// The section is pinned while you scroll through it and the vertical scroll
/// is converted into horizontal card movement. Horizontal drags (mouse or
/// touch) are converted back into page scroll, so wheel, trackpad, scrollbar,
/// drag and swipe all drive the same track.
class OperationsTrackSection extends StatelessWidget {
  const OperationsTrackSection({super.key, required this.scrollController});

  final ScrollController scrollController;

  static const _gap = 24.0;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final vh = size.height;
    final g = Breakpoints.gutter(w);
    final mobile = Breakpoints.isMobile(w);
    final steps = LandingContent.operations;

    final cardW = mobile ? w * 0.8 : math.min(460.0, w * 0.36);
    final introW = mobile ? 0.0 : math.min(380.0, w * 0.3);
    final trackW =
        g +
        (mobile ? 0 : introW + _gap * 2) +
        steps.length * cardW +
        (steps.length - 1) * _gap +
        g;
    final overflow = math.max(0.0, trackW - w);
    final pinnedH = math.max(vh, 600.0);

    return ScrollProgressBuilder(
      controller: scrollController,
      builder: (context, s) {
        final pinned = (-s.top).clamp(0.0, overflow);
        final p = overflow == 0 ? 0.0 : pinned / overflow;
        return GestureDetector(
          onHorizontalDragUpdate: (d) => _dragBy(-d.delta.dx),
          onHorizontalDragEnd: (d) => _fling(-d.velocity.pixelsPerSecond.dx),
          child: SizedBox(
            height: pinnedH + overflow,
            child: ColoredBox(
              color: BrandColors.ink,
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: pinnedH,
                    // Pinned via transform: no relayout while scrolling.
                    child: Transform.translate(
                      offset: Offset(0, pinned),
                      child: _PinnedTrack(
                        progress: p,
                        overflow: overflow,
                        trackW: trackW,
                        cardW: cardW,
                        introW: introW,
                        gutter: g,
                        mobile: mobile,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _dragBy(double dy) {
    if (!scrollController.hasClients) return;
    final pos = scrollController.position;
    scrollController.jumpTo(
      (pos.pixels + dy).clamp(pos.minScrollExtent, pos.maxScrollExtent),
    );
  }

  void _fling(double velocity) {
    if (!scrollController.hasClients || velocity.abs() < 50) return;
    final pos = scrollController.position;
    scrollController.animateTo(
      (pos.pixels + velocity * 0.35).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
    );
  }
}

class _PinnedTrack extends StatelessWidget {
  const _PinnedTrack({
    required this.progress,
    required this.overflow,
    required this.trackW,
    required this.cardW,
    required this.introW,
    required this.gutter,
    required this.mobile,
  });

  final double progress;
  final double overflow;
  final double trackW;
  final double cardW;
  final double introW;
  final double gutter;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final steps = LandingContent.operations;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final h = c.maxHeight;
        final cardH = (h * (mobile ? 0.5 : 0.52)).clamp(340.0, 470.0);
        final markFs = h * 0.2;
        final active = (progress * (steps.length - 1)).round().clamp(
          0,
          steps.length - 1,
        );

        return Stack(
          children: [
            // Oversized parallax watermark.
            Positioned(
              left: 0,
              right: 0,
              top: h * 0.14,
              child: IgnorePointer(
                child: Column(
                  children: [
                    _Watermark(
                      text: 'WE TRANSPORT SOLUTIONS • ZERO LANDFILL • ',
                      fontSize: markFs,
                      dx: -progress * w * 0.45,
                    ),
                    _Watermark(
                      text: 'SMART HAULING • WE TRANSPORT SOLUTIONS • ',
                      fontSize: markFs,
                      dx: -w * 0.6 + progress * w * 0.45,
                      outline: true,
                    ),
                  ],
                ),
              ),
            ),

            // Header.
            Positioned(
              left: gutter,
              right: gutter,
              top: mobile ? 96 : 110,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionLabel(
                          index: '02',
                          label: 'OPERATIONS & IMPACT',
                          onDark: true,
                        ),
                        if (mobile) ...[
                          const SizedBox(height: 14),
                          Text(
                            'HOW WE MOVE\nWASTE, SMARTER.',
                            style: AppText.heading(30, color: Colors.white),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '0${active + 1}',
                          style: AppText.heading(
                            mobile ? 26 : 34,
                            color: BrandColors.lime,
                          ),
                        ),
                        TextSpan(
                          text: ' / 0${steps.length}',
                          style: AppText.heading(
                            mobile ? 16 : 20,
                            color: BrandColors.textOnDarkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Horizontal track.
            Positioned(
              left: 0,
              top: (h - cardH) / 2 + (mobile ? 50 : 30),
              height: cardH,
              width: w,
              child: OverflowBox(
                alignment: Alignment.centerLeft,
                minWidth: trackW,
                maxWidth: trackW,
                child: Transform.translate(
                  offset: Offset(-progress * overflow, 0),
                  child: Row(
                    children: [
                      SizedBox(width: gutter),
                      if (!mobile) ...[
                        SizedBox(width: introW, child: const _TrackIntro()),
                        const SizedBox(width: OperationsTrackSection._gap * 2),
                      ],
                      for (final (i, step) in steps.indexed) ...[
                        SizedBox(
                          width: cardW,
                          height: cardH,
                          child: TiltOnHover(
                            child: _OperationCard(
                              step: step,
                              highlight: i == active,
                              accent: i.isEven
                                  ? BrandColors.lime
                                  : BrandColors.electric,
                            ),
                          ),
                        ),
                        if (i < steps.length - 1)
                          const SizedBox(width: OperationsTrackSection._gap),
                      ],
                      SizedBox(width: gutter),
                    ],
                  ),
                ),
              ),
            ),

            // Progress + hint.
            Positioned(
              left: gutter,
              right: gutter,
              bottom: 36,
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 2,
                      color: Colors.white.withValues(alpha: 0.1),
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: progress.clamp(0.02, 1.0),
                        child: Container(color: BrandColors.lime),
                      ),
                    ),
                  ),
                  const SizedBox(width: 18),
                  // Icon instead of a "→" glyph: the default web font lacks
                  // it, which made the browser fetch a symbol font and
                  // re-lay out the page while it was first animating.
                  Text(
                    mobile ? 'SWIPE' : 'SCROLL OR DRAG',
                    style: AppText.micro(
                      color: BrandColors.textOnDarkMuted,
                      size: 10,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    size: 13,
                    color: BrandColors.textOnDarkMuted,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Watermark extends StatelessWidget {
  const _Watermark({
    required this.text,
    required this.fontSize,
    required this.dx,
    this.outline = false,
  });

  final String text;
  final double fontSize;
  final double dx;
  final bool outline;

  @override
  Widget build(BuildContext context) {
    final style = outline
        ? AppText.displayOutline(
            fontSize,
            color: Colors.white.withValues(alpha: 0.07),
            stroke: 1.5,
          )
        : AppText.display(
            fontSize,
            color: Colors.white.withValues(alpha: 0.045),
          );
    return SizedBox(
      height: fontSize * 0.95,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.centerLeft,
          maxWidth: double.infinity,
          child: Transform.translate(
            offset: Offset(dx, 0),
            child: Text(text * 2, maxLines: 1, softWrap: false, style: style),
          ),
        ),
      ),
    );
  }
}

class _TrackIntro extends StatelessWidget {
  const _TrackIntro();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Shrinks on short windows instead of overflowing.
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'HOW WE\nMOVE WASTE,\nSMARTER.',
              style: AppText.display(
                54,
                color: Colors.white,
              ).copyWith(height: 0.95),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Four connected operations — from the first request to the final '
          'certificate — running on E-HAUL-SYSTEM.',
          style: AppText.body(color: BrandColors.textOnDarkMuted, size: 15),
        ),
      ],
    );
  }
}

class _OperationCard extends StatelessWidget {
  const _OperationCard({
    required this.step,
    required this.highlight,
    required this.accent,
  });

  final OperationStep step;
  final bool highlight;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(
      cursor: SystemMouseCursors.grab,
      onTap: () {},
      builder: (context, hovered) {
        final on = hovered || highlight;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, hovered ? -10 : 0, 0),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: BrandColors.inkRaised,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: on
                  ? accent.withValues(alpha: 0.7)
                  : Colors.white.withValues(alpha: 0.07),
              width: 1.2,
            ),
            boxShadow: [
              if (on)
                BoxShadow(
                  color: accent.withValues(alpha: 0.15),
                  blurRadius: 40,
                  offset: const Offset(0, 20),
                ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(step.number, style: AppText.display(56, color: accent)),
                  const Spacer(),
                  AnimatedRotation(
                    turns: hovered ? 0.125 : 0,
                    duration: const Duration(milliseconds: 350),
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.15),
                        ),
                      ),
                      child: Icon(step.icon, color: Colors.white, size: 24),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(step.title, style: AppText.heading(28, color: Colors.white)),
              const SizedBox(height: 12),
              Text(
                step.body,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: AppText.body(
                  color: BrandColors.textOnDarkMuted,
                  size: 14.5,
                ),
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${step.metric}  ',
                        style: AppText.micro(color: accent, size: 10.5),
                      ),
                      TextSpan(
                        text: step.metricLabel.toUpperCase(),
                        style: AppText.micro(color: Colors.white70, size: 9.5),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
