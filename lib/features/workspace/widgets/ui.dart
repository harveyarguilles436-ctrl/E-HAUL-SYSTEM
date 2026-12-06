import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/hover_builder.dart';

// ── Formatting ───────────────────────────────────────────────────────────

String peso(num v, {bool decimals = false}) {
  final neg = v < 0;
  final abs = v.abs();
  final whole = abs.floor();
  final s = whole.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  final cents = decimals
      ? '.${((abs - whole) * 100).round().toString().padLeft(2, '0')}'
      : '';
  return '${neg ? '−' : ''}₱$buf$cents';
}

String compactPeso(num v) {
  if (v.abs() >= 1e6) return '₱${(v / 1e6).toStringAsFixed(2)}M';
  if (v.abs() >= 1e3) return '₱${(v / 1e3).toStringAsFixed(0)}K';
  return peso(v);
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String shortDate(DateTime d) => '${_months[d.month - 1]} ${d.day}';
String monthName(DateTime d) => _months[d.month - 1];

String clock(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

String ago(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  return '${diff.inDays} d ago';
}

// ── Status colours (reserved; always shown with icon + label) ─────────────

enum Tone { good, info, warning, critical, neutral }

extension ToneStyle on Tone {
  Color get fg => switch (this) {
    Tone.good => const Color(0xFF1F7A1A),
    Tone.info => BrandColors.royal,
    Tone.warning => const Color(0xFF9A5B00),
    Tone.critical => const Color(0xFFC81E1E),
    Tone.neutral => BrandColors.textMuted,
  };
  Color get bg => switch (this) {
    Tone.good => const Color(0xFFE7F6E1),
    Tone.info => const Color(0xFFE6EEFF),
    Tone.warning => const Color(0xFFFFF2D9),
    Tone.critical => const Color(0xFFFDE8E8),
    Tone.neutral => const Color(0xFFEEF1F5),
  };
  IconData get icon => switch (this) {
    Tone.good => Icons.check_circle_rounded,
    Tone.info => Icons.info_rounded,
    Tone.warning => Icons.warning_amber_rounded,
    Tone.critical => Icons.error_rounded,
    Tone.neutral => Icons.radio_button_unchecked_rounded,
  };
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.label, this.tone, {super.key});

  final String label;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(tone.icon, size: 13, color: tone.fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tone.fg,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Layout pieces ────────────────────────────────────────────────────────

/// White rounded card with an optional title row and trailing action.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(22),
    this.dark = false,
  });

  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: dark ? BrandColors.ink : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.06)
              : BrandColors.ink.withValues(alpha: 0.07),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title!,
                        style: AppText.heading(
                          17,
                          color: dark ? Colors.white : BrandColors.ink,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 5),
                        Text(
                          subtitle!,
                          style: AppText.body(
                            size: 13,
                            color: dark
                                ? BrandColors.textOnDarkMuted
                                : BrandColors.textMuted,
                          ).copyWith(height: 1.35),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 12), trailing!],
              ],
            ),
            const SizedBox(height: 18),
          ],
          child,
        ],
      ),
    );
  }
}

/// Lays out children in a responsive grid of equal columns.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.minItemWidth = 220,
    this.spacing = 16,
  });

  final List<Widget> children;
  final double minItemWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final fit = math.max(
          1,
          math.min(
            children.length,
            (c.maxWidth + spacing) ~/ (minItemWidth + spacing),
          ),
        );
        // Balance rows: 4 tiles in a 3-wide space become 2 × 2, not 3 + 1.
        final rows = (children.length / fit).ceil();
        final cols = math.max(1, (children.length / rows).ceil());
        final w = (c.maxWidth - spacing * (cols - 1)) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [for (final ch in children) SizedBox(width: w, child: ch)],
        );
      },
    );
  }
}

/// Two columns on wide screens, stacked on narrow ones.
class SplitRow extends StatelessWidget {
  const SplitRow({
    super.key,
    required this.left,
    required this.right,
    this.leftFlex = 3,
    this.rightFlex = 2,
    this.breakpoint = 980,
  });

