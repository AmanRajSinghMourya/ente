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

void main() {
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

  testWidgets("select, rotate, undo and dismiss the floating toolbar", (
    tester,
  ) async {
    final editor = await open(tester);
    await tester.tap(find.bySemanticsLabel("Photo 1 of 5"));
    await tester.pumpAndSettle();
    expect(find.text("Done"), findsOneWidget);
    expect(editor.canUndo, isFalse);
    await tester.tap(find.byTooltip("Rotate"));
    await tester.pumpAndSettle();
    expect(editor.document.photos.first.turns, 1);
    await tester.tap(find.byTooltip("Undo"));
    await tester.pumpAndSettle();
    expect(editor.document.photos.first.turns, 0);
    await tester.tap(find.text("Done"));
    await tester.pumpAndSettle();
    expect(find.text("Save"), findsOneWidget);
    expect(editor.canUndo, isFalse);
    expect(editor.canRedo, isTrue);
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
    await b.up();
    await tester.pumpAndSettle();
    expect(editor.document.photos.first.zoom, greaterThan(1));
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

  testWidgets("large text fits on a small screen", (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, size: const Size(320, 640));
    expect(find.text("Save").hitTestable(), findsOneWidget);
    expect(find.text("Layout").hitTestable(), findsOneWidget);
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
