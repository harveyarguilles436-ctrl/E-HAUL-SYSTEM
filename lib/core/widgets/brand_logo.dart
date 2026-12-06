import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../theme/brand_colors.dart';

// ╔══════════════════════════════════════════════════════════════════════════╗
// ║  LOGO SLOT — the official Express Waste "e" emblem.                      ║
// ║                                                                          ║
// ║  Every logo on the landing page (nav bar, truck branding and            ║
// ║  footer) comes from [kLogoAsset]: the green-leaf + blue-swoosh "e" cut   ║
// ║  out on a transparent background — logo only, no badge. Replace the PNG ║
// ║  (or this path) to update the logo everywhere.                           ║
// ║  If the asset fails to load, a vector fallback is painted.               ║
// ╚══════════════════════════════════════════════════════════════════════════╝
const String kLogoAsset = 'assets/images/logo_emblem.png';

/// Loads the emblem once as a `ui.Image` for use inside CustomPainters
/// (e.g. the logo embossed on the truck body).
abstract final class BrandLogoImage {
  static ui.Image? _image;
  static Future<ui.Image?>? _loading;

  static ui.Image? get cached => _image;

  /// The emblem's soft drop shadow, blurred once up front (see
  /// [paintLogoEmblem]). Drawing this bitmap each frame looks identical to
  /// blurring a layer every frame but costs a single image draw.
  static ui.Image? _shadow;
  static ui.Image? _shadowOf;

  /// Shadow bitmap for [img]; covers the logo rect inflated by 20% per side.
  static ui.Image? shadowFor(ui.Image img) {
    if (_shadowOf == img) return _shadow;
    _shadowOf = img;
    try {
      const w = 130.0, res = 2.0; // logo rect size on the truck, @2x
      const inflate = w * 0.2, side = w + 2 * inflate;
      final rec = ui.PictureRecorder();
      final c = Canvas(rec)..scale(res);
      c.saveLayer(
        const Rect.fromLTWH(0, 0, side, side),
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: w * 0.025,
            sigmaY: w * 0.025,
          ),
      );
      paintImage(
        canvas: c,
        rect: const Rect.fromLTWH(inflate + w * 0.03, inflate + w * 0.05, w, w),
        image: img,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        colorFilter: ColorFilter.mode(
          Colors.black.withValues(alpha: 0.45),
          BlendMode.srcIn,
        ),
      );
      c.restore();
      final px = (side * res).ceil();
      _shadow = rec.endRecording().toImageSync(px, px);
    } catch (_) {
      _shadow = null;
    }
    return _shadow;
  }

  static Future<ui.Image?> load() => _loading ??= () async {
    try {
      final data = await rootBundle.load(kLogoAsset);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      _image = (await codec.getNextFrame()).image;
      shadowFor(_image!);
    } catch (_) {
      _image = null;
    }
    return _image;
  }();
}

/// The official Express Waste "e" emblem — logo only, transparent, no
/// background badge. Works on light and dark surfaces.
class BrandLogoMark extends StatelessWidget {
  const BrandLogoMark({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Image.asset(
        kLogoAsset,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => CustomPaint(painter: LogoMarkPainter()),
      ),
    );
  }
}

