import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import '../theme/brand_colors.dart';
import 'scroll_progress_builder.dart';

/// Makes the landing page's [ScrollController] available to descendants
/// (used by [Reveal] and other scroll-linked effects).
class LandingScrollScope extends InheritedWidget {
  const LandingScrollScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final ScrollController controller;

  static ScrollController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<LandingScrollScope>()
      ?.controller;

  @override
  bool updateShouldNotify(LandingScrollScope old) =>
      old.controller != controller;
}

/// Fades + slides its child in as it scrolls into view, and keeps a gentle
/// parallax drift while visible.
class Reveal extends StatelessWidget {
  const Reveal({
    super.key,
    required this.child,
    this.offset = 48,
    this.delay = 0,
  });

  final Widget child;

  /// Vertical slide distance in logical pixels.
  final double offset;

  /// 0..0.5 — how much later (as a fraction of the viewport) it starts.
  final double delay;

  @override
  Widget build(BuildContext context) {
    final controller = LandingScrollScope.maybeOf(context);
    if (controller == null) return child;
    return ScrollProgressBuilder(
      controller: controller,
      builder: (context, s) {
        final raw =
            ((s.viewport * (0.95 - delay) - s.top) / (s.viewport * 0.35)).clamp(
              0.0,
              1.0,
            );
        final t = Curves.easeOutCubic.transform(raw);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, offset * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }
}

/// Tilts its child in 3D towards the mouse (desktop) or the finger (touch),
/// with a soft moving highlight.
class TiltOnHover extends StatefulWidget {
  const TiltOnHover({
    super.key,
    required this.child,
    this.maxTilt = 0.12,
    this.borderRadius = 28,
    this.glare = true,
  });

  final Widget child;
  final double maxTilt;
  final double borderRadius;
  final bool glare;

  @override
  State<TiltOnHover> createState() => _TiltOnHoverState();
}

class _TiltOnHoverState extends State<TiltOnHover> {
  Offset _t = Offset.zero; // -1..1
  bool _active = false;

  void _update(Offset local, Size size) {
    setState(() {
      _active = true;
      _t = Offset(
        (local.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
        (local.dy / size.height * 2 - 1).clamp(-1.0, 1.0),
      );
    });
  }

  void _reset() => setState(() {
    _active = false;
    _t = Offset.zero;
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final size = Size(
          c.maxWidth.isFinite ? c.maxWidth : 300,
          c.maxHeight.isFinite ? c.maxHeight : 300,
        );
        return MouseRegion(
          onHover: (e) => _update(e.localPosition, size),
          onExit: (_) => _reset(),
          child: Listener(
            onPointerDown: (e) {
              if (e.kind == PointerDeviceKind.touch) {
                _update(e.localPosition, size);
              }
            },
            onPointerUp: (e) {
              if (e.kind == PointerDeviceKind.touch) _reset();
            },
            onPointerCancel: (_) => _reset(),
            child: TweenAnimationBuilder<Offset>(
              tween: Tween(end: _t),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              builder: (context, t, child) => Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0012)
                  ..rotateX(-t.dy * widget.maxTilt)
                  ..rotateY(t.dx * widget.maxTilt),
                child: Stack(
                  children: [
                    child!,
                    if (widget.glare)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 250),
                            opacity: _active ? 1 : 0,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                widget.borderRadius,
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: RadialGradient(
                                    center: Alignment(t.dx, t.dy),
                                    radius: 0.9,
                                    colors: [
                                      Colors.white.withValues(alpha: 0.16),
                                      Colors.white.withValues(alpha: 0),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              child: widget.child,
            ),
          ),
        );
      },
    );
  }
}

/// Text whose letters jump and change colour under the mouse / finger.
class HoverLetters extends StatefulWidget {
  const HoverLetters({
    super.key,
    required this.text,
    required this.style,
    this.hoverColor = BrandColors.lime,
  });

  final String text;
  final TextStyle style;
  final Color hoverColor;

  @override
  State<HoverLetters> createState() => _HoverLettersState();
}

class _HoverLettersState extends State<HoverLetters> {
  int? _hot;

  @override
  Widget build(BuildContext context) {
    final chars = widget.text.characters.toList();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < chars.length; i++)
          MouseRegion(
            onEnter: (_) => setState(() => _hot = i),
            onExit: (_) => setState(() => _hot = _hot == i ? null : _hot),
            child: GestureDetector(
              onTapDown: (_) => setState(() => _hot = i),
              onTapUp: (_) => setState(() => _hot = null),
              onTapCancel: () => setState(() => _hot = null),
              child: _Letter(
                char: chars[i],
                style: widget.style,
                hoverColor: widget.hoverColor,
                // Neighbours lift a little too, for a wave.
                lift: _hot == null
                    ? 0
                    : (1 - (i - _hot!).abs() / 3).clamp(0.0, 1.0),
              ),
            ),
          ),
      ],
    );
  }
}

class _Letter extends StatelessWidget {
  const _Letter({
    required this.char,
    required this.style,
    required this.hoverColor,
    required this.lift,
  });

  final String char;
  final TextStyle style;
  final Color hoverColor;
  final double lift;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: lift),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      builder: (context, v, _) => Transform.translate(
        offset: Offset(0, -(style.fontSize ?? 100) * 0.12 * v),
        child: Text(
          char,
          style: style.copyWith(
            color: Color.lerp(style.color, hoverColor, v.clamp(0.0, 1.0)),
          ),
        ),
      ),
    );
  }
}

/// A soft lime ring that trails the mouse pointer (desktop only).
class CursorGlow extends StatefulWidget {
  const CursorGlow({super.key, required this.child});

  final Widget child;

  @override
  State<CursorGlow> createState() => _CursorGlowState();
}

class _CursorGlowState extends State<CursorGlow> {
  final ValueNotifier<Offset?> _pos = ValueNotifier(null);
  bool _down = false;

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerHover: (e) {
        if (e.kind == PointerDeviceKind.mouse) _pos.value = e.localPosition;
      },
      onPointerMove: (e) {
        if (e.kind == PointerDeviceKind.mouse) _pos.value = e.localPosition;
      },
      onPointerDown: (e) {
        if (e.kind == PointerDeviceKind.mouse) setState(() => _down = true);
      },
      onPointerUp: (_) => setState(() => _down = false),
      child: MouseRegion(
        onExit: (_) => _pos.value = null,
        child: Stack(
          children: [
            // Own layers: the ring moving never repaints the page under it.
            RepaintBoundary(child: widget.child),
            ValueListenableBuilder<Offset?>(
              valueListenable: _pos,
              builder: (context, pos, _) {
                if (pos == null) return const SizedBox.shrink();
                final d = _down ? 22.0 : 34.0;
                final target = Offset(pos.dx - d / 2, pos.dy - d / 2);
                // Same 140 ms ease-out follow as before, but applied as a
                // transform (compositor) instead of re-positioning in
                // layout on every mouse move.
                return Positioned(
                  left: 0,
                  top: 0,
                  child: RepaintBoundary(
                    child: TweenAnimationBuilder<Offset>(
                      tween: Tween(begin: target, end: target),
                      duration: const Duration(milliseconds: 140),
                      curve: Curves.easeOut,
                      builder: (context, o, child) =>
                          Transform.translate(offset: o, child: child),
                      child: IgnorePointer(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: d,
                          height: d,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: BrandColors.lime.withValues(alpha: 0.85),
                              width: 1.6,
                            ),
                            color: BrandColors.lime.withValues(
                              alpha: _down ? 0.28 : 0.08,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
