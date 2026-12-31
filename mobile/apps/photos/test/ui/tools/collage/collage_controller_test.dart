import "package:flutter_test/flutter_test.dart";
import "package:photos/models/file/file.dart";
import "package:photos/ui/tools/collage/editor/collage_controller.dart";
import "package:photos/ui/tools/collage/editor/collage_document.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";

import "collage_test_support.dart";

void main() {
  group("Collage history", _tests, skip: rustTestSkipReason);
}

void _tests() {
  setUpAll(initializeTestRust);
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
    controller.holdLayout();
    controller.previewCrop(0, cropped);
    controller.commitCrop();
    controller.swap(0, 2);
    final swapped = controller.document.photos.last;
    expect(swapped.file, files.first);
    expect(swapped.focus, const Offset(.7, .3));
    expect(swapped.zoom, 2);
    controller.replace(2, files[4]);
    expect(controller.document.photos.last.zoom, 1);
    expect(controller.document.photos.last.focus, const Offset(.5, .5));
    controller.undo();
    expect(controller.document.photos.last, same(swapped));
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
    controller.swap(0, 1);
    expect(controller.canRedo, isFalse);
    controller.undo();
    expect(controller.canUndo, isFalse);
    controller.redo();
    expect(controller.document.photos[1].file, same(files.first));
  });

  test("a style changes the order, strip and frame in one undo step", () {
    controller.add(files.sublist(3, 6));
    controller.setShape(CollageShape.portrait45);
    controller.setLayout(controller.layouts.last);
    controller.commitFrame(controller.frame.copyWith(corners: 55));
    controller.holdLayout();
    controller.previewCrop(0, CollagePhoto(files.first, zoom: 2));
    controller.commitCrop();
    controller.updateAspect(files[1], 960 / 1931);
    controller.updateAspect(files[3], 1800 / 895);
    for (final i in [0, 2, 4, 5]) {
      controller.updateAspect(files[i], 1);
    }
    final strip = controller.document;
    expect(strip.layout.isStrip, isTrue);
    controller.setStyle(CollageStyle.stamps);
    final stamps = controller.document;
    expect(stamps.photos[1], same(strip.photos.first));
    expect(stamps.photos[1].zoom, 2);
    expect(stamps.layout.isStrip, isFalse);
    expect(stamps.frame, CollageStyle.stamps.frame);
    controller.setStyle(CollageStyle.stamps);
    controller.undo();
    expect(controller.document, same(strip));
    controller.redo();
    expect(controller.document, same(stamps));
    controller.setFlip(2);
    expect(controller.document.photos, stamps.photos);
    controller.setStyle(CollageStyle.none);
    expect(controller.document.frame, defaultCollageFrame);
    expect(controller.document.flip, 0);
    controller.undo();
    expect(controller.document.flip, 2);
  });

  test("a slider returning to the original frame preserves redo", () {
    controller.commitFrame(controller.frame.copyWith(outer: 45));
    controller.undo();
    controller.startFrameEdit();
    controller.previewFrame(controller.frame.copyWith(outer: 90));
    controller.previewFrame(defaultCollageFrame);
    controller.commitFrame();
    expect(controller.canUndo, isFalse);
    controller.redo();
    expect(controller.frame.outer, 45);
    controller.setShape(CollageShape.story);
    controller.setLayout(controller.layouts.last);
    controller.add([files.last]);
    expect(controller.frame.outer, 45);
  });

  test("undoing a photo change cancels a slider held over that edit", () {
    final margin = controller.frame.copyWith(outer: 60);
    controller.startFrameEdit();
    controller.previewFrame(margin);
    controller.remove(0);
    controller.undo();
    controller.previewFrame(margin.copyWith(outer: 70));
    controller.commitFrame();
    expect(controller.frame, defaultCollageFrame);
    expect(controller.canRedo, isTrue);
  });

  test("the selected smart layout stays available until a gesture ends", () {
    final editor = CollageController(files.take(2).toList());
    addTearDown(editor.dispose);
    editor.updateAspect(files.first, 1);
    editor.updateAspect(files[1], 1);
    final selected = editor.layouts.firstWhere((l) => l.id == "cols:2");
    editor.setLayout(selected);
    editor.holdLayout();
    editor.updateAspect(files[1], 9 / 19.5);
    expect(editor.layouts, contains(selected));
    editor.releaseLayout();
    expect(editor.document.layout.id, "cols:1,1");
    editor.undo();
    expect(editor.canUndo, isFalse);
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
    expect(corrected.layout.id, "cols:2");
    expect(editor.layouts, contains(corrected.layout));
    expect(
      corrected.layout.adapted(corrected.shape, [1, 1, 1]).cells,
      hasLength(3),
    );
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
