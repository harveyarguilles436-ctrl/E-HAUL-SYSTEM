import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/brand_colors.dart';

/// Editorial section eyebrow: "( 02 )  ── OPERATIONS & IMPACT".
class SectionLabel extends StatelessWidget {
  const SectionLabel({
    super.key,
    required this.index,
    required this.label,
    this.onDark = false,
  });

  final String index;
  final String label;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final color = onDark ? BrandColors.white : BrandColors.ink;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '( $index )',
          style: AppText.micro(
            color: onDark ? BrandColors.lime : BrandColors.royal,
          ),
        ),
        const SizedBox(width: 12),
        Container(width: 28, height: 1.4, color: color.withValues(alpha: 0.4)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(label, style: AppText.micro(color: color)),
        ),
      ],
    );
  }
}
