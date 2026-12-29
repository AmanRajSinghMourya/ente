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
  }) : assert(photos.length == layout.cells.length),
       photos = List.unmodifiable(photos);

  final List<CollagePhoto> photos;
  final CollageLayout layout;
  final CollageShape shape;
  final CollageFrame frame;

  double get ratio => layout.ratio(shape, frame);

  CollageDocument copyWith({
    List<CollagePhoto>? photos,
    CollageLayout? layout,
    CollageShape? shape,
    CollageFrame? frame,
  }) => CollageDocument(
    photos: photos ?? this.photos,
    layout: layout ?? this.layout,
    shape: shape ?? this.shape,
    frame: frame ?? this.frame,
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