  final Widget left;
  final Widget right;
  final int leftFlex;
  final int rightFlex;
  final double breakpoint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < breakpoint
          ? Column(children: [left, const SizedBox(height: 16), right])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: leftFlex, child: left),
                const SizedBox(width: 16),
                Expanded(flex: rightFlex, child: right),
              ],
            ),
    );
  }
}

/// Headline number tile.
class KpiTile extends StatelessWidget {
  const KpiTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.note,
    this.tone,
    this.accent = BrandColors.royal,
  });

  final String label;
  final String value;
  final IconData icon;
  final String? note;
  final Tone? tone;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: BrandColors.ink.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 19, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  maxLines: 2,
                  style: AppText.micro(color: BrandColors.textMuted, size: 9.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: AppText.heading(30)),
          ),
          if (note != null) ...[
            const SizedBox(height: 10),
            tone == null
                ? Text(
                    note!,
                    style: AppText.body(size: 12.5).copyWith(height: 1.3),
                  )
                : StatusPill(note!, tone!),
          ],
        ],
      ),
    );
  }
}

/// Banner for urgent items (e.g. fuel pilferage red alert).
class AlertBanner extends StatelessWidget {
  const AlertBanner({
    super.key,
    required this.title,
    required this.message,
    this.tone = Tone.critical,
    this.action,
  });

  final String title;
  final String message;
  final Tone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tone.fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(tone.icon, color: tone.fg),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: tone.fg,
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(
                    color: BrandColors.ink,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          if (action != null) ...[const SizedBox(width: 12), action!],
        ],
      ),
    );
  }
}

