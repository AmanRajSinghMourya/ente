import "dart:async";
import "dart:math" as math;
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/painting.dart" show BorderRadius;
import "package:flutter_image_compress/flutter_image_compress.dart";
import "package:photos/ui/tools/collage/editor/collage_art.dart";
import "package:photos/ui/tools/collage/editor/collage_document.dart";
import "package:photos/ui/tools/collage/editor/collage_images.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";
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
  final geometry = document.geometry(size);
  final art = await CollageArt.load(document.style);
  try {
    return await _rasterize(size, (canvas) async {
      canvas.drawColor(document.frame.color, ui.BlendMode.src);
      if (geometry.pageCorners != BorderRadius.zero) {
        canvas.clipRRect(geometry.pageCorners.toRRect(ui.Offset.zero & size));
      }
      art.paintPage(canvas, geometry);
      for (final (index, cell) in geometry.cells.indexed) {
        final rect = cell.rect;
        final bounds = cell.angle == 0 && cell.mat == CollageMat.none
            ? ui.Rect.fromLTRB(
                rect.left.roundToDouble(),
                rect.top.roundToDouble(),
                rect.right.roundToDouble(),
                rect.bottom.roundToDouble(),
              )
            : rect;
        final tile = await _renderTile(
          document.photos[index],
          ui.Size(bounds.width.roundToDouble(), bounds.height.roundToDouble()),
        );
        try {
          canvas.save();
          if (cell.angle != 0) {
            canvas
              ..translate(rect.center.dx, rect.center.dy)
              ..rotate(cell.angle * math.pi / 180)
              ..translate(-rect.center.dx, -rect.center.dy);
          }
          art.paintCell(canvas, geometry, cell);
          canvas.save();
          if (cell.angle != 0 || cell.corners != BorderRadius.zero) {
            canvas.clipRRect(cell.corners.toRRect(bounds));
          }
          canvas.drawImageRect(
            tile,
            ui.Rect.fromLTWH(
              0,
              0,
              tile.width.toDouble(),
              tile.height.toDouble(),
            ),
            bounds,
            ui.Paint()..filterQuality = ui.FilterQuality.low,
          );
          canvas.restore();
          art.paintEdge(canvas, geometry, cell);
          canvas.restore();
        } finally {
          tile.dispose();
        }
      }
      art.paintOver(canvas, geometry);
    });
  } finally {
    art.dispose();
  }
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
