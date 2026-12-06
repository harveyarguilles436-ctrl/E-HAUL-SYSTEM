import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Where a section sits relative to the scroll viewport.
@immutable
class SectionScroll {
  const SectionScroll({
    required this.top,
    required this.height,
    required this.viewport,
  });

  static const zero = SectionScroll(top: 0, height: 0, viewport: 1);

  /// Distance from the viewport's top edge to the section's top edge.
  final double top;
  final double height;
  final double viewport;

  /// 0 when the section's top touches the bottom of the viewport,
  /// 1 when its bottom leaves the top of the viewport.
  double get pass =>
      ((viewport - top) / (viewport + height)).clamp(0.0, 1.0).toDouble();

  /// 0 when the section's top enters from the bottom, 1 once its top has
  /// travelled [distance] (fraction of viewport) upwards.
  double enter([double distance = 0.7]) =>
      ((viewport - top) / (viewport * distance)).clamp(0.0, 1.0).toDouble();

  /// -1 = entirely above the viewport, 1 = entirely below, 0 = visible.
  int get side => top + height <= 0
      ? -1
      : top >= viewport
      ? 1
      : 0;

  bool sameAs(SectionScroll o) =>
      (top - o.top).abs() < 0.5 &&
      (height - o.height).abs() < 0.5 &&
      (viewport - o.viewport).abs() < 0.5;
}

/// Rebuilds [builder] whenever the page scrolls, reporting where this
/// section is inside the viewport. Works with mouse wheel, trackpad,
/// scrollbar drag and touch alike, because it simply listens to the
/// page's [ScrollController].
class ScrollProgressBuilder extends StatefulWidget {
  const ScrollProgressBuilder({
    super.key,
    required this.controller,
    required this.builder,
  });

  final ScrollController controller;
  final Widget Function(BuildContext context, SectionScroll scroll) builder;

  @override
  State<ScrollProgressBuilder> createState() => _ScrollProgressBuilderState();
}

class _ScrollProgressBuilderState extends State<ScrollProgressBuilder> {
  SectionScroll _scroll = SectionScroll.zero;
  bool _built = false;
  bool _frameQueued = false;
  bool _postFrameQueued = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
  }

  /// Scroll events can arrive several times per frame (wheel, trackpad);
  /// measure once per frame, right before it is built — the same frame the
  /// new offset is painted in.
  void _onScroll() {
    // Animated scrolls (flings, ensureVisible) move the offset inside the
    // frame itself: measure right away so pinned content never lags.
    if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.idle) {
      _measure();
      return;
    }
    if (_frameQueued) return;
    _frameQueued = true;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _frameQueued = false;
      _measure();
    });
  }

  @override
  void didUpdateWidget(covariant ScrollProgressBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  void _measure() {
    if (!mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return;
    final scrollable = Scrollable.maybeOf(context);
    final viewportBox = scrollable?.context.findRenderObject() as RenderBox?;
    final top = box.localToGlobal(Offset.zero, ancestor: viewportBox).dy;
    final viewport =
        viewportBox?.size.height ?? MediaQuery.sizeOf(context).height;
    final next = SectionScroll(
      top: top,
      height: box.size.height,
      viewport: viewport,
    );
    if (next.sameAs(_scroll)) return;
    // Off-screen containment: while the section stays entirely above or
    // below the viewport every scroll-driven value is clamped to the same
    // end state, so rebuilding it would draw identical pixels. Track the
    // position silently and rebuild again once it nears the viewport.
    final hidden =
        _built &&
        next.side != 0 &&
        next.side == _scroll.side &&
        (next.viewport - _scroll.viewport).abs() < 0.5 &&
        (next.height - _scroll.height).abs() < 0.5;
    if (hidden) {
      _scroll = next;
      return;
    }
    setState(() => _scroll = next);
  }

  @override
  Widget build(BuildContext context) {
    _built = true;
    // Re-measure after layout (first frame, window resizes, content
    // changes) — at most once per frame.
    if (!_postFrameQueued) {
      _postFrameQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _postFrameQueued = false;
        _measure();
      });
    }
    return widget.builder(context, _scroll);
  }
}
