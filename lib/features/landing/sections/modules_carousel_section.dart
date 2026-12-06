import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/interactive.dart';
import '../../../core/widgets/hover_builder.dart';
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

/// "SYSTEM MODULES" — a swipeable carousel whose cards tilt in 3D
/// perspective based on their distance from the centre.
class ModulesCarouselSection extends StatefulWidget {
  const ModulesCarouselSection({super.key, required this.onAction});

  final ValueChanged<LandingAction> onAction;

  @override
  State<ModulesCarouselSection> createState() => _ModulesCarouselSectionState();
}

class _ModulesCarouselSectionState extends State<ModulesCarouselSection> {
  PageController? _controller;
  double _fraction = 0;

  static const _modules = LandingContent.modules;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final w = MediaQuery.sizeOf(context).width;
    final fraction = w >= 1300
        ? 0.3
        : w >= 1000
        ? 0.38
        : w >= 720
        ? 0.5
        : 0.8;
    if (fraction != _fraction) {
      final page = _controller?.hasClients == true
          ? (_controller!.page ?? 1).round()
          : 1;
      _controller?.dispose();
      _controller = PageController(
        viewportFraction: fraction,
        initialPage: page,
      );
      _fraction = fraction;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _go(int delta) {
    final c = _controller!;
    final current = (c.page ?? c.initialPage.toDouble()).round();
    final target = (current + delta).clamp(0, _modules.length - 1);
    c.animateToPage(
      target,
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final g = Breakpoints.gutter(w);
    final mobile = Breakpoints.isMobile(w);
    final controller = _controller!;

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
                      const SectionLabel(index: '03', label: 'SYSTEM MODULES'),
                      const SizedBox(height: 24),
                      Text.rich(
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
                      const SizedBox(height: 20),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Text(
                          'A preview of the E-HAUL-SYSTEM modules rolling out '
                          'for admins, operations, finance, drivers and '
                          'clients. Swipe, drag or use the arrows.',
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
          SizedBox(
            height: mobile ? 500 : 520,
            child: ScrollConfiguration(
              behavior: const DragEverywhereScrollBehavior(),
              child: PageView.builder(
                controller: controller,
                itemCount: _modules.length,
                padEnds: true,
                clipBehavior: Clip.none,
                itemBuilder: (context, i) => AnimatedBuilder(
                  animation: controller,
                  builder: (context, child) {
                    final page =
                        controller.hasClients &&
                            controller.position.haveDimensions
                        ? controller.page ?? controller.initialPage.toDouble()
                        : controller.initialPage.toDouble();
                    final d = (i - page).clamp(-2.0, 2.0);
                    final a = d.abs().clamp(0.0, 1.0);
                    return Opacity(
                      opacity: (1 - d.abs() * 0.28).clamp(0.25, 1.0),
                      child: Transform(
                        alignment: d > 0
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0013)
                          ..rotateY(-d * 0.42)
                          ..rotateZ(d * 0.015),
                        child: Transform.scale(
                          scale: 1 - a * 0.1,
                          child: child,
                        ),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: TiltOnHover(
                      maxTilt: 0.08,
                      borderRadius: 30,
                      child: _ModuleCard(
                        module: _modules[i],
                        index: i,
                        onTap: () {
                          final current = (controller.page ?? 0).round();
                          if (current != i) {
                            controller.animateToPage(
                              i,
                              duration: const Duration(milliseconds: 600),
                              curve: Curves.easeOutCubic,
                            );
                          } else {
                            widget.onAction(_modules[i].action);
                          }
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 36),
          Center(
            child: AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                final page =
                    controller.hasClients && controller.position.haveDimensions
                    ? controller.page ?? 1
                    : controller.initialPage.toDouble();
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < _modules.length; i++)
                      GestureDetector(
                        onTap: () => controller.animateToPage(
                          i,
                          duration: const Duration(milliseconds: 600),
                          curve: Curves.easeOutCubic,
                        ),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          height: 6,
                          width:
                              6 + 22 * (1 - (i - page).abs()).clamp(0.0, 1.0),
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
                );
              },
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
