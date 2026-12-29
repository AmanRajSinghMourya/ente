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

  for (final shape in CollageShape.values) {
    for (var count = 2; count <= 9; count++) {
      test("${shape.label} offers complete layouts for $count photos", () {
        final aspects = [
          for (var i = 0; i < count; i++) i.isEven ? 4 / 3 : 3 / 4,
        ];
        final initial = CollageLayout.initial(count, shape);
        final choices = initial.choices(shape, aspects);
        expect(choices.first.id, initial.id);
        expect(
          choices.map((layout) => layout.id).toSet(),
          hasLength(choices.length),
        );
        expect(
          choices.where((layout) => layout.isStrip),
          hasLength(count <= 6 ? 2 : 0),
        );
        for (final layout in choices) {
          final ratio = layout.ratio(shape);
          final size = Size(1000 * ratio, 1000);
          final rects = layout
              .geometry(size)
              .cells
              .map((cell) => cell.rect)
              .toList();
          expect(rects, hasLength(count));
          for (final (i, rect) in rects.indexed) {
            expect(rect.isEmpty, isFalse);
            expect((Offset.zero & size).contains(rect.topLeft), isTrue);
            expect((Offset.zero & size).contains(rect.bottomRight), isTrue);
            expect(rects.take(i).any(rect.overlaps), isFalse);
            if (layout.isStrip) expect(rect.width, closeTo(rect.height, 1e-8));
          }
        }
      });
    }
  }

  test("the default balances cell sizes for a square and a story", () {
    expect(
      CollageLayout.initial(2, square).cells.first,
      const Rect.fromLTWH(0, 0, 0.5, 1),
    );
    expect(
      CollageLayout.initial(2, story).cells.first,
      const Rect.fromLTWH(0, 0, 1, 0.5),
    );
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

  test("rotating a photo rebalances the selected smart layout", () {
    final choices = CollageLayout.initial(2, square).choices(square, [1.5, 1]);
    final stacked = choices.firstWhere((layout) => layout.id == "cols:2");
    expect(stacked.cells.first.height, closeTo(0.4, 1e-8));
    final turned = stacked.adapted(square, [2 / 3, 1]);
    expect(turned.id, stacked.id);
    expect(turned.cells.first.height, closeTo(0.6, 1e-8));
    expect(turned.choices(square, [2 / 3, 1]), contains(turned));
    expect(turned.adapted(square, [1, 1, 1]).cells, hasLength(3));
  });

  test("changing shape keeps a compatible layout or picks the new default", () {
    const portrait = CollageShape.portrait45;
    final side = CollageLayout.initial(2, square);
    expect(side.adapted(portrait, [1, 1]).id, side.id);
    expect(side.adapted(story, [1, 1]).id, CollageLayout.initial(2, story).id);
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
