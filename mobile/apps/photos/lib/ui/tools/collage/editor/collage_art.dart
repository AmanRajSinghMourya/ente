import "dart:math" as math;
import "dart:ui" as ui;

import "package:flutter/painting.dart";
import "package:flutter/services.dart";
import "package:photos/ui/tools/collage/editor/collage_colors.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";

class CollageArt {
  CollageArt._(this.style, this._images);

  final CollageStyle style;
  final Map<String, ui.Image> _images;

  static Future<CollageArt> load(CollageStyle style) async {
    final names = switch (style) {
      CollageStyle.none => const <String>[],
      CollageStyle.torn => const [
        "torn-wide.webp",
        "torn-tall.webp",
        "torn-square.webp",
        "torn-round.webp",
        "torn-daisy.webp",
      ],
      CollageStyle.stamps => const [
        "stamps-page.jpg",
        "stamps-shade.webp",
        "stamps-mark.webp",
      ],
      CollageStyle.magnets => const [
        "wall-page.jpg",
        "wall-shade.webp",
        "wall-magnet-1.webp",
        "wall-magnet-2.webp",
        "wall-magnet-3.webp",
        "wall-magnet-4.webp",
      ],
      CollageStyle.grain => const [
        "grain.webp",
        "fun-ball.webp",
        "fun-slice.webp",
      ],
    };
    final images = await Future.wait(
      names.map((name) async {
        final bytes = await rootBundle.load("assets/collage/$name");
        return decodeImageFromList(Uint8List.sublistView(bytes));
      }),
      cleanUp: (image) => image.dispose(),
    );
    return CollageArt._(style, Map.fromIterables(names, images));
  }

  void dispose() {
    for (final image in _images.values) {
      image.dispose();
    }
  }

  void paintPage(Canvas canvas, CollageGeometry geometry) {
    final page = Offset.zero & geometry.size;
    if (style == CollageStyle.stamps) {
      _draw(canvas, "stamps-page.jpg", page, BoxFit.cover);
      _draw(canvas, "stamps-shade.webp", page);
    } else if (style == CollageStyle.magnets) {
      _draw(canvas, "wall-page.jpg", page, BoxFit.cover);
    }
  }

  void paintCell(Canvas canvas, CollageGeometry geometry, CollageCell cell) {
    final unit = geometry.unit;
    if (cell.mat == CollageMat.stamp) {
      _paintStamp(canvas, cell.paper, unit);
    } else if (cell.mat != CollageMat.none) {
      _cutout(
        canvas,
        _images["torn-${cell.mat.name}.webp"]!,
        cell.paper,
        geometry.size.width / 358,
        _matShadow,
      );
    } else if (style == CollageStyle.magnets) {
      final rect = cell.corners.toRRect(cell.rect);
      for (final shadow in _photoShadows) {
        canvas.drawRRect(
          rect.shift(shadow.offset * unit),
          _shadowPaint(shadow, unit),
        );
      }
    }
  }

  void paintEdge(Canvas canvas, CollageGeometry geometry, CollageCell cell) {
    if (cell.isPage) {
      canvas.drawRect(cell.rect, Paint()..color = const Color(0x66000000));
    } else if (style == CollageStyle.magnets) {
      _paintBevel(
        canvas,
        cell.corners.toRRect(cell.rect),
        _point(geometry.size),
      );
    }
  }

  void paintOver(Canvas canvas, CollageGeometry geometry) {
    final size = geometry.size;
    final page = Offset.zero & size;
    final u = size.width / 100;
    canvas
      ..save()
      ..clipRect(page);
    switch (style) {
      case CollageStyle.none:
        break;
      case CollageStyle.torn:
        _sticker(
          canvas,
          "torn-daisy.webp",
          geometry.daisyCenter,
          u * 9.5,
          -14,
          _point(size),
        );
      case CollageStyle.stamps:
        _sticker(
          canvas,
          "stamps-mark.webp",
          geometry.postmarkCenter,
          geometry.postmark!.width * 312 / _ringDiameter,
          _postmarkAngle,
        );
      case CollageStyle.magnets:
        for (final magnet in geometry.magnets) {
          final rect = magnet.rect;
          for (final shadow in _magnetShadows) {
            canvas.drawOval(
              rect.shift(shadow.offset * geometry.unit),
              _shadowPaint(shadow, geometry.unit),
            );
          }
          canvas
            ..drawOval(rect, Paint()..color = magnet.color)
            ..save()
            ..clipRRect(
              RRect.fromRectAndRadius(rect, Radius.circular(rect.width / 2)),
            );
          _draw(canvas, "wall-magnet-${magnet.dome}.webp", rect);
          canvas.restore();
        }
        _draw(canvas, "wall-shade.webp", page, BoxFit.cover);
      case CollageStyle.grain:
        _paintGrain(canvas, geometry);
    }
    canvas.restore();
  }

