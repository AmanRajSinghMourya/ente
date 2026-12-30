import "dart:math" as math;

import "package:ente_components/ente_components.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/ui/tools/collage/editor/collage_art.dart";
import "package:photos/ui/tools/collage/editor/collage_colors.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";

class CollageStyleIcon extends StatelessWidget {
  const CollageStyleIcon(this.style, {super.key})
    : count = 4,
      shape = null,
      flip = 0;

  const CollageStyleIcon.layout(
    this.style,
    this.count,
    this.shape,
    this.flip, {
    super.key,
  });

  final CollageStyle style;
  final int count;
  final CollageShape? shape;
  final int flip;

  @override
  Widget build(BuildContext context) {
    final ratio = shape?.ratio;
    if (ratio != null) {
      final size = Size(30 * ratio, 30);
      return CustomPaint(
        size: size,
        painter: _StylePainter(
          style.geometry(count, size, flip, style.frame),
          ink: context.componentColors.iconColor,
        ),
      );
    }

    const size = Size.square(44);
    final page = switch (style) {
      CollageStyle.stamps => "stamps-page.jpg",
      CollageStyle.magnets => "wall-page.jpg",
      _ => null,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: CustomPaint(
        foregroundPainter: _StylePainter(
          style.geometry(count, size, flip, style.frame),
        ),
        child: page == null
            ? Container(
                width: size.width,
                height: size.height,
                decoration: BoxDecoration(
                  color: style.frame.color,
                  gradient: style == CollageStyle.torn
                      ? const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF6FA6A8), Color(0xFF3C7F7D)],
                          stops: [0.62, 0.62],
                        )
                      : null,
                ),
              )
            : Image.asset(
                "assets/collage/$page",
                width: size.width,
                height: size.height,
                fit: BoxFit.cover,
                cacheWidth:
                    (size.width * MediaQuery.devicePixelRatioOf(context))
                        .round(),
              ),
      ),
    );
  }
}

class _StylePainter extends CustomPainter {
  const _StylePainter(this.geometry, {this.ink});

  final CollageGeometry geometry;
  final Color? ink;

  @override
  void paint(Canvas canvas, Size size) {
    const greys = [
      Color(0xFF8F8F8F),
      Color(0xFFA9A9A9),
      Color(0xFF7D7D7D),
      Color(0xFF9C9C9C),
    ];
    final paint = Paint();
    for (final (i, cell) in geometry.cells.indexed) {
      final rect = cell.rect;
      if (cell.isPage) {
        if (ink != null) {
          canvas.drawRect(rect, paint..color = ink!.withValues(alpha: 0.38));
        }
        continue;
      }
      canvas
        ..save()
        ..translate(rect.center.dx, rect.center.dy)
        ..rotate(cell.angle * math.pi / 180);
      final box = rect.shift(-rect.center);
      if (ink == null && cell.pad > 0) {
        paint.color = collageWhite;
        if (cell.mat == CollageMat.stamp) {
          final paper = box.inflate(1.7);
          canvas.drawPath(
            collageStampPath(
              paper,
              across: (paper.width / 3).round(),
              down: (paper.height / 3).round(),
              hole: 0.85,
            ),
            paint,
          );
        } else {
          canvas.drawRRect(cell.corners.toRRect(box.inflate(2)), paint);
        }
      }
      paint.color = ink ?? greys[i];
      canvas
        ..drawRRect(
          cell.corners.toRRect(ink == null ? box : box.deflate(0.5)),
          paint,
        )
        ..restore();
    }
    if (ink != null) return;
    for (final magnet in geometry.magnets) {
      canvas.drawCircle(
        magnet.rect.center,
        magnet.rect.width * 0.62,
        paint..color = magnet.color,
      );
    }
    final bars = geometry.grain?.bars;
    if (bars != null) {
      for (final (i, color) in collageGrainBars.indexed) {
        canvas.drawRect(
          Rect.fromLTWH(
            bars.left,
            bars.top + i * bars.height * 0.36,
            bars.width,
            bars.height * 0.28,
          ),
          paint..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StylePainter oldDelegate) =>
      oldDelegate.geometry != geometry || oldDelegate.ink != ink;
}
