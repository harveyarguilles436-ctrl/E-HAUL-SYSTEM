import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/interactive.dart';
import '../../../core/widgets/hover_builder.dart';
import '../../../core/widgets/scroll_progress_builder.dart';
import '../../../core/widgets/section_label.dart';
import '../data/landing_content.dart';

/// Lets PageView/ListView be dragged with a mouse or trackpad on web/desktop.
class DragEverywhereScrollBehavior extends MaterialScrollBehavior {
  const DragEverywhereScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}

/// "SYSTEM MODULES" — a carousel whose cards tilt in 3D perspective based
/// on their distance from the centre. It pins while the page scrolls and
/// the scroll slides the cards past; drags, arrows and dots scroll too.
class ModulesCarouselSection extends StatefulWidget {
  const ModulesCarouselSection({
    super.key,
    required this.scrollController,
    required this.onAction,
  });

  final ScrollController scrollController;
  final ValueChanged<LandingAction> onAction;

  @override
  State<ModulesCarouselSection> createState() => _ModulesCarouselSectionState();
}

class _ModulesCarouselSectionState extends State<ModulesCarouselSection> {
  static const _modules = LandingContent.modules;

  /// Latest scroll state of the pinned pager, kept for the arrows, dots
  /// and drags (which all move the page scroll, so scrolling stays in sync).
  double _raw = 0;
  double _perCard = 1;
  double _itemW = 1;
  double _page = 0;

  ScrollController get _scroll => widget.scrollController;

  /// Page scroll needed (relative to the pin start) to centre card [k].
  double _pinnedFor(int k) => (k + 0.5) * _perCard;

  /// Scroll → page: each card rests centred for a while, then glides to
  /// the next one.
  static double _pageFor(double pinned, double perCard, int n) {
    final u = pinned / perCard - 0.5;
    final k = u.floorToDouble();
    final f = ((u - k - 0.2) / 0.6).clamp(0.0, 1.0);
    final eased = f * f * (3 - 2 * f);
    return (k + eased).clamp(0.0, n - 1.0);
  }

  void _goTo(int k) {
    if (!_scroll.hasClients) return;
    final target = k.clamp(0, _modules.length - 1);
    final pos = _scroll.position;
    _scroll.animateTo(
      (pos.pixels + _pinnedFor(target) - _raw).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeInOutCubic,
    );
  }

  void _go(int delta) => _goTo(_page.round() + delta);