/// Paints the bare emblem inside [rect] on a canvas (used for the logo on
/// the 3D truck body). [shadow] adds a soft drop shadow so it reads as
/// embossed into the paint.
void paintLogoEmblem(
  Canvas canvas,
  Rect rect, {
  ui.Image? image,
  bool shadow = true,
}) {
  final img = image ?? BrandLogoImage.cached;
  void draw(Rect r, {ColorFilter? filter}) {
    if (img != null) {
      paintImage(
        canvas: canvas,
        rect: r,
        image: img,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        colorFilter: filter,
      );
    } else {
      canvas.save();
      canvas.translate(r.left, r.top);
      LogoMarkPainter().paint(canvas, r.size);
      canvas.restore();
    }
  }

  if (shadow && img != null) {
    final shadowImg = BrandLogoImage.shadowFor(img);
    if (shadowImg != null) {
      // Pre-blurred bitmap (built once) — same look as the per-frame
      // blurred layer, without re-rendering a filter every frame.
      final area = rect.inflate(rect.width * 0.2);
      canvas.drawImageRect(
        shadowImg,
        Rect.fromLTWH(
          0,
          0,
          shadowImg.width.toDouble(),
          shadowImg.height.toDouble(),
        ),
        area,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
  }
  draw(rect);
}

/// Logo mark + company name lockup used in the nav bar and footer.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.onDark = false, this.markSize = 40});

  final bool onDark;
  final double markSize;

  @override
  Widget build(BuildContext context) {
    final ink = onDark ? BrandColors.white : BrandColors.ink;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BrandLogoMark(size: markSize),
        const SizedBox(width: 10),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'EXPRESS',
              style: TextStyle(
                fontSize: markSize * 0.46,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
                color: onDark ? BrandColors.lime : BrandColors.leaf,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'WASTE SOLUTIONS, INC.',
              style: TextStyle(
                fontSize: markSize * 0.2,
                height: 1,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: onDark ? ink : BrandColors.royal,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Fallback vector approximation of the Express Waste "e" mark: blue leaves on the
/// left, a lime-to-leaf-green "e" swirl and a royal-blue base swoosh.
class LogoMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.save();
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);
    Offset p(double x, double y) => Offset(x * s, y * s);
    final rect = Offset.zero & Size(s, s);

    final blue = Paint()
      ..shader = const LinearGradient(
        colors: [BrandColors.electric, BrandColors.royal],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(rect);

    // Tall blue leaf.
    canvas.drawPath(
      Path()
        ..moveTo(p(0.30, 0.80).dx, p(0.30, 0.80).dy)
        ..quadraticBezierTo(
          p(0.06, 0.42).dx,
          p(0.06, 0.42).dy,
          p(0.44, 0.05).dx,
          p(0.44, 0.05).dy,
        )
        ..quadraticBezierTo(
          p(0.26, 0.40).dx,
          p(0.26, 0.40).dy,
          p(0.30, 0.80).dx,
          p(0.30, 0.80).dy,
        )
        ..close(),
      blue,
    );

    // Small blue leaf.
    canvas.drawPath(
      Path()
        ..moveTo(p(0.22, 0.66).dx, p(0.22, 0.66).dy)
        ..quadraticBezierTo(
          p(0.02, 0.56).dx,
          p(0.02, 0.56).dy,
          p(0.07, 0.34).dx,
          p(0.07, 0.34).dy,
        )
        ..quadraticBezierTo(
          p(0.16, 0.48).dx,
          p(0.16, 0.48).dy,
          p(0.22, 0.66).dx,
          p(0.22, 0.66).dy,
        )
        ..close(),
      blue,
    );

    // Green "e" swirl.
    final green = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s * 0.11
      ..shader = const LinearGradient(
        colors: [BrandColors.lime, BrandColors.leaf],
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
      ).createShader(rect);
    final c = p(0.62, 0.48);
    final r = s * 0.24;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      0.05,
      -2 * 3.14159 * 0.86,
      false,
      green,
    );
    canvas.drawLine(
      Offset(c.dx - r * 0.85, c.dy),
      Offset(c.dx + r, c.dy),
      green..strokeWidth = s * 0.075,
    );

    // Base swoosh.
    canvas.drawPath(
      Path()
        ..moveTo(p(0.12, 0.84).dx, p(0.12, 0.84).dy)
        ..quadraticBezierTo(
          p(0.50, 1.04).dx,
          p(0.50, 1.04).dy,
          p(0.96, 0.78).dx,
          p(0.96, 0.78).dy,
        )
        ..quadraticBezierTo(
          p(0.52, 0.93).dx,
          p(0.52, 0.93).dy,
          p(0.12, 0.84).dx,
          p(0.12, 0.84).dy,
        )
        ..close(),
      blue,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant LogoMarkPainter oldDelegate) => false;
}
