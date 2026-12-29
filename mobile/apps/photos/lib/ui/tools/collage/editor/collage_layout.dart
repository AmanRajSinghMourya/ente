import "package:flutter/painting.dart";
import "package:photos/src/rust/api/collage_api.dart" as rust;
import "package:photos/ui/tools/collage/editor/collage_colors.dart";

const int collageMinPhotos = 2;
const int collageMaxPhotos = 9;

enum CollageShape {
  square(1, "1:1"),
  portrait45(4 / 5, "4:5"),
  story(9 / 16, "9:16");

  const CollageShape(this.ratio, this.label);

  final double ratio;
  final String label;
}

typedef CollageFrame = ({int outer, int inner, int corners, Color color});

const CollageFrame defaultCollageFrame = (
  outer: 20,
  inner: 20,
  corners: 0,
  color: collageWhite,
);

extension CollageFrameGeometry on CollageFrame {
  rust.Frame get _frame =>
      rust.Frame(outer: outer, inner: inner, corners: corners);

  CollageFrame copyWith({int? outer, int? inner, int? corners, Color? color}) =>
      (
        outer: outer ?? this.outer,
        inner: inner ?? this.inner,
        corners: corners ?? this.corners,
        color: color ?? this.color,
      );
}

typedef CollageGeometry = ({
  BorderRadius pageCorners,
  List<({Rect rect, BorderRadius corners})> cells,
});

Rect _rect(rust.Cell cell) =>
    Rect.fromLTRB(cell.left, cell.top, cell.right, cell.bottom);

class CollageLayout {
  CollageLayout._(this._layout)
    : cells = List.unmodifiable([
        for (final cell in _layout.cells) _rect(cell),
      ]);

  static CollageLayout initial(int count, CollageShape shape) =>
      _resolve(shape, List.filled(count, 1.0));

  static CollageLayout _resolve(
    CollageShape shape,
    List<double> aspects, [
    String? selected,
  ]) {
    final layout = rust.resolveCollageLayout(
      aspects: aspects,
      ratio: shape.ratio,
      selected: selected,
    );
    if (layout == null) {
      throw ArgumentError.value(aspects.length, "photo count");
    }
    return CollageLayout._(layout);
  }

  final rust.Layout _layout;
  final List<Rect> cells;

  String get id => _layout.id;
  bool get isStrip =>
      _layout.kind == rust.LayoutKind.horizontalStrip ||
      _layout.kind == rust.LayoutKind.verticalStrip;
  bool get isSmart => _layout.kind == rust.LayoutKind.smart;

  CollageLayout adapted(CollageShape shape, List<double> aspects) =>
      _resolve(shape, aspects, id);

  List<CollageLayout> choices(CollageShape shape, List<double> aspects) {
    final layouts = rust.collageLayouts(
      aspects: aspects,
      ratio: shape.ratio,
      selected: _layout,
    );
    return [
      for (final layout in layouts)
        if (layout.id == id && aspects.length == cells.length)
          this
        else
          CollageLayout._(layout),
    ];
  }

  double ratio(
    CollageShape shape, [
    CollageFrame frame = defaultCollageFrame,
  ]) => isStrip
      ? rust.collageRatio(
          layout: _layout,
          ratio: shape.ratio,
          frame: frame._frame,
        )
      : shape.ratio;

  CollageGeometry geometry(
    Size size, [
    CollageFrame frame = defaultCollageFrame,
  ]) {
    final geometry = rust.collageGeometry(
      layout: _layout,
      frame: frame._frame,
      width: size.width,
      height: size.height,
    );
    return (
      pageCorners: BorderRadius.circular(geometry.pageRadius),
      cells: [
        for (final cell in geometry.cells)
          (
            rect: _rect(cell.bounds),
            corners: BorderRadius.only(
              topLeft: Radius.circular(cell.topLeft),
              topRight: Radius.circular(cell.topRight),
              bottomLeft: Radius.circular(cell.bottomLeft),
              bottomRight: Radius.circular(cell.bottomRight),
            ),
          ),
      ],
    );
  }
}
