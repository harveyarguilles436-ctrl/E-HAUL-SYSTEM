import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/interactive.dart';
import '../../../core/widgets/hover_builder.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/scroll_progress_builder.dart';
import '../../../core/widgets/section_label.dart';
import '../data/landing_content.dart';

/// Numbered services accordion. The section pins while the page scrolls and
/// the scroll opens the rows one by one; tapping a row still toggles it.
class ServicesSection extends StatefulWidget {
  const ServicesSection({
    super.key,
    required this.scrollController,
    required this.onAction,
  });

  final ScrollController scrollController;
  final ValueChanged<LandingAction> onAction;

  @override
  State<ServicesSection> createState() => _ServicesSectionState();
}

class _ServicesSectionState extends State<ServicesSection> {
  int? _open = 0;

  /// Row the scroll last opened; a tap overrides it until the scroll
  /// reaches another row.
  int _auto = 0;
  final _contentKey = GlobalKey();
  final _listKey = GlobalKey();

  /// Where the list starts inside the section (header sits above it on
  /// narrow layouts).
  double _listTop(double fallback) {
    final list = _listKey.currentContext?.findRenderObject() as RenderBox?;
    final content =
        _contentKey.currentContext?.findRenderObject() as RenderBox?;
    if (list == null || content == null || !list.attached) return fallback;
    return list.localToGlobal(Offset.zero, ancestor: content).dy;
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final g = Breakpoints.gutter(w);
    final mobile = Breakpoints.isMobile(w);
    final services = LandingContent.services;

    final padTop = mobile ? 80.0 : 130.0;
    final vh = MediaQuery.sizeOf(context).height;
    final perItem = math.max(240.0, vh * 0.4);
    final extra = services.length * perItem;

    Widget buildContent() {
      final header = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Reveal(
            offset: 24,
            child: SectionLabel(index: '04', label: 'SERVICES'),
          ),
          const SizedBox(height: 24),
          Reveal(
            mask: true,
            delay: 0.08,
            child: Text.rich(
              TextSpan(
                style: AppText.display(mobile ? 44 : 72),
                children: const [
                  TextSpan(text: 'WHAT WE\n'),
                  TextSpan(
                    text: 'HAUL.',
                    style: TextStyle(color: BrandColors.leaf),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Reveal(
            delay: 0.2,
            offset: 28,
            child: Text(
              'Reliable collection and transport for businesses that need '
              'waste handled properly — every time.',
              style: AppText.body(),
            ),
          ),
        ],
      );

      final list = Column(
        key: _listKey,
        children: [
          Divider(height: 1, color: BrandColors.ink.withValues(alpha: 0.12)),
          for (final (i, s) in services.indexed)
            Reveal(
              delay: 0.04 * i,
              offset: 32,
              child: _ServiceTile(
                index: i,
                item: s,
                open: _open == i,
                mobile: mobile,
                onToggle: () => setState(() => _open = _open == i ? null : i),
                onAction: widget.onAction,
              ),
            ),
        ],
      );

      return Container(
        key: _contentKey,
        color: BrandColors.offWhite,
        padding: EdgeInsets.fromLTRB(
          g,
          mobile ? 80 : 130,
          g,
          mobile ? 80 : 140,
        ),
        child: mobile || w < 1000
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [header, const SizedBox(height: 48), list],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 4, child: header),
                  const SizedBox(width: 64),
                  Expanded(flex: 7, child: list),
                ],
              ),
      );
    }

    var content = buildContent();

    return ColoredBox(
      color: BrandColors.offWhite,
      child: ScrollProgressBuilder(
        controller: widget.scrollController,
        builder: (context, s) {
          // Pin once the list reaches the top of the screen (under the
          // nav), then every [perItem] of scroll opens the next row.
          final raw = 100 - _listTop(padTop) - s.top;
          final pinned = raw.clamp(0.0, extra);
          final k = (pinned / perItem).floor().clamp(0, services.length - 1);
          if (k != _auto) {
            _auto = k;
            _open = k;
            content = buildContent();
          }
          return Padding(
            padding: EdgeInsets.only(bottom: extra),
            child: Transform.translate(
              offset: Offset(0, pinned),
              child: content,
            ),
          );
        },
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.index,
    required this.item,
    required this.open,
    required this.mobile,
    required this.onToggle,
    required this.onAction,
  });

  final int index;
  final ServiceItem item;
  final bool open;
  final bool mobile;
  final VoidCallback onToggle;
  final ValueChanged<LandingAction> onAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        HoverBuilder(
          onTap: onToggle,
          builder: (context, hovered) {
            final active = open || hovered;
            return Padding(
              padding: EdgeInsets.symmetric(vertical: mobile ? 22 : 30),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: mobile ? 36 : 64,
                    child: Text(
                      '${index + 1}.',
                      style: AppText.heading(
                        mobile ? 20 : 28,
                        color: active
                            ? BrandColors.royal
                            : BrandColors.textMuted,
                      ),
                    ),
                  ),
                  Expanded(
                    child: AnimatedPadding(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      padding: EdgeInsets.only(left: hovered ? 12 : 0),
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 250),
                        style: AppText.heading(
                          mobile ? 20 : 32,
                          color: active
                              ? BrandColors.ink
                              : BrandColors.ink.withValues(alpha: 0.75),
                        ),
                        child: Text(item.title.toUpperCase()),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: mobile ? 40 : 52,
                    height: mobile ? 40 : 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: open
                          ? BrandColors.lime
                          : (hovered ? BrandColors.ink : Colors.transparent),
                      border: Border.all(
                        color: open
                            ? BrandColors.lime
                            : BrandColors.ink.withValues(alpha: 0.2),
                      ),
                    ),
                    child: AnimatedRotation(
                      turns: open ? 0.125 : 0,
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeOutBack,
                      child: Icon(
                        Icons.add_rounded,
                        color: hovered && !open
                            ? Colors.white
                            : BrandColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOutCubic,
          alignment: Alignment.topCenter,
          child: open
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 28),
                  child: _ServicePanel(
                    item: item,
                    mobile: mobile,
                    onAction: onAction,
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        Divider(height: 1, color: BrandColors.ink.withValues(alpha: 0.12)),
      ],
    );
  }
}

class _ServicePanel extends StatelessWidget {
  const _ServicePanel({
    required this.item,
    required this.mobile,
    required this.onAction,
  });

  final ServiceItem item;
  final bool mobile;
  final ValueChanged<LandingAction> onAction;

  @override
  Widget build(BuildContext context) {
    final points = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final p in item.points)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: BrandColors.lime,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    p,
                    style: AppText.body(
                      color: Colors.white,
                      size: 15,
                    ).copyWith(height: 1.35),
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - t)),
          child: child,
        ),
      ),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(mobile ? 24 : 36),
        decoration: BoxDecoration(
          color: BrandColors.ink,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: BrandColors.lime,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              item.summary,
              style: AppText.body(color: BrandColors.textOnDarkMuted, size: 16),
            ),
            const SizedBox(height: 24),
            if (mobile) ...[
              points,
              const SizedBox(height: 12),
              PillButton(
                label: item.cta,
                showArrow: true,
                onPressed: () => onAction(item.action),
              ),
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: points),
                  const SizedBox(width: 24),
                  PillButton(
                    label: item.cta,
                    showArrow: true,
                    onPressed: () => onAction(item.action),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
