import "dart:math" as math;

import "package:flutter/foundation.dart";
import "package:flutter/painting.dart";
import "package:photos/ui/tools/collage/editor/collage_art.dart";
import "package:photos/ui/tools/collage/editor/collage_document.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";
import "package:photos/ui/tools/collage/editor/collage_painter.dart";
import "package:rive/rive.dart" as rive;

typedef CollageBoardPhoto = ({
  CollagePhoto photo,
  rive.RenderImage picture,
  Offset? drag,
  bool cropping,
});

const _glide = 0.32;
const _moveDecorAt = 0.13;
const _showDecorAt = 0.19;

class CollageBoard {
  CollageBoard(rive.File file, this.style)
    : _controller = rive.RiveWidgetController(
        file,
        artboardSelector: rive.ArtboardNamed(switch (style) {
          CollageStyle.torn => "Torn",
          CollageStyle.magnets => "Magnets",
          CollageStyle.stamps => "Stamps",
          CollageStyle.grain => "Grain",
          CollageStyle.none => throw ArgumentError.value(style),
        }),
      ) {
    try {
      _data = _controller.dataBind(rive.DataBind.auto());
    } catch (_) {
      _controller.dispose();
      rethrow;
    }
  }

  final CollageStyle style;
  final rive.RiveWidgetController _controller;
  late final rive.ViewModelInstance _data;
  final _bindings = <String, rive.ViewModelInstanceValue>{};
  final _slots = List<CollageBoardPhoto?>.filled(collageMaxPhotos, null);
  Object? _layout;
  bool _hiding = false;
  CollageGeometry? _nextDecor;
  double _decorTime = 0;
  VoidCallback? _restoreOrder;
  double _glideLeft = 0;

  rive.Artboard get artboard => _controller.artboard;

  void update(
    CollageGeometry geometry,
    List<CollageBoardPhoto> photos, {
    required Object layout,
    required bool immediate,
    int? target,
  }) {
    final settle = immediate || _layout == null;
    final height = geometry.size.height / geometry.unit;
    artboard
      ..width = 1080
      ..height = height;
    _number("wall", 1);
    if (style == CollageStyle.magnets || style == CollageStyle.stamps) {
      const portraitHeight = 1350.0;
      _number("wallY", height / 2);
      _number("wallScale", math.max(1, height / portraitHeight));
      if (style == CollageStyle.magnets) {
        _number("light", 1);
      } else {
        _number("leavesScale", height / portraitHeight);
      }
    }
    final held = photos.indexWhere((photo) => photo.drag != null);
    _bindPhotos(geometry, photos, settle, held, target);
    final hide =
        (style == CollageStyle.magnets || style == CollageStyle.stamps) &&
        held >= 0;
    if (settle || hide) {
      _nextDecor = null;
      _showDecor(!hide);
    } else if (_layout != layout || _hiding) {
      _showDecor(false);
      _decorTime = 0;
      _nextDecor = geometry;
    }
    _layout = layout;
    _hiding = hide;
    if (_nextDecor == null) _placeDecor(geometry);
    if (settle) {
      for (var i = 0; i < 3; i++) {
        _controller.advance(1);
      }
    }
  }

  void advance(double seconds) {
    final decor = _nextDecor;
    if (decor != null) {
      final before = _decorTime;
      _decorTime += seconds;
      if (before < _moveDecorAt && _decorTime >= _moveDecorAt) {
        _placeDecor(decor);
      }
      if (_decorTime >= _showDecorAt) {
        _showDecor(true);
        _nextDecor = null;
      }
    }
    if (_restoreOrder != null) {
      _glideLeft -= seconds;
      if (_glideLeft <= 0) {
        _restoreOrder!();
        _restoreOrder = null;
      }
    }
    _controller.advance(seconds);
  }

  void paint(rive.Renderer renderer, Rect page) {
    renderer
      ..save()
      ..align(
        rive.Fit.fill,
        Alignment.center,
        rive.AABB.fromValues(page.left, page.top, page.right, page.bottom),
        rive.AABB.fromValues(0, 0, artboard.width, artboard.height),
        1,
      );
    artboard
      ..advanceFrameId()
      ..draw(renderer);
    renderer.restore();
  }

  void dispose() {
    for (final binding in _bindings.values) {
      if (binding is rive.ViewModelInstanceAssetImage) binding.value = null;
      binding.dispose();
    }
    _controller.dispose();
    _data.dispose();
  }

  void _bindPhotos(
    CollageGeometry geometry,
    List<CollageBoardPhoto> photos,
    bool settle,
    int held,
    int? target,
  ) {
    _restoreOrder = null;
    final files = {for (final entry in photos) entry.photo.file};
    for (final (i, slot) in _slots.indexed) {
      if (slot != null && files.contains(slot.photo.file)) continue;
      final name = "photo${i + 1}";
      _number("$name/show", 0);
      if (slot != null) {
        _binding("$name/picture", _data.image).value = null;
        _binding("$name/held", _data.boolean).value = false;
        _slots[i] = null;
      }
    }
    final order = <int>[];
    for (final (i, photo) in photos.indexed) {
      final previous = _slots.indexWhere(
        (slot) => slot?.photo.file == photo.photo.file,
      );
      final slot = previous < 0 ? _slots.indexOf(null) : previous;
      _bindPhoto(
        slot,
        geometry.cells[held >= 0 && i == target ? held : i],
        photo,
        geometry.unit,
        settle || previous < 0,
      );
      order.add(slot);
    }
    final stack = [...order]..sort();
    if (listEquals(order, stack) || held >= 0) {
      return;
    }
    void stackPhotos() {
      for (final (i, slot) in stack.indexed) {
        _bindPhoto(slot, geometry.cells[i], photos[i], geometry.unit, true);
      }
    }

    if (settle) {
      stackPhotos();
    } else {
      _glideLeft = _glide;
      _restoreOrder = stackPhotos;
    }
  }

