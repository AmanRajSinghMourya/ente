import "dart:io";
import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter_image_compress/flutter_image_compress.dart";
import "package:logging/logging.dart";
import "package:photos/core/cache/thumbnail_in_memory_cache.dart";
import "package:photos/core/constants.dart";
import "package:photos/models/file/file.dart";
import "package:photos/module/download/file.dart";
import "package:photos/module/download/thumbnail.dart";

final _logger = Logger("CollageImages");

Stream<ui.Image> collagePreviews(
  EnteFile file,
  int maxSide, {
  bool withThumbnail = true,
}) {
  return Stream.multi((controller) async {
    var displayed = false;

    void show(ui.Image image) {
      if (!controller.hasListener || controller.isClosed) {
        image.dispose();
        return;
      }
      displayed = true;
      controller.addSync(image);
    }

    Future<void> showThumbnail() async {
      try {
        final bytes = await _thumbnail(file);
        if (bytes == null || !controller.hasListener || controller.isClosed) {
          return;
        }
        show(
          await _decode(await ui.ImmutableBuffer.fromUint8List(bytes), maxSide),
        );
      } catch (e, s) {
        _logger.warning("Could not load collage thumbnail", e, s);
      }
    }

    final thumbnail = withThumbnail ? showThumbnail() : null;
    try {
      final source = await _original(file);
      if (controller.hasListener) show(await _decodeFile(source, maxSide));
    } catch (e, s) {
      await thumbnail;
      if (!displayed && controller.hasListener) controller.addErrorSync(e, s);
    } finally {
      controller.closeSync();
    }
  });
}

Future<Uint8List?> _thumbnail(EnteFile file, {bool forExport = false}) async {
  final large = ThumbnailInMemoryLruCache.get(file);
  if (large != null) return large;
  final small = ThumbnailInMemoryLruCache.get(file, thumbnailSmallSize);
  if (small == null) return getThumbnail(file);
  if (!forExport || file.isRemoteOnlyFile) return small;
  try {
    return await getThumbnail(file) ?? small;
  } catch (error, stack) {
    _logger.warning(
      "Could not load the larger collage thumbnail",
      error,
      stack,
    );
    return small;
  }
}

Future<File> _original(EnteFile file) async {
  final source = await getFileForEditing(file);
  if (source == null) throw StateError("Missing original for collage");
  return source;
}

Future<ui.Image> loadCollageImage(
  EnteFile file,
  int maxSide, {
  required ui.Size cover,
}) async {
  try {
    final source = await _original(file);
    return await _decodeFile(source, maxSide, cover: cover);
  } catch (error, stack) {
    final bytes = await _thumbnail(file, forExport: true);
    if (bytes == null) rethrow;
    _logger.warning("Using the collage preview for export", error, stack);
    return _decode(await ui.ImmutableBuffer.fromUint8List(bytes), maxSide);
  }
}

Future<ui.Image> _decodeFile(File source, int maxSide, {ui.Size? cover}) async {
  final extension = source.path.split(".").last.toLowerCase();
  final ui.ImmutableBuffer buffer;
  if (Platform.isAndroid && const {"heic", "heif", "hif"}.contains(extension)) {
    final converted = await FlutterImageCompress.compressWithFile(
      source.path,
      minWidth: maxSide,
      minHeight: maxSide,
      quality: 95,
    );
    if (converted == null) throw StateError("Cannot decode HEIC for collage");
    buffer = await ui.ImmutableBuffer.fromUint8List(converted);
  } else {
    buffer = await ui.ImmutableBuffer.fromFilePath(source.path);
  }
  return _decode(buffer, maxSide, cover: cover);
}

Future<ui.Image> _decode(
  ui.ImmutableBuffer buffer,
  int maxSide, {
  ui.Size? cover,
}) async {
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final width = descriptor.width;
    final height = descriptor.height;
    final limit = min(1.0, maxSide / max(width, height));
    final scale = cover == null
        ? limit
        : min(limit, max(cover.width / width, cover.height / height));
    codec = await descriptor.instantiateCodec(
      targetWidth: max(1, (width * scale).round()),
      targetHeight: max(1, (height * scale).round()),
    );
    return (await codec.getNextFrame()).image;
  } finally {
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}
