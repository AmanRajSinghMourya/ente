import "dart:async";
import "dart:math" as math;
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/painting.dart" show BorderRadius;
import "package:flutter_image_compress/flutter_image_compress.dart";
import "package:logging/logging.dart";
import "package:photos/ui/tools/collage/editor/collage_art.dart";
import "package:photos/ui/tools/collage/editor/collage_board.dart";
import "package:photos/ui/tools/collage/editor/collage_document.dart";
import "package:photos/ui/tools/collage/editor/collage_images.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";
import "package:photos/ui/tools/collage/editor/collage_painter.dart";
import "package:photos/ui/tools/collage/editor/collage_rive.dart";
import "package:rive/rive.dart" as rive;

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
  final file = await collageRiveFile(document.style);
  if (file != null) {
    try {
      return await _renderBoard(file, document, geometry);
    } catch (error, stack) {
      Logger(
        "CollageExport",
      ).warning("Could not render Rive collage", error, stack);
    }
  }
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

Future<ui.Image> _renderBoard(
  rive.File file,
  CollageDocument document,
  CollageGeometry geometry,
) async {
  final board = CollageBoard(file, document.style);
  final photos = <CollageBoardPhoto>[];
  try {
    for (final (i, cell) in geometry.cells.indexed) {
      final photo = document.photos[i];
      final size = cell.rect.size;
      final tile = await _renderTile(
        photo,
        ui.Size(size.width.roundToDouble(), size.height.roundToDouble()),
      );
      try {
        photos.add((
          photo: CollagePhoto(photo.file),
          picture: await collagePicture(tile),
          drag: null,
          cropping: false,
        ));
      } finally {
        tile.dispose();
      }
    }
    board.update(geometry, photos, layout: document.flip, immediate: true);
    return await _captureBoard(board, geometry.size);
  } finally {
    board.dispose();
    for (final photo in photos) {
      photo.picture.dispose();
    }
  }
}

Future<ui.Image> _captureBoard(CollageBoard board, ui.Size size) async {
  final texture = rive.RiveNative.instance.makeRenderTexture();
  final width = size.width.round();
  final height = size.height.round();
  try {
    await texture.makeRenderTexture(width, height);
    final background = board.style == CollageStyle.stamps
        ? board.style.frame.color
        : const ui.Color(0x00000000);
    if (!texture.isReady || !texture.clear(background)) {
      throw StateError("Could not initialize the collage texture");
    }
    board.paint(texture.renderer, ui.Offset.zero & size);
    if (!texture.flush(1)) throw StateError("Could not draw the collage");

    // RenderTexture.toImage freezes the first frame, which can still be blank.
    const retry = Duration(milliseconds: 100);
    const timeout = Duration(seconds: 6);
    final timer = Stopwatch()..start();
    do {
      await Future<void>.delayed(retry);
      final scene =
          (ui.SceneBuilder()..addTexture(
                texture.textureId,
                width: size.width,
                height: size.height,
              ))
              .build();
      try {
        final image = await scene.toImage(width, height);
        var ready = false;
        try {
          ready = await _hasContent(image, size);
          if (ready) return image;
        } finally {
          if (!ready) image.dispose();
        }
      } finally {
        scene.dispose();
      }
    } while (timer.elapsed < timeout);
    throw TimeoutException("Collage texture stayed empty", timeout);
  } finally {
    texture.dispose();
  }
}

Future<bool> _hasContent(ui.Image image, ui.Size size) async {
  const sample = ui.Size.square(16);
  final probe = await _rasterize(sample, (canvas) {
    canvas.drawImageRect(
      image,
      ui.Offset.zero & size,
      ui.Offset.zero & sample,
      ui.Paint(),
    );
  });
  try {
    final pixels = await probe.toByteData();
    if (pixels == null) return false;
    for (var i = 3; i < pixels.lengthInBytes; i += 4) {
      if (pixels.getUint8(i) < 250) return false;
    }
    return true;
  } finally {
    probe.dispose();
  }
}

Future<ui.Image> _renderTile(CollagePhoto photo, ui.Size size) async {
  final original = await loadCollageImage(
    photo.file,
    _exportSide,
    cover: size * photo.zoom,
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
