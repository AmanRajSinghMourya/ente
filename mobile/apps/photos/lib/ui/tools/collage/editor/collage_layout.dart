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

enum CollageStyle {
  none(null, collageWhite),
  torn(rust.Style.torn, Color(0xFF8AA0A4)),
  stamps(rust.Style.stamps, Color(0xFFB2BE94)),
  magnets(rust.Style.magnets, Color(0xFFF1B83E)),
  grain(rust.Style.grain, Color(0xFFFFFEFA));

  const CollageStyle(this._style, this._color);

  final rust.Style? _style;
  final Color _color;

  bool get hasFrame => this == none || this == torn;

  CollageFrame get frame => this == torn
      ? (outer: 50, inner: 0, corners: 0, color: _color)
      : defaultCollageFrame.copyWith(color: _color);

  List<int> photoOrder(List<double> aspects, CollageShape shape) => rust
      .collagePhotoOrder(style: _style!, aspects: aspects, ratio: shape.ratio);

  List<int> flips(int count, CollageShape shape) =>
      rust.collageFlips(style: _style!, count: count, ratio: shape.ratio);

  CollageGeometry geometry(int count, Size size, int flip, CollageFrame frame) {
    final geometry = rust.collageStyleGeometry(
      style: _style!,
      count: count,
      width: size.width,
      height: size.height,
      flip: flip,
      frame: frame._frame,
    );
    final grain = geometry.grain;
    return CollageGeometry(
      size: size,
      cells: [
        for (final (index, cell) in geometry.cells.indexed)
          CollageCell(
            rect: _rect(cell.bounds),
            corners: BorderRadius.circular(cell.radius),
            angle: cell.angle,
            mat: cell.mat,
            pad: cell.pad,
            isPage: this == torn && index == 0,
          ),
      ],
      magnets: [
        for (final magnet in geometry.magnets)
          (
            rect: _rect(magnet.bounds),
            color: Color(magnet.color),
            dome: magnet.dome,
          ),
      ],
      grain: grain == null
          ? null
          : (
              bars: _rect(grain.bars),
              upper: _rect(grain.upper),
              lower: _rect(grain.lower),
              ball: _rect(grain.ball),
              slice: _rect(grain.slice),
            ),
      postmark: geometry.postmark == null ? null : _rect(geometry.postmark!),
    );
  }
}

typedef CollageMat = rust.Mat;

class CollageCell {
  const CollageCell({
    required this.rect,
    required this.corners,
    this.angle = 0,
    this.mat = CollageMat.none,
    this.pad = 0,
    this.isPage = false,
  });

  final Rect rect;
  final BorderRadius corners;
  final double angle;
  final CollageMat mat;
  final double pad;
  final bool isPage;

  Rect get paper => rect.inflate(pad);
}

class CollageGeometry {
  const CollageGeometry({
    required this.size,
    required this.cells,
    this.pageCorners = BorderRadius.zero,
    this.magnets = const [],
    this.grain,
    this.postmark,
  });

  final Size size;
  final List<CollageCell> cells;
  final BorderRadius pageCorners;
  final List<({Rect rect, Color color, int dome})> magnets;
  final ({Rect bars, Rect upper, Rect lower, Rect ball, Rect slice})? grain;
  final Rect? postmark;

  double get unit => size.width / 1080;
}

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
    return CollageGeometry(
      size: size,
      pageCorners: BorderRadius.circular(geometry.pageRadius),
      cells: [
        for (final cell in geometry.cells)
          CollageCell(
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
