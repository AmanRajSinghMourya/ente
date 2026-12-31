import "dart:async";
import "dart:math" as math;
import "dart:ui";

import "package:photos/ui/tools/collage/editor/collage_document.dart";

const _maxZoom = 4.0;
const _cropToleranceSquared = 1e-12;

void paintCollagePhoto(
  Canvas canvas,
  Rect rect,
  Image image,
  CollagePhoto photo,
) {
  if (rect.isEmpty) return;
  final size = Size(image.width.toDouble(), image.height.toDouble());
  final crop = CollageCrop(photo, size, rect.size);
  final offset = crop.offset;
  canvas
    ..save()
    ..clipRect(rect)
    ..translate(rect.center.dx + offset.dx, rect.center.dy + offset.dy)
    ..scale(crop.scale)
    ..drawImage(
      image,
      -size.center(Offset.zero),
      Paint()..filterQuality = FilterQuality.medium,
    )
    ..restore();
}

CollagePhoto reframePhoto(
  CollagePhoto photo, {
  required Size image,
  required Size cell,
  required Offset from,
  required Offset to,
  required double zoom,
}) {
  final before = CollageCrop(photo, image, cell);
  final nextZoom = zoom.clamp(1.0, _maxZoom);
  final nextScale = before.scale * nextZoom / photo.zoom;
  final center = cell.center(Offset.zero);
  final target =
      before.center +
      (from - center) / before.scale -
      (to - center) / nextScale;
  final clamped = before.clamp(target, nextScale);
  if (photo.zoom == nextZoom &&
      (clamped - before.center).distanceSquared < _cropToleranceSquared) {
    return photo;
  }
  return CollagePhoto(
    photo.file,
    focus: Offset(
      clamped.dx / before.size.width,
      clamped.dy / before.size.height,
    ),
    zoom: nextZoom,
  );
}

class CollageCrop {
  CollageCrop(CollagePhoto photo, this.size, this.cell) {
    scale =
        math.max(cell.width / size.width, cell.height / size.height) *
        photo.zoom;
    center = clamp(
      Offset(photo.focus.dx * size.width, photo.focus.dy * size.height),
      scale,
    );
  }

  final Size size;
  final Size cell;
  late final double scale;
  late final Offset center;

  Offset get offset => (size.center(Offset.zero) - center) * scale;

  Offset clamp(Offset point, double scale) {
    final dx = math.min(size.width / 2, cell.width / (2 * scale));
    final dy = math.min(size.height / 2, cell.height / (2 * scale));
    return Offset(
      point.dx.clamp(dx, size.width - dx),
      point.dy.clamp(dy, size.height - dy),
    );
  }
}

Future<Image> rasterizeCollage(
  Size size,
  FutureOr<void> Function(Canvas) draw,
) async {
  final recorder = PictureRecorder();
  Picture? picture;
  try {
    await draw(Canvas(recorder));
    picture = recorder.endRecording();
    return await picture.toImage(
      math.max(1, size.width.round()),
      math.max(1, size.height.round()),
    );
  } finally {
    (picture ?? recorder.endRecording()).dispose();
  }
}
