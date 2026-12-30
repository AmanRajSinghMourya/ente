import "dart:ui";

import "package:flutter/foundation.dart";
import "package:photos/models/file/file.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";

@immutable
class CollageDocument {
  CollageDocument({
    required List<CollagePhoto> photos,
    required this.layout,
    this.shape = CollageShape.square,
    this.frame = defaultCollageFrame,
    this.style = CollageStyle.none,
    this.flip = 0,
  }) : assert(photos.length == layout.cells.length),
       photos = List.unmodifiable(photos);

  final List<CollagePhoto> photos;
  final CollageLayout layout;
  final CollageShape shape;
  final CollageFrame frame;
  final CollageStyle style;
  final int flip;

  double get ratio => layout.ratio(shape, frame);
  bool get hasSpacing => style != CollageStyle.torn || photos.length > 2;

  CollageGeometry geometry(Size size) => style == CollageStyle.none
      ? layout.geometry(size, frame)
      : style.geometry(photos.length, size, flip, frame);

  CollageDocument copyWith({
    List<CollagePhoto>? photos,
    CollageLayout? layout,
    CollageShape? shape,
    CollageFrame? frame,
    CollageStyle? style,
    int? flip,
  }) => CollageDocument(
    photos: photos ?? this.photos,
    layout: layout ?? this.layout,
    shape: shape ?? this.shape,
    frame: frame ?? this.frame,
    style: style ?? this.style,
    flip: flip ?? this.flip,
  );
}

@immutable
class CollagePhoto {
  const CollagePhoto(
    this.file, {
    this.focus = const Offset(0.5, 0.5),
    this.zoom = 1,
    this.turns = 0,
  });

  final EnteFile file;
  final Offset focus;
  final double zoom;
  final int turns;

  CollagePhoto rotate() => CollagePhoto(
    file,
    focus: Offset(1 - focus.dy, focus.dx),
    zoom: zoom,
    turns: turns + 1,
  );
}
