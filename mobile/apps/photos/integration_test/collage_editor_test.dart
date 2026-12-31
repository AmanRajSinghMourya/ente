import "dart:io";

import "package:ente_strings/ente_strings.dart";
import "package:flutter_test/flutter_test.dart";
import "package:image/image.dart" as img;
import "package:integration_test/integration_test.dart";
import "package:material_ui/material_ui.dart";
import "package:path_provider/path_provider.dart";
import "package:photos/core/cache/image_cache.dart";
import "package:photos/core/cache/thumbnail_in_memory_cache.dart";
import "package:photos/models/file/file.dart";
import "package:photos/models/file/file_type.dart";
import "package:photos/src/rust/frb_generated.dart";
import "package:photos/ui/tools/collage/editor/collage_canvas.dart";
import "package:photos/ui/tools/collage/editor/collage_editor_page.dart";
import "package:photos/ui/tools/collage/editor/collage_export.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";
import "package:photos/ui/tools/collage/editor/collage_style_icon.dart";
import "package:rive/rive.dart" as rive;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await EntePhotosRust.init();
    await rive.RiveNative.init();
  });

  testWidgets("export plain and styled 9:16 JPEGs after undo", (tester) async {
    final directory = await (await getTemporaryDirectory()).createTemp(
      "collage-",
    );
    addTearDown(() async {
      FileLruCache.clearAll();
      ThumbnailInMemoryLruCache.clearAll();
      await directory.delete(recursive: true);
    });

    EnteFile photo(String name, img.Color color) {
      final file = EnteFile()
        ..fileType = FileType.image
        ..localID = name
        ..title = name;
      final bytes = img.encodePng(
        img.fill(img.Image(width: 80, height: 80), color: color),
      );
      final source = File("${directory.path}/$name")..writeAsBytesSync(bytes);
      FileLruCache.put("${file.tag}falsefalse", source);
      ThumbnailInMemoryLruCache.put(file, bytes);
      return file;
    }

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        supportedLocales: StringsLocalizations.supportedLocales,
        locale: const Locale("en"),
        home: CollageEditorPage([
          photo("red.png", img.ColorRgb8(255, 0, 0)),
          photo("blue.png", img.ColorRgb8(0, 0, 255)),
        ]),
      ),
    );
    await tester.pumpAndSettle();
    final canvas = find.byType(CollageCanvas);
    final controller = tester.widget<CollageCanvas>(canvas).controller;
    await tester.tap(find.text("9:16"));
    await tester.pumpAndSettle();
    final board = find.descendant(
      of: canvas,
      matching: find.byType(rive.RiveProceduralRenderingWidget),
    );
    final styleButton = find.text("Style");
    final thumbnails = find.descendant(
      of: find.byType(CollageStyleIcon),
      matching: find.byType(RawImage),
    );

    Future<void> waitFor(Finder target, {int count = 1, String? reason}) async {
      for (
        var frame = 0;
        frame < 120 && target.evaluate().length < count;
        frame++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(target, findsNWidgets(count), reason: reason);
    }

    Future<void> nextStyle(CollageStyle style) async {
      await tester.tap(styleButton);
      await tester.pumpAndSettle();
      expect(controller.document.style, style);
      await waitFor(board, reason: style.name);
    }

    await tester.tap(find.bySemanticsLabel("Photo 1 of 2"));
    await tester.pumpAndSettle();
    expect(find.text("Done"), findsOneWidget);
    await waitFor(styleButton);
    await nextStyle(CollageStyle.torn);
    expect(find.text("Save"), findsOneWidget);
    await waitFor(thumbnails, count: 4);
    await tester.tap(find.byTooltip("Undo"));
    await tester.pumpAndSettle();
    expect(controller.document.style, CollageStyle.none);
    expect(board, findsNothing);
    final jpeg = img.decodeJpg(await exportCollage(controller.document))!;
    expect(jpeg.width, 2304);
    expect(jpeg.height, 4096);
    final top = jpeg.getPixel(1152, 1024);
    final bottom = jpeg.getPixel(1152, 3072);
    expect(top.r - top.b, greaterThan(240));
    expect(bottom.b - bottom.r, greaterThan(240));
    for (final style in CollageStyle.values.skip(1)) {
      await nextStyle(style);
      final document = controller.document;
      final styled = img.decodeJpg(await exportCollage(document))!;
      expect(styled.width, jpeg.width);
      expect(styled.height, jpeg.height);
      final cells = document.geometry(const Size(2304, 4096)).cells;
      final point = cells.last.rect.center;
      final pixel = styled.getPixel(point.dx.round(), point.dy.round());
      expect(pixel.b, greaterThan(pixel.r), reason: style.name);
    }
    expect(tester.takeException(), isNull);
  });
}
