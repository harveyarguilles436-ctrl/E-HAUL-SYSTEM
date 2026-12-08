import 'package:flutter/gestures.dart' show PointerDeviceKind;

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/brand_colors.dart';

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

/// Reveals its child smoothly once it scrolls into view: it rises, fades
/// up and comes into focus on a long ease-out. With [mask] the child slides
/// up from behind its own bottom edge instead (for headlines). The reveal
/// plays on its own clock, so it stays smooth however fast the page is
/// scrolled, and resets once the child is back below the screen so it
/// plays again on the next scroll down.
class Reveal extends StatefulWidget {
  const Reveal({
    super.key,
    required this.child,
    this.offset = 48,
    this.delay = 0,
    this.mask = false,
  });

  final Widget child;

  /// Vertical slide distance in logical pixels (ignored with [mask]).
  final double offset;

  /// Stagger: 0.1 starts the reveal about 150 ms later.
  final double delay;

  /// Slide up from behind a clip edge instead of fading in place.
  final bool mask;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  static const _playMs = 1100;

  late final _delayMs = (widget.delay * 1500).round();
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _delayMs + _playMs),
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Interval(
      _delayMs / (_delayMs + _playMs),
      1,
      curve: Curves.easeOutQuart,
    ),
  );
  ScrollController? _scroll;
  bool _queued = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = LandingScrollScope.maybeOf(context);
    if (next == _scroll) return;
    _scroll?.removeListener(_onScroll);
    _scroll = next;
    if (next == null) {
      _c.value = 1;
      return;
    }
    next.addListener(_onScroll);
    _onScroll();
  }

  @override
  void dispose() {
    _scroll?.removeListener(_onScroll);
    _c.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      _measure();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _measure() {
    if (!mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return;
    final viewportBox =
        Scrollable.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    final top = box.localToGlobal(Offset.zero, ancestor: viewportBox).dy;
    final vh = viewportBox?.size.height ?? MediaQuery.sizeOf(context).height;
    if (top + box.size.height < 0) {
      // Jumped past it: just show it.
      if (!_c.isAnimating && _c.value < 1) _c.value = 1;
    } else if (top < vh * 0.9) {
      if (_c.status == AnimationStatus.dismissed) _c.forward();
    } else if (top > vh + 40 && _c.value > 0) {
      // Back below the screen: ready to play again.
      _c.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = RepaintBoundary(child: widget.child);
    return AnimatedBuilder(
      animation: _t,
      child: child,
      builder: (context, child) {
        final t = _t.value;
        if (t >= 1) return child!;
        final far = 1 - t;
        final blur = 7 * far;
        Widget out = child!;
        if (blur > 0.3) {
          out = ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: out,
          );
        }
        if (widget.mask) {
          return ClipRect(
            child: FractionalTranslation(
              translation: Offset(0, 0.9 * far),
              child: Opacity(opacity: t.clamp(0.0, 1.0), child: out),
            ),
          );
        }
        return Opacity(
          opacity: Curves.easeOut.transform(t.clamp(0.0, 1.0)),
          child: Transform(
            alignment: Alignment.bottomCenter,
            transform: Matrix4.translationValues(0, widget.offset * far, 0)
              ..scaleByDouble(1 - 0.04 * far, 1 - 0.04 * far, 1, 1),
            child: out,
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