  void _dragBy(double dx) {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    _scroll.jumpTo(
      (pos.pixels - dx * _perCard / _itemW).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      ),
    );
  }

  void _dragEnd(double velocity) {
    final k = velocity < -300
        ? _page.ceil()
        : velocity > 300
        ? _page.floor()
        : _page.round();
    _goTo(k);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final g = Breakpoints.gutter(w);
    final mobile = Breakpoints.isMobile(w);
    final fraction = w >= 1300
        ? 0.3
        : w >= 1000
        ? 0.38
        : w >= 720
        ? 0.5
        : 0.8;
    final pagerH = mobile ? 500.0 : 520.0;
    const dotsGap = 36.0;
    final blockH = pagerH + dotsGap + 6;
    _perCard = math.max(220.0, size.height * 0.32);
    final extra = _modules.length * _perCard;

    // Built once per layout change, reused on every scroll frame.
    final cards = [
      for (var i = 0; i < _modules.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: TiltOnHover(
            maxTilt: 0.08,
            borderRadius: 30,
            child: _ModuleCard(
              module: _modules[i],
              index: i,
              onTap: () {
                if (_page.round() != i) {
                  _goTo(i);
                } else {
                  widget.onAction(_modules[i].action);
                }
              },
            ),
          ),
        ),
    ];

    return Container(
      color: BrandColors.white,
      padding: EdgeInsets.symmetric(vertical: mobile ? 80 : 130),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: g),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Reveal(
                        offset: 24,
                        child: SectionLabel(
                          index: '03',
                          label: 'SYSTEM MODULES',
                        ),
                      ),
                      const SizedBox(height: 24),
                      Reveal(
                        mask: true,
                        delay: 0.08,
                        child: Text.rich(
                          TextSpan(
                            style: AppText.display(mobile ? 44 : 84),
                            children: const [
                              TextSpan(text: 'ONE PLATFORM.\n'),
                              TextSpan(
                                text: 'EVERY HAUL.',
                                style: TextStyle(color: BrandColors.royal),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Text(
                          'A preview of the E-HAUL-SYSTEM modules rolling out '
                          'for admins, operations, finance, drivers and '
                          'clients. Scroll, drag or use the arrows.',
                          style: AppText.body(),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!mobile) ...[
                  _ArrowButton(
                    icon: Icons.arrow_back_rounded,
                    onTap: () => _go(-1),
                  ),
                  const SizedBox(width: 10),
                  _ArrowButton(
                    icon: Icons.arrow_forward_rounded,
                    filled: true,
                    onTap: () => _go(1),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: mobile ? 40 : 64),
          // The pager pins in the middle of the screen while the page
          // scrolls, and the scroll slides the cards past.
          ScrollProgressBuilder(
            controller: _scroll,
            builder: (context, s) {
              final pinTop = math.max(90.0, (s.viewport - blockH) / 2 + 20);
              _raw = pinTop - s.top;
              final pinned = _raw.clamp(0.0, extra);
              final page = _pageFor(pinned, _perCard, _modules.length);
              _page = page;
              return Padding(
                padding: EdgeInsets.only(bottom: extra),
                child: Transform.translate(
                  offset: Offset(0, pinned),
                  child: Column(
                    children: [
                      SizedBox(
                        height: pagerH,
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onHorizontalDragUpdate: (d) => _dragBy(d.delta.dx),
                          onHorizontalDragEnd: (d) =>
                              _dragEnd(d.velocity.pixelsPerSecond.dx),
                          child: LayoutBuilder(
                            builder: (context, c) => _pager(
                              c.maxWidth,
                              c.maxWidth * fraction,
                              page,
                              cards,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: dotsGap),
                      _dots(page),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _pager(double width, double itemW, double page, List<Widget> cards) {
    _itemW = itemW;
    final order = [for (var i = 0; i < cards.length; i++) i]
      ..sort((a, b) => (b - page).abs().compareTo((a - page).abs()));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final i in order)
          if (((i - page).abs() - 0.5) * itemW < width / 2 + itemW)
            Positioned(
              key: ValueKey(i),
              left: 0,
              top: 0,
              bottom: 0,
              width: itemW,
              child: _tilted(i - page, (width - itemW) / 2, itemW, cards[i]),
            ),
      ],
    );
  }

  /// Same 3D perspective tilt as before, based on the distance from centre.
  Widget _tilted(double offset, double left, double itemW, Widget child) {
    final d = offset.clamp(-2.0, 2.0);
    final a = d.abs().clamp(0.0, 1.0);
    return Transform.translate(
      offset: Offset(left + offset * itemW, 0),
      child: Opacity(
        opacity: (1 - d.abs() * 0.28).clamp(0.25, 1.0),
        child: Transform(
          alignment: d > 0 ? Alignment.centerLeft : Alignment.centerRight,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0013)
            ..rotateY(-d * 0.42)
            ..rotateZ(d * 0.015),
          child: Transform.scale(scale: 1 - a * 0.1, child: child),
        ),
      ),
    );
  }

  Widget _dots(double page) {
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _modules.length; i++)
            GestureDetector(
              onTap: () => _goTo(i),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                height: 6,
                width: 6 + 22 * (1 - (i - page).abs()).clamp(0.0, 1.0),
                decoration: BoxDecoration(
                  color: Color.lerp(
                    BrandColors.ink.withValues(alpha: 0.15),
                    i.isEven ? BrandColors.leaf : BrandColors.royal,
                    (1 - (i - page).abs()).clamp(0.0, 1.0),
                  ),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    required this.icon,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(
      onTap: onTap,
      builder: (context, hovered) => AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: hovered
              ? BrandColors.lime
              : (filled ? BrandColors.ink : Colors.transparent),
          border: Border.all(
            color: hovered
                ? BrandColors.lime
                : BrandColors.ink.withValues(alpha: filled ? 1 : 0.2),
          ),
        ),
        child: Icon(
          icon,
          color: hovered || !filled ? BrandColors.ink : Colors.white,
        ),
      ),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.module,
    required this.index,
    required this.onTap,
  });

  final SystemModulePreview module;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isLime = module.accent == BrandColors.lime;
    final onAccent = isLime ? BrandColors.ink : Colors.white;
    return HoverBuilder(
      onTap: onTap,
      builder: (context, hovered) => AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: BrandColors.offWhite,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: hovered
                ? module.accent
                : BrandColors.ink.withValues(alpha: 0.08),
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: BrandColors.ink.withValues(alpha: hovered ? 0.14 : 0.06),
              blurRadius: hovered ? 40 : 24,
              offset: Offset(0, hovered ? 22 : 12),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Accent header.
            Container(
              height: 150,
              decoration: BoxDecoration(
                gradient: isLime
                    ? BrandColors.limeGradient
                    : BrandColors.blueGradient,
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: -24,
                    bottom: -40,
                    child: AnimatedRotation(
                      turns: hovered ? -0.04 : 0,
                      duration: const Duration(milliseconds: 400),
                      child: Icon(
                        module.icon,
                        size: 180,
                        color: onAccent.withValues(alpha: 0.14),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'M-0${index + 1}',
                              style: AppText.micro(color: onAccent),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: onAccent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'COMING SOON',
                                style: AppText.micro(
                                  color: onAccent,
                                  size: 8.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Icon(module.icon, color: onAccent, size: 34),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${module.audience}  ·  ${module.code}',
                      style: AppText.micro(
                        color: BrandColors.textMuted,
                        size: 9.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(module.title, style: AppText.heading(28)),
                    const SizedBox(height: 10),
                    Text(
                      module.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body(size: 14),
                    ),
                    const Spacer(),
                    for (final f in module.features)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: isLime
                                    ? BrandColors.leaf
                                    : BrandColors.royal,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                f,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.body(
                                  color: BrandColors.ink,
                                  size: 13.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