  void _bindPhoto(
    int index,
    CollageCell cell,
    CollageBoardPhoto entry,
    double unit,
    bool settle,
  ) {
    final (:picture, :photo, :drag, :cropping) = entry;
    final name = "photo${index + 1}";
    final changed = !identical(_slots[index]?.picture, picture);
    if (changed) _binding("$name/picture", _data.image).value = picture;
    _slots[index] = entry;
    final size = Size(picture.width.toDouble(), picture.height.toDouble());
    final crop = CollageCrop(photo, size, cell.rect.size);
    final center = (cell.rect.center + (drag ?? Offset.zero)) / unit;
    final width = cell.rect.width / unit;
    final height = cell.rect.height / unit;
    final (pad, paper) = switch (cell.mat) {
      CollageMat.none => (0.0, 0.0),
      CollageMat.stamp => (_stampPaper(width), _stampPaper(height)),
      CollageMat.wide => (cell.pad / unit, 1.0),
      CollageMat.tall => (cell.pad / unit, 2.0),
      CollageMat.square => (cell.pad / unit, 3.0),
      CollageMat.round => (cell.pad / unit, 4.0),
    };
    _binding("$name/held", _data.boolean).value = drag != null;
    _number("$name/moveTime", settle || drag != null ? 0 : _glide);
    _number("$name/shapeTime", settle ? 0 : _glide);
    _number("$name/pictureTime", settle || cropping || changed ? 0 : _glide);
    _number("$name/x", center.dx);
    _number("$name/y", center.dy);
    _number("$name/width", width);
    _number("$name/height", height);
    _number("$name/corner", cell.corners.topLeft.x / unit);
    _number("$name/turn", drag == null ? cell.angle * math.pi / 180 : 0);
    _number("$name/pictureX", crop.offset.dx / unit);
    _number("$name/pictureY", crop.offset.dy / unit);
    _number("$name/pictureScale", crop.scale / unit);
    _number("$name/pictureTurn", 0);
    _number("$name/pad", pad);
    _number("$name/paper", paper);
    _number("$name/show", drag == null ? 1 : 0);
  }

  void _showDecor(bool show) {
    final name = style == CollageStyle.magnets ? "magnets" : "decor";
    _binding(name, _data.boolean).value = show;
  }

  void _placeDecor(CollageGeometry geometry) {
    final unit = geometry.unit;
    void position(String name, Offset offset) {
      _number("${name}X", offset.dx / unit);
      _number("${name}Y", offset.dy / unit);
    }

    switch (style) {
      case CollageStyle.torn:
        position("daisy", geometry.daisyCenter);
      case CollageStyle.stamps:
        position("mark", geometry.postmarkCenter);
      case CollageStyle.magnets:
        for (var i = 0; i < _rims.length; i++) {
          final name = "magnet${i + 1}";
          final magnet = geometry.magnets.elementAtOrNull(i);
          _number("$name/show", magnet == null ? 0 : 1);
          if (magnet == null) continue;
          _number("$name/x", magnet.rect.center.dx / unit);
          _number("$name/y", magnet.rect.center.dy / unit);
          _number("$name/size", magnet.rect.width / unit);
          _binding("$name/color", _data.color).value = magnet.color;
          _binding("$name/rim", _data.color).value = _rims[magnet.dome - 1];
        }
      case CollageStyle.grain:
        final grain = geometry.grain!;
        final doodles = geometry.doodles;
        position("bars", grain.bars.topLeft);
        _number("barWidth", grain.bars.width / unit);
        _number("barHeight", doodles.barHeight / unit);
        _number("bar2Y", doodles.barStep / unit);
        _number("bar3Y", 2 * doodles.barStep / unit);
        position("zig", doodles.zig);
        position("curl", doodles.curl);
        _number("curlMirror", doodles.curlMirror);
        for (final (i, star) in doodles.stars.indexed) {
          position("star${i + 1}", star);
        }
        position("ball", grain.ball.center);
        position("slice", grain.slice.center);
      case CollageStyle.none:
        break;
    }
  }

  void _number(String path, double value) {
    _binding(path, _data.number).value = value;
  }

  T _binding<T extends rive.ViewModelInstanceValue>(
    String path,
    T? Function(String) read,
  ) => (_bindings[path] ??= read(path)!) as T;
}

const _rims = [
  Color(0xFF3A0408),
  Color(0xFF0A1240),
  Color(0xF0702034),
  Color(0xC8806040),
];

double _stampPaper(double side) {
  const paperInset = 25.0;
  const grid = 27.4;
  final teeth = math.max(2, ((side + 2 * paperInset) / grid).round());
  return 42.6 + 26.5 * (teeth - 1);
}
