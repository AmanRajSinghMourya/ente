import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:photos/models/file/file.dart";
import "package:photos/ui/tools/collage/editor/collage_controller.dart";
import "package:photos/ui/tools/collage/editor/collage_document.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";

void main() {
  final files = List.generate(10, (i) => EnteFile()..generatedID = i);
  late CollageController controller;

  setUp(() {
    controller = CollageController(files.take(3).toList());
    addTearDown(controller.dispose);
  });

  test("a swap keeps a photo's crop and a replacement starts centered", () {
    final cropped = CollagePhoto(
      files.first,
      focus: const Offset(.7, .3),
      zoom: 2,
    );
    controller.crop(0, cropped);
    controller.rotate(0);
    controller.swap(0, 2);
    final swapped = controller.document.photos.last;
    expect(swapped.file, files.first);
    expect(swapped.focus, const Offset(.7, .7));
    expect(swapped.turns, 1);
    expect(swapped.zoom, 2);
    controller.replace(2, files[4]);
    expect(controller.document.photos.last.zoom, 1);
    expect(controller.document.photos.last.turns, 0);
    controller.undo();
    expect(controller.document.photos.last, same(swapped));
    controller.undo();
    expect(controller.document.photos.first, same(swapped));
    controller.undo();
    expect(controller.document.photos.first, same(cropped));
  });

  test("a new edit clears redo, a no-op or late preview does not", () {
    controller.setShape(CollageShape.story);
    controller.undo();
    controller.setShape(CollageShape.square);
    controller.setLayout(controller.document.layout);
    controller.swap(1, 1);
    controller.add([]);
    controller.updateAspect(files[0], 1.6);
    expect(controller.canUndo, isFalse);
    expect(controller.canRedo, isTrue);
    controller.rotate(1);
    expect(controller.canRedo, isFalse);
    controller.undo();
    expect(controller.canUndo, isFalse);
    controller.redo();
    expect(controller.document.photos[1].turns, 1);
  });

  test("late dimensions reflow smart cells without changing undo or redo", () {
    final editor = CollageController(files.take(2).toList());
    addTearDown(editor.dispose);
    final initial = editor.document;
    editor.updateAspect(files.first, 1.5);
    editor.updateAspect(files[1], 1);
    editor.setLayout(editor.layouts.firstWhere((l) => l.id == "cols:2"));
    double height() => editor.document.layout.cells.first.height;
    expect(height(), closeTo(.4, 1e-8));

    editor.swap(0, 1);
    editor.undo();
    editor.updateAspect(files.first, 2 / 3);
    expect(height(), closeTo(.6, 1e-8));
    final corrected = editor.document;
    editor.updateAspect(files.first, 2 / 3);
    expect(editor.document, same(corrected));
    editor.redo();
    expect(height(), closeTo(.4, 1e-8));
    editor.undo();
    expect(editor.document, same(corrected));
    editor.undo();
    expect(editor.document, same(initial));
    expect(editor.canUndo, isFalse);
  });

  test(
    "adding a batch reflows the strip as one edit and respects both limits",
    () {
      controller.setLayout(controller.layouts.last);
      final strip = controller.document;
      expect(strip.layout.isStrip, isTrue);
      controller.add(files.sublist(3, 9));
      expect(controller.document.photos.length, 9);
      expect(controller.document.layout.isStrip, isFalse);
      controller.add([files.last]);
      controller.undo();
      expect(controller.document, same(strip));
      controller.remove(1);
      controller.remove(1);
      expect(controller.document.photos.length, 2);
      controller.undo();
      expect(controller.document, same(strip));
    },
  );

  test(
    "choosing the current ratio exits strip mode, undo restores the strip",
    () {
      controller.setLayout(controller.layouts.last);
      final ratio = controller.document.ratio;
      controller.setShape(CollageShape.square);
      expect(controller.document.ratio, 1);
      controller.undo();
      expect(controller.document.ratio, ratio);
    },
  );
}
