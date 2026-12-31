import "dart:async";
import "dart:math" as math;
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/widgets.dart";
import "package:logging/logging.dart";
import "package:photos/models/file/file.dart";
import "package:photos/ui/tools/collage/editor/collage_board.dart";
import "package:photos/ui/tools/collage/editor/collage_document.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";
import "package:rive/rive.dart" as rive;

final _logger = Logger("CollageRive");
final _styles = _loadStyles();

Future<rive.File?> _loadStyles() async {
  try {
    return await rive.File.asset(
      "assets/collage/collage.riv",
      riveFactory: rive.Factory.rive,
    );
  } catch (error, stack) {
    _logger.warning("Could not load collage styles", error, stack);
    return null;
  }
}

Future<rive.File?> collageRiveFile(CollageStyle style) async {
  if (style == CollageStyle.none ||
      !rive.RiveNative.isInitialized ||
      !rive.Factory.rive.isSupported) {
    return null;
  }
  return _styles;
}

Future<rive.RenderImage> collagePicture(ui.Image image) async {
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  if (bytes == null) throw StateError("Could not read collage photo");
  final picture = await rive.Factory.rive.decodeImage(
    Uint8List.sublistView(bytes),
  );
  if (picture == null) throw StateError("Could not decode collage photo");
  return picture;
}

final class CollageRive extends rive.ProceduralPainter {
  CollageRive(this._file, this._refresh);

  final rive.File _file;
  final VoidCallback _refresh;
  final _pictures = <ui.Image, rive.RenderImage?>{};
  final _shown = Map<EnteFile, ui.Image>.identity();
  CollageBoard? _board;
  CollageBoard? _previous;
  CollageStyle? _style;
  double _elapsed = 0;
  double _blend = 1;
  bool visible = false;

  static const _blendSeconds = 0.22;
  static const _firstFrameDelay = 0.12;
  static const previewSide = 1600;

  Future<void> _decode(ui.Image source) async {
    final image = source.clone();
    ui.Image? scaled;
    try {
      final size = Size(image.width.toDouble(), image.height.toDouble());
      if (size.longestSide > previewSide) {
        final target = size * (previewSide / size.longestSide);
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawImageRect(
          image,
          Offset.zero & size,
          Offset.zero & target,
          Paint()..filterQuality = FilterQuality.medium,
        );
        final drawing = recorder.endRecording();
        try {
          scaled = await drawing.toImage(
            math.max(1, target.width.round()),
            math.max(1, target.height.round()),
          );
        } finally {
          drawing.dispose();
        }
      }
      final picture = await collagePicture(scaled ?? image);
      if (!_pictures.containsKey(source)) {
        picture.dispose();
        return;
      }
      _pictures[source] = picture;
      _refresh();
    } catch (error, stack) {
      _logger.warning("Could not prepare collage preview", error, stack);
    } finally {
      scaled?.dispose();
      image.dispose();
    }
  }

  Widget? preview({
    required CollageDocument document,
    required CollageGeometry geometry,
    required Map<EnteFile, ui.Image> images,
    required Size viewport,
    required int source,
    required int target,
    required Offset? drag,
    required bool cropping,
    required bool immediate,
  }) {
    final photos = document.photos;
    _shown.removeWhere((file, _) => !images.containsKey(file));
    for (final MapEntry(key: file, value: image) in images.entries) {
      if (_pictures[image] != null) {
        _shown[file] = image;
      } else if (!_pictures.containsKey(image)) {
        _pictures[image] = null;
        unawaited(_decode(image));
      }
    }
    if (_shown.length != photos.length) {
      _clearBoards();
      _discardUnused(images);
      return null;
    }
    if (_style != document.style) {
      _previous?.dispose();
      _previous = _board;
      _style = document.style;
      _board = null;
      try {
        _board = CollageBoard(_file, document.style);
      } catch (error, stack) {
        _logger.warning("Could not open ${document.style.name}", error, stack);
      }
      _blend = immediate || _previous == null ? 1 : 0;
    }
    final board = _board;
    if (board == null) {
      _finishBlend();
      _discardUnused(images);
      return null;
    }
    board.update(
      geometry,
      [
        for (final (index, photo) in photos.indexed)
          (
            photo: photo,
            picture: _pictures[_shown[photo.file]]!,
            drag: index == source ? drag : null,
            cropping: cropping && index == source,
          ),
      ],
      target: drag == null ? null : target,
      layout: (document.shape, document.flip, photos.length),
      immediate: immediate,
    );
    if (immediate) _finishBlend();
    _discardUnused(images);
    if (visible) _elapsed = 0;
    scheduleRepaint();
    final tallest = math.min(
      viewport.height,
      viewport.width / CollageShape.story.ratio,
    );
    return rive.RiveProceduralRenderingWidget(
      riveFactory: rive.Factory.rive,
      renderResolution: rive.RenderResolution.fixed(
        viewport.shortestSide.ceil(),
        tallest.ceil(),
      ),
      painter: this,
    );
  }

  void _discardUnused(Map<EnteFile, ui.Image> images) {
    final keep = {...images.values, ..._shown.values};
    for (final image in _pictures.keys.toList()) {
      if (keep.contains(image)) continue;
      _finishBlend();
      _pictures.remove(image)?.dispose();
    }
  }

  void _finishBlend() {
    _previous?.dispose();
    _previous = null;
    _blend = 1;
  }

  @override
  bool advance(double seconds) {
    _elapsed += seconds;
    _board?.advance(seconds);
    _blend += seconds / _blendSeconds;
    if (_previous != null && _blend >= 1) _finishBlend();
    return _elapsed < 1;
  }

  @override
  void paint(rive.Renderer renderer, Size size, double paintPixelRatio) {
    final page = Offset.zero & size;
    final previous = _previous;
    if (previous != null) {
      previous.paint(renderer, page);
      renderer
        ..save()
        ..modulateOpacity(Curves.easeOut.transform(_blend));
    }
    _board?.paint(renderer, page);
    if (previous != null) renderer.restore();
    if (!visible && _elapsed >= _firstFrameDelay) {
      visible = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_board != null) _refresh();
      });
    }
  }

  void _clearBoards() {
    _finishBlend();
    _board?.dispose();
    _board = null;
    _style = null;
    _elapsed = 0;
    visible = false;
  }

  @override
  void dispose() {
    _clearBoards();
    _shown.clear();
    for (final picture in _pictures.values) {
      picture?.dispose();
    }
    _pictures.clear();
    super.dispose();
  }
}
