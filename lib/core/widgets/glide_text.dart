import 'package:flutter/material.dart';

import 'flight_clip.dart';

/// Hero tags of the big "WE TRANSPORT" / "SOLUTIONS" headlines.
abstract final class GlideTags {
  static const weTransport = 'headline-we-transport';
  static const solutions = 'headline-solutions';
}

/// A headline that glides between pages: the same [tag] on two pages makes
/// the text slide and resize from one position to the other (both ways)
/// instead of cutting. Both ends should show the same [text] in the same
/// typeface so only position, size and colour change.
class GlideText extends StatelessWidget {
  const GlideText({
    super.key,
    required this.tag,
    required this.text,
    required this.style,
    this.occluder,
  });

  final Object tag;
  final String text;
  final TextStyle style;

  /// Panel the text must stay behind while flying (see [FlightClip]).
  final GlobalKey? occluder;

  @override
  Widget build(BuildContext context) {
    return Hero(
      tag: tag,
      createRectTween: (begin, end) => RectTween(begin: begin, end: end),
      flightShuttleBuilder: _shuttle,
      child: _GlideLabel(text: text, style: style, occluder: occluder),
    );
  }

  static Widget _shuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    _GlideLabel labelOf(BuildContext c) =>
        (c.widget as Hero).child as _GlideLabel;
    final push = direction == HeroFlightDirection.push;
    final lower = labelOf(push ? fromHeroContext : toHeroContext);
    final upper = labelOf(push ? toHeroContext : fromHeroContext);
    return FlightClip(
      occluder: upper.occluder ?? lower.occluder,
      animation: animation,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) => Material(
          type: MaterialType.transparency,
          child: FittedBox(
            // Same text and typeface at both ends, so the aspect ratio
            // matches and "fill" is a uniform scale.
            fit: BoxFit.fill,
            child: Text(
              upper.text,
              maxLines: 1,
              softWrap: false,
              style: upper.style.copyWith(
                color: Color.lerp(
                  lower.style.color,
                  upper.style.color,
                  animation.value,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlideLabel extends StatelessWidget {
  const _GlideLabel({required this.text, required this.style, this.occluder});

  final String text;
  final TextStyle style;
  final GlobalKey? occluder;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Text(text, maxLines: 1, softWrap: false, style: style),
    );
  }
}
