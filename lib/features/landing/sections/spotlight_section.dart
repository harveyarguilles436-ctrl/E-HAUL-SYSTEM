import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/interactive.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/scroll_progress_builder.dart';
import '../../../core/widgets/section_label.dart';
import '../data/landing_content.dart';

/// "ABOUT EXPRESS WASTE": a centred visual card that expands on scroll (or
/// hover) into a full-width dark showcase block — the light→dark transition.
class SpotlightSection extends StatefulWidget {
  const SpotlightSection({
    super.key,
    required this.scrollController,
    required this.onAction,
  });

  final ScrollController scrollController;
  final ValueChanged<LandingAction> onAction;

  @override
  State<SpotlightSection> createState() => _SpotlightSectionState();
}

class _SpotlightSectionState extends State<SpotlightSection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hover = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void dispose() {
    _hover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final g = Breakpoints.gutter(width);
    final mobile = Breakpoints.isMobile(width);

    return ColoredBox(
      color: BrandColors.offWhite,
      child: Column(
        children: [
          // Light intro statement.
          Padding(
            padding: EdgeInsets.fromLTRB(g, mobile ? 72 : 120, g, 56),
            child: _Intro(mobile: mobile),
          ),
          // Expanding card.
          ScrollProgressBuilder(
            controller: widget.scrollController,
            builder: (context, s) {
              final scrollT =
                  ((s.viewport * 0.92 - s.top) / (s.viewport * 0.62)).clamp(
                    0.0,
                    1.0,
                  );
              return AnimatedBuilder(
                animation: _hover,
                builder: (context, _) {
                  final hoverT = Curves.easeInOutCubic.transform(_hover.value);
                  final t = Curves.easeInOut.transform(
                    scrollT > hoverT ? scrollT : hoverT,
                  );
                  return MouseRegion(
                    onEnter: (_) => _hover.forward(),
                    onExit: (_) => _hover.reverse(),
                    child: GestureDetector(
                      onTap: () => _hover.isCompleted
                          ? _hover.reverse()
                          : _hover.forward(),
                      child: _buildCard(width, g, mobile, t),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCard(double width, double g, bool mobile, double t) {
    final collapsed = mobile ? width - 40 : (width * 0.56).clamp(480.0, 760.0);
    final cardW = lerpDouble(collapsed, width, t)!;
    final radius = lerpDouble(mobile ? 28 : 40, 0, t)!;
    final pad = lerpDouble(mobile ? 32 : 48, mobile ? 72 : 120, t)!;

    final content = Padding(
      padding: EdgeInsets.symmetric(horizontal: g, vertical: pad),
      child: _DarkContent(
        mobile: mobile,
        onExplore: () => widget.onAction(LandingAction.exploreSystem),
      ),
    );

    return Center(
      child: Container(
        width: cardW,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: BrandColors.ink,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radius),
            bottom: Radius.circular(radius),
          ),
        ),
        child: Stack(
          children: [
            // The full-width content is laid out once at the final width so
            // it never reflows; the card just reveals more of it.
            UnconstrainedBox(
              constrainedAxis: Axis.vertical,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: width,
                child: Opacity(
                  opacity: ((t - 0.35) / 0.65).clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, 40 * (1 - t)),
                    child: content,
                  ),
                ),
              ),
            ),
            // Cover visual shown while collapsed.
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: (1 - t / 0.55).clamp(0.0, 1.0),
                  child: const _Cover(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.mobile});

  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final size = mobile ? 30.0 : 52.0;
    final base = AppText.heading(size);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Reveal(
          offset: 24,
          child: SectionLabel(index: '01', label: 'ABOUT EXPRESS WASTE'),
        ),
        const SizedBox(height: 28),
        Reveal(
          delay: 0.1,
          offset: 56,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Text.rich(
              TextSpan(
                style: base,
                children: const [
                  TextSpan(text: 'From pickup to disposal, every haul is '),
                  TextSpan(
                    text: 'dispatched',
                    style: TextStyle(color: BrandColors.royal),
                  ),
                  TextSpan(text: ', '),
                  TextSpan(
                    text: 'tracked',
                    style: TextStyle(color: BrandColors.leaf),
                  ),
                  TextSpan(text: ' and '),
                  TextSpan(
                    text: 'documented',
                    style: TextStyle(color: BrandColors.royal),
                  ),
                  TextSpan(text: ' — in one system.'),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [BrandColors.royal, Color(0xFF0A1A44), BrandColors.ink],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -60,
            bottom: -60,
            child: Opacity(
              opacity: 0.18,
              child: const BrandLogoMark(size: 320),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ABOUT EXPRESS WASTE',
                  style: AppText.micro(color: BrandColors.lime),
                ),
                const Spacer(),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'E-HAUL-SYSTEM',
                    style: AppText.display(44, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(
                      Icons.unfold_more_rounded,
                      color: Colors.white70,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'SCROLL OR HOVER TO EXPAND',
                        style: AppText.micro(color: Colors.white70, size: 10),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DarkContent extends StatelessWidget {
  const _DarkContent({required this.mobile, required this.onExplore});

  final bool mobile;
  final VoidCallback onExplore;

  static const _pillars = [
    (
      Icons.alt_route_rounded,
      'Route optimization',
      'Balasa dispatch recommends trucks, drivers and routes so every trip '
          'runs lean.',
    ),
    (
      Icons.delete_sweep_rounded,
      'Modern waste collection',
      'Clients book hauls online; drivers follow a 4-stage trip ticket on '
          'their phones.',
    ),
    (
      Icons.eco_rounded,
      'Sustainable disposal',
      'Manifests and certificates of treatment are filed for every load, '
          'ready for audit.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SectionLabel(
          index: '01',
          label: 'HOW E-HAUL-SYSTEM WORKS',
          onDark: true,
        ),
        const SizedBox(height: 28),
        Text.rich(
          TextSpan(
            style: AppText.display(
              mobile ? 40 : 68,
              color: Colors.white,
            ).copyWith(height: 0.95),
            children: const [
              TextSpan(text: 'MODERNIZING\nEVERY MILE OF\n'),
              TextSpan(
                text: 'WASTE HAULING.',
                style: TextStyle(color: BrandColors.lime),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Text(
            'E-HAUL-SYSTEM connects the people behind every haul — clients, '
            'dispatchers, drivers and finance — on one platform. Requests '
            'turn into optimized trips, trucks stay visible on the road, and '
            'every load ends in compliant, documented disposal.',
            style: AppText.body(color: BrandColors.textOnDarkMuted),
          ),
        ),
        const SizedBox(height: 36),
        PillButton(
          label: 'EXPLORE SYSTEM',
          showArrow: true,
          onPressed: onExplore,
        ),
      ],
    );

    final right = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, p) in _pillars.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: TiltOnHover(
              borderRadius: 24,
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: BrandColors.inkRaised,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.06),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: i.isOdd
                            ? BrandColors.electric
                            : BrandColors.lime,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        p.$1,
                        color: i.isOdd ? Colors.white : BrandColors.ink,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.$2,
                            style: AppText.heading(20, color: Colors.white),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            p.$3,
                            style: AppText.body(
                              color: BrandColors.textOnDarkMuted,
                              size: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );

    if (mobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [left, const SizedBox(height: 40), right],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(flex: 6, child: left),
        const SizedBox(width: 56),
        Expanded(flex: 5, child: right),
      ],
    );
  }
}