  void _draw(
    Canvas canvas,
    String name,
    Rect rect, [
    BoxFit fit = BoxFit.fill,
  ]) => paintImage(canvas: canvas, image: _images[name]!, rect: rect, fit: fit);

  void _sticker(
    Canvas canvas,
    String name,
    Offset center,
    double width,
    double angle, [
    double? shadowScale,
  ]) {
    final image = _images[name]!;
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: width,
      height: width * image.height / image.width,
    );
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(angle * math.pi / 180);
    if (shadowScale == null) {
      _draw(canvas, name, rect);
    } else {
      _cutout(canvas, image, rect, shadowScale, _stickerShadow);
    }
    canvas.restore();
  }

  void _paintGrain(Canvas canvas, CollageGeometry geometry) {
    final size = geometry.size;
    final ball = geometry.grain!.ball;
    final slice = geometry.grain!.slice;
    _paintDoodles(canvas, geometry);
    _sticker(
      canvas,
      "fun-ball.webp",
      ball.center,
      ball.width,
      12,
      _point(size),
    );
    _sticker(
      canvas,
      "fun-slice.webp",
      slice.center,
      slice.width,
      -10,
      _point(size),
    );

    final grain = _images["grain.webp"]!;
    const tileWidth = 512 / 3;
    final scale = tileWidth * _point(size) / grain.width;
    final shader = ui.ImageShader(
      grain,
      TileMode.repeated,
      TileMode.repeated,
      Matrix4.diagonal3Values(scale, scale, 1).storage,
      filterQuality: FilterQuality.medium,
    );
    final page = Offset.zero & size;
    canvas
      ..drawRect(
        page,
        Paint()
          ..color = const Color(0xFF0E0C0A)
          ..blendMode = BlendMode.screen,
      )
      ..drawRect(
        page,
        Paint()
          ..color = const Color.fromRGBO(0, 0, 0, 0.3)
          ..shader = shader
          ..blendMode = BlendMode.overlay,
      );
    shader.dispose();
  }
}

double _point(Size size) {
  const reference = Size(358, 519);
  return math.max(size.width / reference.width, size.height / reference.height);
}

typedef _Shadow = ({Offset offset, double sigma, Color color});

const _Shadow _matShadow = (
  offset: Offset(0, 1),
  sigma: 2,
  color: Color.fromRGBO(0, 0, 0, 0.28),
);

const _Shadow _stickerShadow = (
  offset: Offset(0, 1),
  sigma: 1.5,
  color: Color.fromRGBO(0, 0, 0, 0.34),
);

const _stampShadows = <_Shadow>[
  (offset: Offset(8, 15), sigma: 12, color: Color.fromRGBO(20, 14, 18, 0.24)),
  (offset: Offset(3, 6), sigma: 4.5, color: Color.fromRGBO(20, 14, 18, 0.3)),
  (
    offset: Offset(1, 1.8),
    sigma: 1.25,
    color: Color.fromRGBO(20, 14, 18, 0.45),
  ),
];

const _photoShadows = <_Shadow>[
  (offset: Offset(12, 24), sigma: 17, color: Color.fromRGBO(74, 34, 4, 0.3)),
  (offset: Offset(2, 6), sigma: 4.5, color: Color.fromRGBO(74, 34, 4, 0.28)),
  (offset: Offset(0, 1), sigma: 1, color: Color.fromRGBO(74, 34, 4, 0.5)),
];

const _magnetShadows = <_Shadow>[
  (offset: Offset(14, 26), sigma: 14, color: Color.fromRGBO(40, 18, 0, 0.3)),
  (offset: Offset(5, 9), sigma: 5, color: Color.fromRGBO(40, 18, 0, 0.36)),
  (offset: Offset(1, 2), sigma: 1.5, color: Color.fromRGBO(30, 12, 0, 0.62)),
];

Paint _shadowPaint(_Shadow shadow, double unit) => Paint()
  ..color = shadow.color
  ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadow.sigma * unit);

void _cutout(
  Canvas canvas,
  ui.Image image,
  Rect rect,
  double unit,
  _Shadow shadow,
) {
  final sigma = shadow.sigma * unit;
  canvas.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    rect.shift(shadow.offset * unit),
    Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = ColorFilter.mode(shadow.color, BlendMode.srcIn)
      ..imageFilter = ui.ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: TileMode.decal,
      ),
  );
  paintImage(canvas: canvas, image: image, rect: rect, fit: BoxFit.fill);
}

