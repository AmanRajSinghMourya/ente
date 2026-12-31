import "dart:io";

import "package:ente_strings/ente_strings.dart";
import "package:flutter_test/flutter_test.dart";
import "package:image/image.dart" as img;
import "package:material_ui/material_ui.dart";
import "package:photos/core/cache/image_cache.dart";
import "package:photos/core/cache/thumbnail_in_memory_cache.dart";
import "package:photos/ente_theme_data.dart";
import "package:photos/models/file/file.dart";
import "package:photos/models/file/file_type.dart";
import "package:photos/ui/tools/collage/editor/collage_canvas.dart";
import "package:photos/ui/tools/collage/editor/collage_controller.dart";
import "package:photos/ui/tools/collage/editor/collage_editor_page.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";
import "package:photos/ui/tools/collage/editor/collage_style_icon.dart";

import "collage_test_support.dart";

void main() {
  group("Collage editor", _tests, skip: rustTestSkipReason);
}

void _tests() {
  setUpAll(initializeTestRust);
  final bytes = img.encodePng(img.Image(width: 40, height: 60));

  Future<CollageController> open(
    WidgetTester tester, {
    int count = 5,
    Size size = const Size(390, 844),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final photos = List.generate(count, (i) {
      final file = EnteFile()
        ..localID = "sample$i"
        ..title = "photo$i.png"
        ..fileType = FileType.image;
      FileLruCache.put("${file.tag}falsefalse", File(file.title!));
      ThumbnailInMemoryLruCache.put(file, bytes);
      return file;
    });
    addTearDown(FileLruCache.clearAll);
    addTearDown(ThumbnailInMemoryLruCache.clearAll);
    await tester.pumpWidget(
      MaterialApp(
        theme: darkThemeData,
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        supportedLocales: StringsLocalizations.supportedLocales,
        home: CollageEditorPage(photos),
      ),
    );
    await tester.pumpAndSettle();
    return tester.widget<CollageCanvas>(find.byType(CollageCanvas)).controller;
  }

  testWidgets("remove a selected photo and undo the removal", (tester) async {
    final editor = await open(tester);
    final first = editor.document.photos.first;
    await tester.tap(find.bySemanticsLabel("Photo 1 of 5"));
    await tester.pumpAndSettle();
    expect(find.text("Done"), findsOneWidget);
    expect(find.byTooltip("Replace"), findsOneWidget);
    expect(editor.canUndo, isFalse);
    await tester.tap(find.byTooltip("Remove"));
    await tester.pumpAndSettle();
    expect(editor.document.photos, hasLength(4));
    expect(editor.document.photos, isNot(contains(first)));
    expect(find.text("Save"), findsOneWidget);
    await tester.tap(find.byTooltip("Undo"));
    await tester.pumpAndSettle();
    expect(editor.document.photos.first, same(first));
    await tester.tap(find.bySemanticsLabel("Photo 1 of 5"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Done"));
    await tester.pumpAndSettle();
    expect(find.text("Save"), findsOneWidget);
    expect(editor.canUndo, isFalse);
    expect(editor.canRedo, isTrue);
  });

  testWidgets("styles clear photo selection and cycle through layouts", (
    tester,
  ) async {
    final editor = await open(tester);
    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(find.bySemanticsLabel("Photo 1 of 5"));
    await tap(find.text("Style"));
    expect(editor.document.style, CollageStyle.torn);
    expect(find.text("Save"), findsOneWidget);
    await tap(find.text("Style"));
    expect(editor.document.style, CollageStyle.magnets);
    await tap(find.text("Style"));
    expect(editor.document.style, CollageStyle.stamps);
    await tap(find.text("Layout"));
    expect(editor.document.flip, 1);
    await tap(find.bySemanticsLabel("Layout 2"));
    await tap(find.byTooltip("Undo"));
    expect(editor.document.flip, 0);
    await tap(find.byTooltip("Undo"));
    await tap(find.byTooltip("Undo"));
    expect(editor.document.style, CollageStyle.torn);
    await tap(find.bySemanticsLabel("Layout 1"));
    await tap(find.byTooltip("Redo"));
    expect(editor.document.style, CollageStyle.magnets);
  });

  testWidgets("Grain layout thumbnails keep the 9:16 canvas ratio", (
    tester,
  ) async {
    final editor = await open(tester, count: 7);
    editor.setShape(CollageShape.story);
    editor.setStyle(CollageStyle.grain);
    await tester.pumpAndSettle();
    await tester.tap(find.text("Layout"));
    await tester.pumpAndSettle();

    final thumbnail = tester.getSize(find.byType(CollageStyleIcon).first);
    expect(thumbnail.aspectRatio, editor.document.ratio);
  });

  testWidgets("Torn paper puts the second photo over a fixed background", (
    tester,
  ) async {
    final editor = await open(tester, count: 2);
    await tester.tap(find.text("Style"));
    await tester.pumpAndSettle();
    expect(editor.document.style, CollageStyle.torn);
    await tester.tap(find.bySemanticsLabel("Photo 2 of 2"));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CollageCanvas>(find.byType(CollageCanvas)).selected,
      1,
    );
    expect(find.byTooltip("Replace"), findsOneWidget);
  });

  testWidgets(
    "Torn paper keeps the arrangement when returning to three photos",
    (tester) async {
      final editor = await open(tester, count: 3);
      editor.setStyle(CollageStyle.torn);
      editor.setFlip(1);
      final third = editor.document.photos.last;
      editor.remove(2);
      await tester.pumpAndSettle();
      await tester.tap(find.text("Layout"));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel("Layout 1"));
      await tester.pumpAndSettle();
      editor.add([third.file]);
      expect(editor.document.flip, 1);
    },
  );

  testWidgets("a selected photo survives resizing past the canvas height", (
    tester,
  ) async {
    final editor = await open(tester);
    editor.setStyle(CollageStyle.stamps);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel("Photo 3 of 5"));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(844, 230);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(find.byTooltip("Replace"), findsOneWidget);
  });

  testWidgets("a pinch across cell boundaries ends on the last pointer", (
    tester,
  ) async {
    final editor = await open(tester);
    final file = editor.document.photos.first.file;
    editor.updateAspect(file, 2 / 3);
    final first = tester.getCenter(find.bySemanticsLabel("Photo 1 of 5"));
    final a = await tester.startGesture(first);
    final b = await tester.startGesture(
      tester.getCenter(find.bySemanticsLabel("Photo 3 of 5")),
    );
    await tester.pump(const Duration(milliseconds: 350));
    for (var i = 0; i < 5; i++) {
      await a.moveBy(const Offset(-8, 0));
      await b.moveBy(const Offset(8, 0));
      await tester.pump();
    }
    await a.up();
    await tester.pump();
    expect(editor.canUndo, isFalse);
    final visible = editor.preview.photos.first;
    expect(visible.zoom, greaterThan(1));
    expect(editor.document.photos.first.zoom, 1);
    await b.up();
    await tester.pumpAndSettle();
    expect(editor.document.photos.first.zoom, visible.zoom);
    expect(editor.document.photos.first.focus, visible.focus);
    await tester.dragFrom(first, const Offset(-45, 21));
    await tester.pumpAndSettle();
    final focus = editor.document.photos.first.focus;
    editor.undo();
    expect(editor.document.photos.first.focus, isNot(focus));
    expect(editor.document.photos.first.zoom, greaterThan(1));
    editor.undo();
    expect(editor.canUndo, isFalse);
    expect(editor.document.photos.first.zoom, 1);
  });

  testWidgets(
    "Save keeps a held pinch as one edit when the touch is cancelled",
    (tester) async {
      final editor = await open(tester, count: 2);
      editor.updateAspect(editor.document.photos.last.file, 1);
      final center = tester.getCenter(find.bySemanticsLabel("Photo 2 of 2"));
      final a = await tester.startGesture(center - const Offset(18, 0));
      final b = await tester.startGesture(center + const Offset(18, 0));
      await a.moveBy(const Offset(-24, 0));
      await b.moveBy(const Offset(24, 0));
      await tester.pump();
      await a.up();
      final crop = editor.preview.photos.last;
      expect(crop.zoom, greaterThan(1));
      expect(editor.canUndo, isFalse);

      await tester.tap(find.text("Save"));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(editor.preview.photos.last, same(crop));
      await b.up();
      editor.undo();
      expect(editor.document.photos.last.zoom, 1);
      expect(editor.canUndo, isFalse);
      editor.redo();
      expect(editor.document.photos.last, same(crop));
    },
  );

  testWidgets(
    "a late photo size waits for the last finger of a smart-layout pinch",
    (tester) async {
      final editor = await open(tester, count: 2);
      final photos = editor.document.photos;
      editor.updateAspect(photos.first.file, 1.5);
      editor.updateAspect(photos.last.file, 1);
      editor.setLayout(
        editor.layouts.firstWhere((layout) => layout.id == "cols:2"),
      );
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.bySemanticsLabel("Photo 1 of 2"));
      final a = await tester.startGesture(center - const Offset(30, 0));
      final b = await tester.startGesture(center + const Offset(30, 0));
      await a.moveBy(const Offset(-30, 0));
      await b.moveBy(const Offset(30, 0));
      await tester.pump();
      await a.up();
      editor.updateAspect(photos.first.file, 2 / 3);
      await tester.pump();
      expect(editor.document.layout.cells.first.height, closeTo(.4, 1e-8));
      await b.up();
      await tester.pumpAndSettle();
      expect(editor.document.photos.first.zoom, greaterThan(1));
      expect(editor.document.layout.cells.first.height, closeTo(.6, 1e-8));
      editor.undo();
      expect(editor.document.photos.first.zoom, 1);
      expect(editor.document.layout.cells.first.height, closeTo(.6, 1e-8));
    },
  );

  testWidgets("dropping on the Torn background or outside cancels a swap", (
    tester,
  ) async {
    final editor = await open(tester, count: 4);
    editor.setStyle(CollageStyle.torn);
    await tester.pumpAndSettle();
    final before = editor.document;
    final background =
        tester.getTopLeft(find.bySemanticsLabel("Photo 1 of 4")) +
        const Offset(8, 8);
    final circle = tester.getRect(find.bySemanticsLabel("Photo 3 of 4"));
    final corner = circle.topLeft + const Offset(8, 8);
    for (final drop in [
      tester.getTopLeft(find.byType(CollageCanvas)),
      background,
      corner,
    ]) {
      final finger = await tester.startGesture(
        tester.getCenter(find.bySemanticsLabel("Photo 2 of 4")),
      );
      await tester.pump(const Duration(milliseconds: 350));
      await finger.moveTo(circle.center);
      await tester.pump();
      await finger.moveTo(drop);
      await finger.up();
      await tester.pumpAndSettle();
      expect(editor.document, same(before));
    }
    await tester.tapAt(corner);
    await tester.pumpAndSettle();
    expect(
      tester.widget<CollageCanvas>(find.byType(CollageCanvas)).selected,
      0,
    );
    editor.undo();
    expect(editor.canUndo, isFalse);
  });

  testWidgets("Layout picks up photo dimensions after a cancelled drag", (
    tester,
  ) async {
    final editor = await open(tester, count: 2);
    for (final photo in editor.document.photos) {
      editor.updateAspect(photo.file, 1);
    }
    await tester.tap(find.text("Layout"));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip("Undo"));
    await tester.pumpAndSettle();
    final previous = editor.layouts[1].id;
    final finger = await tester.startGesture(
      tester.getCenter(find.bySemanticsLabel("Photo 1 of 2")),
    );
    editor.updateAspect(editor.document.photos.last.file, 9 / 19.5);
    await finger.cancel();
    await tester.pumpAndSettle();
    expect(editor.canRedo, isTrue);
    final updated = editor.layouts[1].id;
    expect(updated, isNot(previous));
    await tester.tap(find.bySemanticsLabel("Layout 2"));
    await tester.pumpAndSettle();
    expect(editor.document.layout.id, updated);
  });

  testWidgets("undo during a drag discards the pending swap and keeps redo", (
    tester,
  ) async {
    final editor = await open(tester);
    await tester.tap(find.text("4:5"));
    await tester.pumpAndSettle();
    final finger = await tester.startGesture(
      tester.getCenter(find.bySemanticsLabel("Photo 1 of 5")),
    );
    await tester.pump(const Duration(milliseconds: 350));
    await finger.moveTo(
      tester.getCenter(find.bySemanticsLabel("Photo 2 of 5")),
    );
    await tester.pump();
    await tester.tap(find.byTooltip("Undo"));
    await finger.up();
    await tester.pumpAndSettle();
    expect(editor.canUndo, isFalse);
    expect(editor.canRedo, isTrue);
    expect(editor.document.photos.first.file.localID, "sample0");
  });

  testWidgets("the active layout opens frame controls and a drag is one edit", (
    tester,
  ) async {
    final editor = await open(tester);
    await tester.tap(find.text("Layout"));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel("Photo 1 of 5"));
    await tester.pumpAndSettle();
    final active = find.bySemanticsLabel("Layout 2");
    await tester.tap(active);
    await tester.pumpAndSettle();
    expect(find.text("Save"), findsOneWidget);
    expect(find.text("Outer"), findsOneWidget);
    final slider = find.byType(Slider);
    final drag = await tester.startGesture(tester.getCenter(slider));
    await drag.moveBy(const Offset(40, 0));
    await tester.pump();
    await drag.moveBy(const Offset(30, 0));
    await tester.pump();
    final margin = editor.preview.frame.outer;
    expect(margin, greaterThan(50));
    expect(editor.document.frame.outer, 20);
    await drag.up();
    await tester.pumpAndSettle();
    expect(editor.document.frame.outer, margin);
    await tester.tap(find.byTooltip("Undo"));
    await tester.pumpAndSettle();
    expect(editor.document.frame.outer, 20);
    await tester.tap(find.byTooltip("Redo"));
    await tester.pumpAndSettle();
    expect(editor.document.frame.outer, margin);
    await tester.tap(find.text("Color"));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel("Color 2"));
    await tester.pumpAndSettle();
    expect(editor.document.frame.color, Colors.black);
    await tester.tap(find.text("Back"));
    await tester.pumpAndSettle();
    await tester.tap(active);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel("Color 2"), findsOneWidget);
  });

  testWidgets("undo during a frame drag keeps the redo available", (
    tester,
  ) async {
    final editor = await open(tester);
    await tester.tap(find.text("Layout"));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel("Layout 2"));
    await tester.pumpAndSettle();
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(Slider)),
    );
    await finger.moveBy(const Offset(50, 0));
    await tester.pump();
    expect(editor.preview.frame.outer, greaterThan(20));
    await tester.tap(find.byTooltip("Undo"));
    await tester.pumpAndSettle();
    await finger.moveBy(const Offset(15, 0));
    await finger.up();
    await tester.pumpAndSettle();
    expect(editor.preview.frame.outer, 20);
    expect(editor.canUndo, isFalse);
    expect(editor.canRedo, isTrue);
  });

  for (final frameFirst in [true, false]) {
    testWidgets(
      "pinch and margin undo in release order (frame first $frameFirst)",
      (tester) async {
        final editor = await open(tester, count: 2);
        await tester.tap(find.text("Layout"));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel("Layout 2"));
        await tester.pumpAndSettle();
        final center = tester.getCenter(find.bySemanticsLabel("Photo 1 of 2"));
        editor.updateAspect(editor.document.photos.first.file, 2 / 3);
        final a = await tester.startGesture(center - const Offset(25, 0));
        final b = await tester.startGesture(center + const Offset(25, 0));
        await a.moveBy(const Offset(-30, 0));
        await b.moveBy(const Offset(30, 0));
        await tester.pump();
        final slider = await tester.startGesture(
          tester.getCenter(find.byType(Slider)),
        );
        await slider.moveBy(const Offset(30, 0));
        await tester.pump();
        final preview = editor.preview;
        await a.up();
        await (frameFirst ? slider : b).up();
        await tester.pump();
        await (frameFirst ? b : slider).up();
        await tester.pumpAndSettle();
        final frame = editor.document.frame;
        final zoom = editor.document.photos.first.zoom;
        expect(preview.frame, frame);
        expect(preview.photos.first.zoom, zoom);
        expect(frame.outer, greaterThan(20));
        expect(zoom, greaterThan(1));
        editor.undo();
        expect(editor.document.frame.outer, frameFirst ? frame.outer : 20);
        expect(editor.document.photos.first.zoom, frameFirst ? 1 : zoom);
        editor.undo();
        expect(editor.document.frame.outer, 20);
        expect(editor.document.photos.first.zoom, 1);
      },
    );
  }

  testWidgets("taps outside a rounded frame do not select a corner photo", (
    tester,
  ) async {
    final editor = await open(tester, count: 9);
    editor.commitFrame(
      defaultCollageFrame.copyWith(outer: 0, inner: 100, corners: 100),
    );
    await tester.pumpAndSettle();
    final photo = tester.getRect(find.bySemanticsLabel("Photo 1 of 9"));
    await tester.tapAt(photo.topLeft + const Offset(18, 18));
    await tester.pumpAndSettle();
    expect(find.text("Save"), findsOneWidget);
    await tester.tapAt(photo.center);
    await tester.pumpAndSettle();
    expect(find.text("Done"), findsOneWidget);
  });

  testWidgets("large text fits on a small screen", (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, size: const Size(320, 640));
    expect(find.text("Save").hitTestable(), findsOneWidget);
    expect(find.text("Layout").hitTestable(), findsOneWidget);
    await tester.tap(find.text("Layout"));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel("Layout 2"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Color"));
    await tester.pumpAndSettle();
    expect(find.text("Back").hitTestable(), findsOneWidget);
    expect(find.bySemanticsLabel("Color 2").hitTestable(), findsOneWidget);
  });

  testWidgets("dragging over multiple cells swaps only the final pair", (
    tester,
  ) async {
    final editor = await open(tester);
    final original = editor.document;
    Offset center(int n) =>
        tester.getCenter(find.bySemanticsLabel("Photo $n of 5"));
    final finger = await tester.startGesture(center(1));
    await tester.pump(const Duration(milliseconds: 350));
    await finger.moveTo(center(2));
    await tester.pump();
    await finger.moveTo(center(4));
    await tester.pump();
    expect(editor.canUndo, isFalse);
    await finger.up();
    await tester.pumpAndSettle();
    expect(editor.document.photos.map((p) => p.file.localID), [
      "sample3",
      "sample1",
      "sample2",
      "sample0",
      "sample4",
    ]);
    editor.undo();
    expect(editor.document, same(original));
  });

  testWidgets("ratio and layout buttons cycle while nine photos disable Add", (
    tester,
  ) async {
    final editor = await open(tester, count: 9, size: const Size(844, 390));
    await tester.tap(find.text("4:5"));
    await tester.pumpAndSettle();
    expect(editor.document.ratio, .8);
    final initial = editor.document.layout;
    await tester.tap(find.text("Layout"));
    await tester.pumpAndSettle();
    expect(editor.document.layout.id, isNot(initial.id));
    await tester.tap(find.bySemanticsLabel("Layout 1"));
    await tester.pumpAndSettle();
    expect(editor.document.layout.id, initial.id);
    expect(find.text("Add"), findsOneWidget);
    expect(find.text("Add").hitTestable(), findsNothing);
    expect(find.byType(CollageCanvas), findsOneWidget);
  });
}
