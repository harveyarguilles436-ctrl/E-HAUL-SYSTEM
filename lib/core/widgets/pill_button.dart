import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/brand_colors.dart';
import 'hover_builder.dart';

enum PillVariant { lime, royal, outlineDark, outlineLight, ghostLight }

/// Rounded pill-shaped call-to-action used across the landing page.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = PillVariant.lime,
    this.showArrow = false,
    this.compact = false,
    this.icon,
  });

  final String label;
  final VoidCallback onPressed;
  final PillVariant variant;
  final bool showArrow;
  final bool compact;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(
      onTap: onPressed,
      builder: (context, hovered) {
        final (bg, fg, border, hoverBg, hoverFg) = switch (variant) {
          PillVariant.lime => (
            BrandColors.lime,
            BrandColors.ink,
            BrandColors.lime,
            BrandColors.white,
            BrandColors.ink,
          ),
          PillVariant.royal => (
            BrandColors.royal,
            BrandColors.white,
            BrandColors.royal,
            BrandColors.lime,
            BrandColors.ink,
          ),
          PillVariant.outlineDark => (
            Colors.transparent,
            BrandColors.white,
            BrandColors.white.withValues(alpha: 0.25),
            BrandColors.lime,
            BrandColors.ink,
          ),
          PillVariant.outlineLight => (
            Colors.transparent,
            BrandColors.ink,
            BrandColors.ink.withValues(alpha: 0.2),
            BrandColors.ink,
            BrandColors.white,
          ),
          PillVariant.ghostLight => (
            BrandColors.ink.withValues(alpha: 0.05),
            BrandColors.ink,
            Colors.transparent,
            BrandColors.royal,
            BrandColors.white,
          ),
        };
        final color = hovered ? hoverFg : fg;
        return AnimatedScale(
          scale: hovered ? 1.04 : 1,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 16 : 24,
              vertical: compact ? 10 : 15,
            ),
            decoration: BoxDecoration(
              color: hovered ? hoverBg : bg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: hovered ? hoverBg : border, width: 1.2),
              boxShadow: hovered
                  ? [
                      BoxShadow(
                        color: hoverBg.withValues(alpha: 0.35),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ]
                  : const [],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: compact ? 14 : 16, color: color),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: AppText.micro(
                        color: color,
                        size: compact ? 10.5 : 12,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                if (showArrow) ...[
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    width: hovered ? 14 : 8,
                    // A child-less container with no height grows to fill
                    // the parent's height, which made arrow pills too tall.
                    height: 0,
                  ),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: compact ? 14 : 16,
                    color: color,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
