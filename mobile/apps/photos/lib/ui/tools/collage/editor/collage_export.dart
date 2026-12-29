import "dart:async";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter_image_compress/flutter_image_compress.dart";
import "package:photos/ui/tools/collage/editor/collage_document.dart";
import "package:photos/ui/tools/collage/editor/collage_images.dart";
import "package:photos/ui/tools/collage/editor/collage_painter.dart";

const _exportSide = 4096;

Future<Uint8List> exportCollage(CollageDocument document) async {
  final image = await renderCollage(document);
  final width = image.width;
  final height = image.height;
  final ByteData? png;
  try {
    png = await image.toByteData(format: ui.ImageByteFormat.png);
  } finally {
    image.dispose();
  }
  if (png == null) throw StateError("Could not encode the collage");
  return FlutterImageCompress.compressWithList(
    Uint8List.sublistView(png),
    minWidth: width,
    minHeight: height,
    quality: 95,
    format: CompressFormat.jpeg,
  );
}

Future<ui.Image> renderCollage(CollageDocument document) async {
  final ratio = document.ratio;
  final size = ratio >= 1
      ? ui.Size(_exportSide.toDouble(), (_exportSide / ratio).roundToDouble())
      : ui.Size((_exportSide * ratio).roundToDouble(), _exportSide.toDouble());
  final frame = document.frame;
  final geometry = document.layout.geometry(size, frame);
  return _rasterize(size, (canvas) async {
    canvas.drawColor(frame.color, ui.BlendMode.src);
    if (frame.corners > 0) {
      canvas.clipRRect(geometry.pageCorners.toRRect(ui.Offset.zero & size));
    }
    for (final (index, cell) in geometry.cells.indexed) {
      final rect = cell.rect;
      final bounds = ui.Rect.fromLTRB(
        rect.left.roundToDouble(),
        rect.top.roundToDouble(),
        rect.right.roundToDouble(),
        rect.bottom.roundToDouble(),
      );
      final tile = await _renderTile(document.photos[index], bounds.size);
      try {
        if (frame.corners > 0) {
          canvas
            ..save()
            ..clipRRect(cell.corners.toRRect(bounds));
        }
        canvas.drawImage(tile, bounds.topLeft, ui.Paint());
        if (frame.corners > 0) canvas.restore();
      } finally {
        tile.dispose();
      }
    }
  });
}

Future<ui.Image> _renderTile(CollagePhoto photo, ui.Size size) async {
  final original = await loadCollageImage(
    photo.file,
    _exportSide,
    cover: (photo.turns.isOdd ? size.flipped : size) * photo.zoom,
  );
  try {
    return await _rasterize(size, (canvas) {
      paintCollagePhoto(canvas, ui.Offset.zero & size, original, photo);
    });
  } finally {
    original.dispose();
  }
}

Future<ui.Image> _rasterize(
  ui.Size size,
  FutureOr<void> Function(ui.Canvas) draw,
) async {
  final recorder = ui.PictureRecorder();
  ui.Picture? picture;
  try {
    await draw(ui.Canvas(recorder));
    picture = recorder.endRecording();
    return await picture.toImage(size.width.toInt(), size.height.toInt());
  } finally {
    (picture ?? recorder.endRecording()).dispose();
  }
}
