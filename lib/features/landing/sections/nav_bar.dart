import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/hover_builder.dart';
import '../../../core/widgets/pill_button.dart';
import '../data/landing_content.dart';

/// Floating minimalist navigation bar.
class LandingNavBar extends StatelessWidget {
  const LandingNavBar({
    super.key,
    required this.active,
    required this.scrolled,
    required this.hidden,
    required this.onNavigate,
    required this.onAction,
    required this.onOpenMenu,
  });

  final LandingSection active;
  final bool scrolled;
  final bool hidden;
  final ValueChanged<LandingSection> onNavigate;
  final ValueChanged<LandingAction> onAction;
  final VoidCallback onOpenMenu;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 1000;
    final mobile = Breakpoints.isMobile(width);
    final gutter = Breakpoints.gutter(width);

    return AnimatedSlide(
      offset: hidden ? const Offset(0, -1.4) : Offset.zero,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.fromLTRB(
          scrolled ? gutter * 0.5 : gutter,
          scrolled ? 12 : 20,
          scrolled ? gutter * 0.5 : gutter,
          0,
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          height: 64,
          padding: EdgeInsets.symmetric(horizontal: scrolled ? 14 : 0),
          decoration: BoxDecoration(
            color: scrolled
                ? BrandColors.white.withValues(alpha: 0.92)
                : BrandColors.white.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: BrandColors.ink.withValues(alpha: scrolled ? 0.06 : 0),
            ),
            boxShadow: [
              if (scrolled)
                BoxShadow(
                  color: BrandColors.ink.withValues(alpha: 0.1),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
            ],
          ),
          child: Row(
            children: [
              Flexible(
                flex: compact ? 3 : 0,
                child: HoverBuilder(
                  onTap: () => onNavigate(LandingSection.home),
                  builder: (_, _) => FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: BrandLogo(markSize: mobile ? 34 : 38),
                  ),
                ),
              ),
              if (!compact)
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final s in LandingSection.values)
                        _NavLink(
                          label: s.label,
                          active: s == active,
                          onTap: () => onNavigate(s),
                        ),
                    ],
                  ),
                )
              else
                const Spacer(),
              if (!mobile) ...[
                PillButton(
                  label: 'LOGIN',
                  compact: true,
                  variant: PillVariant.outlineLight,
                  onPressed: () => onAction(LandingAction.login),
                ),
                const SizedBox(width: 8),
              ],
              PillButton(
                label: 'BOOK HAUL',
                compact: true,
                variant: PillVariant.royal,
                showArrow: !mobile,
                onPressed: () => onAction(LandingAction.bookHaul),
              ),
              if (compact) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Menu',
                  onPressed: onOpenMenu,
                  icon: const Icon(Icons.menu_rounded, color: BrandColors.ink),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NavLink extends StatelessWidget {
  const _NavLink({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(
      onTap: onTap,
      builder: (context, hovered) {
        final on = active || hovered;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: AppText.micro(
                  color: on ? BrandColors.royal : BrandColors.ink,
                  size: 11,
                ),
                child: Text(label),
              ),
              const SizedBox(height: 5),
              AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                height: 3,
                width: active ? 18 : (hovered ? 10 : 0),
                decoration: BoxDecoration(
                  color: BrandColors.lime,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Slide-in menu used on narrow screens.
class LandingMenuDrawer extends StatelessWidget {
  const LandingMenuDrawer({
    super.key,
    required this.active,
    required this.onNavigate,
    required this.onAction,
  });

  final LandingSection active;
  final ValueChanged<LandingSection> onNavigate;
  final ValueChanged<LandingAction> onAction;

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: BrandColors.ink,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BrandLogo(onDark: true),
              const SizedBox(height: 48),
              for (final (i, s) in LandingSection.values.indexed)
                HoverBuilder(
                  onTap: () {
                    Navigator.of(context).pop();
                    onNavigate(s);
                  },
                  builder: (_, hovered) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Text(
                          '0${i + 1}',
                          style: AppText.micro(
                            color: BrandColors.lime,
                            size: 10,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Text(
                          s.label,
                          style: AppText.heading(
                            30,
                            color: s == active || hovered
                                ? BrandColors.lime
                                : BrandColors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const Spacer(),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  PillButton(
                    label: 'LOGIN',
                    variant: PillVariant.outlineDark,
                    onPressed: () {
                      Navigator.of(context).pop();
                      onAction(LandingAction.login);
                    },
                  ),
                  PillButton(
                    label: 'BOOK HAUL',
                    showArrow: true,
                    onPressed: () {
                      Navigator.of(context).pop();
                      onAction(LandingAction.bookHaul);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '"${LandingContent.tagline}"',
                style: AppText.micro(
                  color: BrandColors.textOnDarkMuted,
                  size: 10,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