const _stampHoleRadius = 8.6;

void _paintStamp(Canvas canvas, Rect rect, double unit) {
  final step = 27.4 * unit;
  final hole = _stampHoleRadius * unit;
  final paper = collageStampPath(
    rect,
    across: (rect.width / step).round(),
    down: (rect.height / step).round(),
    hole: hole,
  );
  final box = rect.deflate(hole / 3);
  for (final shadow in _stampShadows.take(2)) {
    canvas.drawRect(
      box.shift(shadow.offset * unit),
      _shadowPaint(shadow, unit),
    );
  }
  final edge = _stampShadows.last;
  canvas
    ..drawPath(paper.shift(edge.offset * unit), _shadowPaint(edge, unit))
    ..drawPath(paper, Paint()..color = collageWhite);
}

Path collageStampPath(
  Rect rect, {
  required int across,
  required int down,
  required double hole,
}) {
  final nx = math.max(2, across);
  final ny = math.max(2, down);
  var seed = (nx * 37 + ny * 101) * 97;
  double jitter() {
    const modulus = 2147483647;
    seed = (seed * 16807 + 11) % modulus;
    return (seed / modulus - 0.5) * hole / _stampHoleRadius;
  }

  final path = Path()..moveTo(rect.left, rect.top);
  void side(Offset from, Offset to, int holes, double turn) {
    final length = (to - from).distance;
    final along = Offset.fromDirection(turn);
    final start = length / holes * 0.78;
    for (var i = 0; i < holes; i++) {
      final at =
          start + i * (length - 2 * start) / (holes - 1) + jitter() * 0.8;
      final radius = hole + jitter() * 0.7;
      path.arcTo(
        Rect.fromCircle(center: from + along * at, radius: radius),
        turn + math.pi,
        -math.pi,
        false,
      );
    }
    path.lineTo(to.dx, to.dy);
  }

  side(rect.topLeft, rect.topRight, nx, 0);
  side(rect.topRight, rect.bottomRight, ny, math.pi / 2);
  side(rect.bottomRight, rect.bottomLeft, nx, math.pi);
  side(rect.bottomLeft, rect.topLeft, ny, -math.pi / 2);
  return path..close();
}

void _paintBevel(Canvas canvas, RRect photo, double width) {
  final r = photo.outerRect;
  final half = r.shortestSide / 2;
  if (half <= width) return;
  final topLeft = Offset(r.left + half, r.top + half);
  final topRight = Offset(r.right - half, r.top + half);
  final bottomLeft = Offset(r.left + half, r.bottom - half);
  final bottomRight = Offset(r.right - half, r.bottom - half);
  final sides = [
    (
      const Color.fromRGBO(255, 255, 255, 0.4),
      [r.bottomLeft, r.topLeft, r.topRight, topRight, topLeft, bottomLeft],
    ),
    (
      const Color.fromRGBO(0, 0, 0, 0.14),
      [r.topRight, r.bottomRight, bottomRight, topRight],
    ),
    (
      const Color.fromRGBO(0, 0, 0, 0.18),
      [r.bottomRight, r.bottomLeft, bottomLeft, bottomRight],
    ),
  ];
  for (final (color, points) in sides) {
    canvas
      ..save()
      ..clipPath(Path()..addPolygon(points, true))
      ..drawDRRect(photo, photo.deflate(width), Paint()..color = color)
      ..restore();
  }
}

const collageGrainBars = [
  Color(0xFFDFD95C),
  Color(0xFFAD8A43),
  Color(0xFFF1954F),
];

const _ringDiameter = 132;
const _postmarkAngle = -14.0;

extension CollageArtPlacement on CollageGeometry {
  Offset get daisyCenter {
    final photo = cells[1].rect;
    return Offset(
      photo.left - size.width * 0.005,
      photo.top + photo.height * 0.7,
    );
  }

  Offset get postmarkCenter {
    final ring = postmark!;
    return ring.center +
        Offset.fromDirection(
          _postmarkAngle * math.pi / 180,
          ring.width * 84 / _ringDiameter,
        );
  }

