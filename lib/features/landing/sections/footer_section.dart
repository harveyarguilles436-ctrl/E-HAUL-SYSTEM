import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/interactive.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/hover_builder.dart';
import '../../../core/widgets/pill_button.dart';
import '../data/landing_content.dart';

/// Bold dark footer with oversized "WE TRANSPORT SOLUTIONS" type.
class FooterSection extends StatelessWidget {
  const FooterSection({
    super.key,
    required this.onAction,
    required this.onBackToTop,
  });

  final ValueChanged<LandingAction> onAction;
  final VoidCallback onBackToTop;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final g = Breakpoints.gutter(w);
    final mobile = Breakpoints.isMobile(w);
    final year = DateTime.now().year;

    const links = [
      ('DISPATCH', LandingAction.dispatch),
      ('FLEET', LandingAction.fleet),
      ('COMPLIANCE', LandingAction.compliance),
      ('LOGIN', LandingAction.login),
    ];

    return Container(
      color: BrandColors.ink,
      padding: EdgeInsets.fromLTRB(g, mobile ? 72 : 110, g, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // CTA row.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 28,
            spacing: 28,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'READY TO MOVE?',
                      style: AppText.micro(color: BrandColors.lime),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Book a haul or sign in to E-HAUL-SYSTEM to manage '
                      'your pickups, trips and compliance records.',
                      style: AppText.body(
                        color: BrandColors.textOnDarkMuted,
                        size: 17,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  PillButton(
                    label: 'BOOK HAUL',
                    showArrow: true,
                    onPressed: () => onAction(LandingAction.bookHaul),
                  ),
                  PillButton(
                    label: 'LOGIN',
                    variant: PillVariant.outlineDark,
                    onPressed: () => onAction(LandingAction.login),
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: mobile ? 56 : 90),

          // Oversized type.
          Reveal(
            mask: true,
            child: SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.fitWidth,
                alignment: Alignment.centerLeft,
                child: HoverLetters(
                  text: 'WE TRANSPORT',
                  style: AppText.display(200, color: Colors.white),
                ),
              ),
            ),
          ),
          Reveal(
            mask: true,
            delay: 0.12,
            child: SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.fitWidth,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HoverLetters(
                      text: 'SOLUTIONS',
                      style: AppText.display(200, color: BrandColors.lime),
                      hoverColor: BrandColors.electric,
                    ),
                    const SizedBox(width: 30),
                    const BrandLogoMark(size: 170),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(height: mobile ? 40 : 64),

          // Quick links.
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final (label, action) in links)
                _FooterPill(label: label, onTap: () => onAction(action)),
            ],
          ),
          const SizedBox(height: 40),
          Divider(color: Colors.white.withValues(alpha: 0.1), height: 1),
          const SizedBox(height: 24),

          // Bottom bar.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 18,
            spacing: 24,
            children: [
              const BrandLogo(onDark: true, markSize: 34),
              Text(
                '© $year ${LandingContent.company} ALL RIGHTS RESERVED.',
                style: AppText.micro(
                  color: BrandColors.textOnDarkMuted,
                  size: 9.5,
                ),
              ),
              HoverBuilder(
                onTap: onBackToTop,
                builder: (context, hovered) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'BACK TO TOP',
                      style: AppText.micro(
                        color: hovered ? BrandColors.lime : Colors.white,
                        size: 10,
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedSlide(
                      offset: Offset(0, hovered ? -0.25 : 0),
                      duration: const Duration(milliseconds: 220),
                      child: Icon(
                        Icons.north_rounded,
                        size: 16,
                        color: hovered ? BrandColors.lime : Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FooterPill extends StatelessWidget {
  const _FooterPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(
      onTap: onTap,
      builder: (context, hovered) => AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
        decoration: BoxDecoration(
          color: hovered ? BrandColors.lime : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: hovered
                ? BrandColors.lime
                : Colors.white.withValues(alpha: 0.2),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppText.micro(
                color: hovered ? BrandColors.ink : Colors.white,
                size: 12,
                weight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 10),
            AnimatedRotation(
              turns: hovered ? 0 : -0.125,
              duration: const Duration(milliseconds: 250),
              child: Icon(
                Icons.arrow_forward_rounded,
                size: 16,
                color: hovered ? BrandColors.ink : BrandColors.lime,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
