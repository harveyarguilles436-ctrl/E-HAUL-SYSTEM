import 'package:flutter/material.dart';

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

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_measure);
  }

  @override
  void didUpdateWidget(covariant ScrollProgressBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_measure);
      widget.controller.addListener(_measure);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_measure);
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
    if (!next.sameAs(_scroll)) setState(() => _scroll = next);
  }

  @override
  Widget build(BuildContext context) {
    // Re-measure after layout (first frame, window resizes, content changes).
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    return widget.builder(context, _scroll);
  }
}