  ({
    double barHeight,
    double barStep,
    Offset zig,
    Offset curl,
    double curlMirror,
    List<Offset> stars,
  })
  get doodles {
    final bars = grain!.bars;
    final high = grain!.upper;
    final low = grain!.lower;
    final width = size.width;
    final right = bars.left > width * 0.4;
    final u = width / 100;
    final up = bars.top < size.height / 2;
    final sign = right ? 1.0 : -1.0;
    double far(double x) => right ? x : width - x;
    final gap = u * 1.3;
    final barHeight = (bars.height - 2 * gap) / 3;
    return (
      barHeight: barHeight,
      barStep: barHeight + gap,
      zig: Offset(
        right ? bars.right - u * 9 : bars.left + u * 2,
        bars.bottom - u * 1.5,
      ),
      curl: Offset(
        far((low.left < width / 2 ? low.left : width - low.right) - u * 1.2),
        math.min(low.top + u * 7, low.bottom - u * 23),
      ),
      curlMirror: sign,
      stars: [
        Offset((right ? high.right : high.left) + sign * u * 4.5, high.top - u),
        Offset(
          right ? high.left - u * 5 : high.right + u * 5,
          size.height * 0.1 + u * (up || cells.length > 6 ? -4.5 : 0.6),
        ),
        Offset(far(u * 5), size.height * 0.5),
        Offset(
          right ? bars.right + u * 4 : bars.left - u * 4,
          bars.top + u * 2,
        ),
        Offset(
          width / 2 + sign * u * 3,
          up ? size.height * 0.93 : bars.bottom + u * 5,
        ),
      ],
    );
  }
}

void _paintDoodles(Canvas canvas, CollageGeometry geometry) {
  final size = geometry.size;
  final bars = geometry.grain!.bars;
  final doodles = geometry.doodles;
  final u = size.width / 100;
  for (final (i, color) in collageGrainBars.indexed) {
    canvas.drawRect(
      Rect.fromLTWH(
        bars.left,
        bars.top + i * doodles.barStep,
        bars.width,
        doodles.barHeight,
      ),
      Paint()..color = color,
    );
  }

  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  canvas
    ..save()
    ..translate(doodles.zig.dx, doodles.zig.dy)
    ..scale(u)
    ..drawPath(
      Path()
        ..moveTo(0, 3)
        ..cubicTo(2, -2, 3.6, -6, 5, -4)
        ..cubicTo(6, -2, 4, 3, 6, 3)
        ..cubicTo(8, 3, 9, -5, 11, -3.6)
        ..cubicTo(12, -2, 10.6, 2, 12.4, 2.2)
        ..cubicTo(14.4, 2.2, 16, -3, 18.4, -7.6)
        ..moveTo(14.6, -6)
        ..lineTo(18.6, -8)
        ..lineTo(18.8, -3.4),
      stroke
        ..color = const Color(0xFFA5D2DC)
        ..strokeWidth = 1.5,
    )
    ..restore()
    ..save()
    ..translate(doodles.curl.dx, doodles.curl.dy)
    ..scale(doodles.curlMirror * u, u)
    ..drawPath(
      Path()
        ..moveTo(2.4, -4)
        ..cubicTo(3.6, 1, -1, 4.4, -2.4, 2.4)
        ..cubicTo(-3.4, 0.4, 0.6, -0.8, 0.8, 2.4)
        ..cubicTo(1, 5.6, -2.6, 8.4, -5, 9.8)
        ..moveTo(-4.6, 6)
        ..lineTo(-5.2, 10)
        ..lineTo(-1.2, 10.4),
      stroke
        ..color = const Color(0xFFC9CC4E)
        ..strokeWidth = 1.05,
    )
    ..restore();

  void sparkle(Offset center, double radius, Color color) {
    final Offset(dx: x, dy: y) = center;
    final near = radius * 0.12;
    final side = radius * 0.72;
    canvas.drawPath(
      Path()
        ..moveTo(x, y - radius)
        ..quadraticBezierTo(x + near, y - near, x + side, y)
        ..quadraticBezierTo(x + near, y + near, x, y + radius)
        ..quadraticBezierTo(x - near, y + near, x - side, y)
        ..quadraticBezierTo(x - near, y - near, x, y - radius)
        ..close(),
      stroke
        ..color = color
        ..strokeWidth = radius * 0.2,
    );
  }

  sparkle(doodles.stars[0], u * 2.1, const Color(0xFF7D8A3C));
  sparkle(doodles.stars[1], u * 2.4, const Color(0xFFF1954F));
  sparkle(doodles.stars[2], u * 2, const Color(0xFFF1954F));
  sparkle(doodles.stars[3], u * 1.7, const Color(0xFFE9B04F));
  sparkle(doodles.stars[4], u * 1.6, const Color(0xFF4F9A6A));
}