/// Small rounded action button used inside tables and cards.
class MiniButton extends StatelessWidget {
  const MiniButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = true,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final base = danger ? Tone.critical.fg : BrandColors.ink;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: HoverBuilder(
        onTap: onPressed,
        builder: (context, hovered) {
          final bg = primary
              ? (hovered ? BrandColors.royal : base)
              : (hovered ? base.withValues(alpha: 0.08) : Colors.transparent);
          final fg = primary ? Colors.white : base;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: primary ? bg : base.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 15, color: fg),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ── Table ────────────────────────────────────────────────────────────────

class TableCol {
  const TableCol(this.label, {this.flex = 1, this.alignEnd = false});
  final String label;
  final int flex;
  final bool alignEnd;
}

/// Simple responsive table: header + rows on wide screens, stacked cards on
/// narrow ones (each cell labelled), so nothing scrolls sideways.
class DataRows extends StatelessWidget {
  const DataRows({
    super.key,
    required this.columns,
    required this.rows,
    this.empty = 'Nothing here yet.',
    this.stackBelow = 640,
  });

  final List<TableCol> columns;
  final List<List<Widget>> rows;
  final String empty;
  final double stackBelow;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Text(empty, style: AppText.body(size: 14)),
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < stackBelow) {
          return Column(
            children: [
              for (final r in rows)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: BrandColors.offWhite,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < columns.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 110,
                                child: Text(
                                  columns[i].label.toUpperCase(),
                                  style: AppText.micro(
                                    color: BrandColors.textMuted,
                                    size: 9,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: r[i],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        }
        Widget cell(int i, Widget w) => Expanded(
          flex: columns[i].flex,
          child: Align(
            alignment: columns[i].alignEnd
                ? Alignment.centerRight
                : Alignment.centerLeft,
            child: w,
          ),
        );
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  for (var i = 0; i < columns.length; i++)
                    cell(
                      i,
                      Text(
                        columns[i].label.toUpperCase(),
                        style: AppText.micro(
                          color: BrandColors.textMuted,
                          size: 9,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            for (final r in rows)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 13),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: BrandColors.ink.withValues(alpha: 0.06),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < columns.length; i++)
                      cell(
                        i,
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: r[i],
                        ),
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

/// Plain cell text.
class CellText extends StatelessWidget {
  const CellText(this.text, {super.key, this.strong = false, this.sub});

  final String text;
  final bool strong;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: TextStyle(
            color: BrandColors.ink,
            fontSize: 13.5,
            fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        if (sub != null)
          Text(
            sub!,
            style: const TextStyle(color: BrandColors.textMuted, fontSize: 12),
          ),
      ],
    );
  }
}

// ── Chart ────────────────────────────────────────────────────────────────

/// Single-series vertical bar chart with a recessive grid, rounded data
/// ends anchored to the baseline, an optional threshold line and a hover /
/// tap tooltip. One series → no legend; the panel title names it.
class BarChart extends StatefulWidget {
  const BarChart({
    super.key,
    required this.values,
    required this.labels,
    required this.format,
    this.height = 220,
    this.color = BrandColors.royal,
    this.threshold,
    this.thresholdLabel,
    this.highlightBelow,
  });

  final List<double> values;
  final List<String> labels;
  final String Function(double) format;
  final double height;
  final Color color;

  /// Optional reference line (e.g. 2.5 km/L red-flag limit).
  final double? threshold;
  final String? thresholdLabel;

  /// Bars at or below this value are drawn in the critical tone.
  final double? highlightBelow;

  @override
  State<BarChart> createState() => _BarChartState();
}

class _BarChartState extends State<BarChart> {
  int? _hover;

  int? _indexAt(Offset p, Size size) {
    if (widget.values.isEmpty) return null;
    final slot = (size.width - 44) / widget.values.length;
    final i = ((p.dx - 44) / slot).floor();
    return i >= 0 && i < widget.values.length ? i : null;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, c) {
          final size = Size(c.maxWidth, widget.height);
          final painter = _BarPainter(
            values: widget.values,
            labels: widget.labels,
            format: widget.format,
            color: widget.color,
            threshold: widget.threshold,
            thresholdLabel: widget.thresholdLabel,
            highlightBelow: widget.highlightBelow,
            hover: _hover,
          );
          return MouseRegion(
            onHover: (e) =>
                setState(() => _hover = _indexAt(e.localPosition, size)),
            onExit: (_) => setState(() => _hover = null),
            child: GestureDetector(
              onTapDown: (e) =>
                  setState(() => _hover = _indexAt(e.localPosition, size)),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  CustomPaint(size: size, painter: painter),
                  if (_hover != null)
                    _tooltip(painter.barRect(_hover!, size), size),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _tooltip(Rect bar, Size size) {
    const w = 128.0;
    final left = (bar.center.dx - w / 2).clamp(0.0, size.width - w);
    final top = math.max(0.0, bar.top - 52);
    return Positioned(
      left: left,
      top: top,
      width: w,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: BrandColors.ink,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.labels[_hover!],
                style: const TextStyle(
                  color: BrandColors.textOnDarkMuted,
                  fontSize: 11,
                ),
              ),
              Text(
                widget.format(widget.values[_hover!]),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.values,
    required this.labels,
    required this.format,
    required this.color,
    required this.threshold,
    required this.thresholdLabel,
    required this.highlightBelow,
    required this.hover,
  });

  final List<double> values;
  final List<String> labels;
  final String Function(double) format;
  final Color color;
  final double? threshold;
  final String? thresholdLabel;
  final double? highlightBelow;
  final int? hover;

  static const _left = 44.0;
  static const _bottom = 26.0;
  static const _top = 12.0;

  double get _max {
    final m = [...values, threshold ?? 0].fold<double>(0, math.max);
    return m <= 0 ? 1 : m * 1.15;
  }

  double _y(double v, Size s) =>
      s.height - _bottom - (v / _max) * (s.height - _bottom - _top);

  Rect barRect(int i, Size s) {
    final slot = (s.width - _left) / values.length;
    final w = math.min(36.0, slot * 0.5);
    final x = _left + slot * i + (slot - w) / 2;
    return Rect.fromLTRB(x, _y(values[i], s), x + w, s.height - _bottom);
  }

  void _text(
    Canvas c,
    String t,
    Offset at,
    TextStyle st, {
    bool right = false,
    bool center = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: st),
      textDirection: TextDirection.ltr,
    )..layout();
    var o = at;
    if (right) o = o.translate(-tp.width, -tp.height / 2);
    if (center) o = o.translate(-tp.width / 2, 0);
    tp.paint(c, o);
  }

  @override
  void paint(Canvas canvas, Size size) {
    const axis = TextStyle(color: BrandColors.textMuted, fontSize: 10.5);
    final grid = Paint()
      ..color = BrandColors.ink.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    for (var k = 0; k <= 3; k++) {
      final v = _max / 1.15 * k / 3;
      final y = _y(v, size);
      canvas.drawLine(Offset(_left, y), Offset(size.width, y), grid);
      _text(canvas, format(v), Offset(_left - 8, y), axis, right: true);
    }
    for (var i = 0; i < values.length; i++) {
      final r = barRect(i, size);
      final flagged = highlightBelow != null && values[i] <= highlightBelow!;
      final base = flagged ? Tone.critical.fg : color;
      final fill = hover == null || hover == i
          ? base
          : base.withValues(alpha: 0.4);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          r,
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        Paint()..color = fill,
      );
      _text(
        canvas,
        labels[i],
        Offset(r.center.dx, size.height - _bottom + 8),
        axis,
        center: true,
      );
    }
    if (threshold != null) {
      final y = _y(threshold!, size);
      final p = Paint()
        ..color = Tone.critical.fg
        ..strokeWidth = 1.5;
      for (var x = _left; x < size.width; x += 8) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 4, size.width), y),
          p,
        );
      }
      if (thresholdLabel != null) {
        _text(
          canvas,
          thresholdLabel!,
          Offset(size.width - 4, y - 9),
          TextStyle(
            color: Tone.critical.fg,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
          right: true,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.hover != hover || old.values != values;
}

// ── Stepper ──────────────────────────────────────────────────────────────

/// Horizontal milestone stepper (D2 / E3): [reached] steps are filled.
class MilestoneStepper extends StatelessWidget {
  const MilestoneStepper({
    super.key,
    required this.labels,
    required this.reached,
    this.dark = false,
  });

  final List<String> labels;

  /// Number of steps completed (0..labels.length).
  final int reached;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final muted = dark
        ? Colors.white.withValues(alpha: 0.15)
        : BrandColors.ink.withValues(alpha: 0.1);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < reached
                            ? BrandColors.lime
                            : Colors.transparent,
                        border: Border.all(
                          color: i < reached
                              ? BrandColors.lime
                              : (i == reached ? BrandColors.royal : muted),
                          width: 2,
                        ),
                      ),
                      child: Center(
                        child: i < reached
                            ? const Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: BrandColors.ink,
                              )
                            : Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: dark ? Colors.white : BrandColors.ink,
                                ),
                              ),
                      ),
                    ),
                    if (i < labels.length - 1)
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          height: 3,
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            color: i < reached - 1 ? BrandColors.lime : muted,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.25,
                        fontWeight: i < reached
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: dark
                            ? (i < reached
                                  ? Colors.white
                                  : BrandColors.textOnDarkMuted)
                            : (i < reached
                                  ? BrandColors.ink
                                  : BrandColors.textMuted),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Vertical spacing between dashboard blocks.
const gap = SizedBox(height: 16);

/// Short month labels for the last [n] months, oldest first.
List<String> lastMonths(int n) {
  final now = DateTime.now();
  return [
    for (var i = n - 1; i >= 0; i--)
      monthName(DateTime(now.year, now.month - i)),
  ];
}

/// Asks for a short free-text reason; returns null when cancelled.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  String confirm = 'Confirm',
  String? hint,
  bool numeric = false,
}) {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final v = ctrl.text.trim();
            if (v.isNotEmpty) Navigator.pop(context, v);
          },
          child: Text(confirm),
        ),
      ],
    ),
  );
}

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
}
