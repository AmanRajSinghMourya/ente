import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";

import "collage_test_support.dart";

void main() {
  group("Collage layouts", _tests, skip: rustTestSkipReason);
}

void _tests() {
  setUpAll(initializeTestRust);
  const square = CollageShape.square;
  const story = CollageShape.story;

  test("layouts keep photo cells separate and strips square", () {
    for (final shape in CollageShape.values) {
      for (var count = 2; count <= 9; count++) {
        final aspects = List.generate(count, (i) => i.isEven ? 4 / 3 : 3 / 4);
        final initial = CollageLayout.initial(count, shape);
        for (final layout in initial.choices(shape, aspects)) {
          final size = Size(1000 * layout.ratio(shape), 1000);
          final rects = layout
              .geometry(size)
              .cells
              .map((cell) => cell.rect)
              .toList();
          expect(rects, hasLength(count));
          for (final (i, rect) in rects.indexed) {
            expect(
              rects.take(i).any(rect.overlaps),
              isFalse,
              reason: layout.id,
            );
            if (layout.isStrip) expect(rect.width, closeTo(rect.height, 1e-8));
          }
        }
      }
    }
  });

  test("shape keeps a compatible layout or picks the new default", () {
    final side = CollageLayout.initial(2, square);
    final stacked = CollageLayout.initial(2, story);
    expect(side.cells.first, const Rect.fromLTWH(0, 0, 0.5, 1));
    expect(stacked.cells.first, const Rect.fromLTWH(0, 0, 1, 0.5));
    expect(side.adapted(CollageShape.portrait45, [1, 1]).id, side.id);
    expect(side.adapted(story, [1, 1]).id, stacked.id);
    expect(CollageLayout.initial(9, story).id, "9-two-three-two-two");
  });

  test("smart options precede distinct templates, with strips last", () {
    final choices = CollageLayout.initial(2, square).choices(square, [1, 1]);
    expect(choices.map((layout) => layout.id), [
      "2-side",
      "cols:2",
      "2-big-left",
      "2-big-right",
      "2-big-top",
      "2-big-bottom",
      "strip:h",
      "strip:v",
    ]);
    expect(
      choices.first
          .geometry(const Size.square(1000))
          .cells
          .map((cell) => cell.rect),
      [
        const Rect.fromLTRB(16, 16, 492, 984),
        const Rect.fromLTRB(508, 16, 984, 984),
      ],
    );
  });

  test("frame spacing keeps strip cells square and rounds exposed corners", () {
    final layouts = CollageLayout.initial(3, square).choices(square, [1, 1, 1]);
    final frame = defaultCollageFrame.copyWith(
      outer: 100,
      inner: 50,
      corners: 50,
    );
    for (final layout in layouts.where((l) => l.isStrip)) {
      final horizontal = layout.id == "strip:h";
      final size = horizontal ? const Size(2760, 1000) : const Size(1000, 2760);
      expect(layout.ratio(square, frame), closeTo(size.aspectRatio, 1e-8));
      final cells = layout.geometry(size, frame).cells;
      expect(cells.first.rect.topLeft, const Offset(80, 80));
      expect(cells.first.rect.size, const Size.square(840));
      expect(
        cells.last.rect.bottomRight,
        size.bottomRight(Offset.zero) - const Offset(80, 80),
      );
      expect(cells[1].corners.topLeft, const Radius.circular(100));
      final flush = layout.geometry(size, frame.copyWith(inner: 0)).cells;
      expect(flush[1].corners.topLeft, Radius.zero);
      expect(flush.first.corners.topLeft, const Radius.circular(100));
    }
  });

  test("strips resize with the selection and revert above six photos", () {
    final choices = CollageLayout.initial(2, square).choices(square, [1, 1]);
    for (final strip in choices.where((layout) => layout.isStrip)) {
      final aspects = List<double>.filled(6, 1);
      final six = strip.adapted(square, aspects);
      final options = strip.choices(square, aspects);
      expect(options.map((layout) => layout.cells.length), everyElement(6));
      expect(six.id, strip.id);
      expect(
        six.ratio(square),
        closeTo(six.id == "strip:h" ? 5.92 : 1 / 5.92, 1e-8),
      );
      final seven = six.adapted(square, List.filled(7, 1));
      expect(seven.id, CollageLayout.initial(7, square).id);
      expect(seven.cells, hasLength(7));
    }
  });
}
