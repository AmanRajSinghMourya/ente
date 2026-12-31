import "dart:async";
import "dart:io";
import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:image/image.dart" as img;
import "package:photos/core/cache/image_cache.dart";
import "package:photos/core/cache/thumbnail_in_memory_cache.dart";
import "package:photos/core/constants.dart" show thumbnailSmallSize;
import "package:photos/models/file/file.dart";
import "package:photos/models/file/file_type.dart";
import "package:photos/ui/tools/collage/editor/collage_document.dart";
import "package:photos/ui/tools/collage/editor/collage_export.dart";
import "package:photos/ui/tools/collage/editor/collage_images.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";

import "collage_test_support.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (rustTestSkipReason == null) setUpAll(initializeTestRust);
  late Directory directory;

  setUp(() {
    directory = Directory.systemTemp.createTempSync("collage-export-");
  });

  tearDown(() {
    FileLruCache.clearAll();
    ThumbnailInMemoryLruCache.clearAll();
    directory.deleteSync(recursive: true);
  });

  EnteFile photo(String name, img.Image? original) {
    final file = EnteFile()
      ..fileType = FileType.image
      ..localID = name
      ..title = name;
    final source = File("${directory.path}/${file.title}");
    if (original != null) source.writeAsBytesSync(img.encodePng(original));
    FileLruCache.put("${file.tag}falsefalse", source);
    ThumbnailInMemoryLruCache.put(
      file,
      img.encodePng(img.Image(width: 8, height: 4)),
    );
    return file;
  }

  test(
    "the final preview respects the decode limit and source aspect",
    () async {
      final file = photo("wide.png", img.Image(width: 160, height: 80));
      final previews = await collagePreviews(file, 64).toList();
      for (final image in previews) {
        addTearDown(image.dispose);
      }
      expect(previews.last.width, 64);
      expect(previews.last.height, 32);
    },
  );

  test(
    "offline export uses the visible thumbnail only for the missing original",
    () async {
      final missing = photo("missing.png", null);
      final green = img.fill(
        img.Image(width: 8, height: 4),
        color: img.ColorRgb8(0, 255, 0),
      );
      ThumbnailInMemoryLruCache.clearCache(missing);
      ThumbnailInMemoryLruCache.put(
        missing,
        img.encodePng(green),
        thumbnailSmallSize,
      );
      final blue = img.fill(
        img.Image(width: 80, height: 80),
        color: img.ColorRgb8(0, 0, 255),
      );
      final preview = await collagePreviews(missing, 64).single;
      addTearDown(preview.dispose);
      expect(preview.width, 8);
      final document = CollageDocument(
        photos: [CollagePhoto(missing), CollagePhoto(photo("other.png", blue))],
        shape: CollageShape.portrait45,
        layout: CollageLayout.initial(2, CollageShape.portrait45),
      );
      final result = await renderCollage(document);
      addTearDown(result.dispose);
      final pixels = await result.toByteData(format: ImageByteFormat.rawRgba);
      int center(int y) =>
          pixels!.getUint32((y * result.width + result.width ~/ 2) * 4);
      expect(center(1024), 0x00FF00FF);
      expect(center(3072), 0x0000FFFF);
    },
    skip: rustTestSkipReason,
  );

  test("closing the editor mid-decode disposes the late image", () async {
    final file = photo("cancel.png", img.Image(width: 160, height: 80));
    final released = Completer<void>();
    late StreamSubscription<Image> subscription;
    Image.onCreate = (image) {
      if (image.width == 64) unawaited(subscription.cancel());
    };
    Image.onDispose = (image) {
      if (image.width == 64) released.complete();
    };
    addTearDown(() => Image.onCreate = Image.onDispose = null);
    subscription = collagePreviews(file, 64).listen((image) {
      expect(image.width, 8);
      image.dispose();
    });
    await released.future;
  });

  test("an unsupported RAW original can use the gallery preview", () async {
    final raw = photo("photo.dng", null);
    File("${directory.path}/${raw.title}").writeAsBytesSync([0, 1, 2]);
    final image = await loadCollageImage(raw, 64, cover: const Size.square(64));
    addTearDown(image.dispose);
    expect(image.width, 8);
    expect(image.height, 4);
  });

  test(
    "export clips corner photos to the same rounded page as the preview",
    () async {
      final green = img.fill(
        img.Image(width: 80, height: 80),
        color: img.ColorRgb8(0, 255, 0),
      );
      final document = CollageDocument(
        photos: List.generate(9, (i) => CollagePhoto(photo("$i.png", green))),
        layout: CollageLayout.initial(9, CollageShape.square),
        frame: defaultCollageFrame.copyWith(outer: 0, inner: 100, corners: 100),
      );
      final result = await renderCollage(document);
      addTearDown(result.dispose);
      final pixels = await result.toByteData(format: ImageByteFormat.rawRgba);
      int diagonal(int i) => pixels!.getUint32((i * result.width + i) * 4);
      expect(diagonal(205), 0xFFFFFFFF);
      expect(diagonal(410), 0x00FF00FF);
    },
    skip: rustTestSkipReason,
  );

  test(
    "zero spacing joins the photos and rounds only the outside corners",
    () async {
      CollagePhoto solid(String name, img.Color color) => CollagePhoto(
        photo(name, img.fill(img.Image(width: 80, height: 80), color: color)),
      );
      final document = CollageDocument(
        photos: [
          solid("green.png", img.ColorRgb8(0, 255, 0)),
          solid("blue.png", img.ColorRgb8(0, 0, 255)),
        ],
        shape: CollageShape.portrait45,
        layout: CollageLayout.initial(2, CollageShape.portrait45),
        frame: (
          outer: 50,
          inner: 0,
          corners: 50,
          color: const Color(0xFFF2B3AD),
        ),
      );
      final result = await renderCollage(document);
      addTearDown(result.dispose);
      final pixels = await result.toByteData(format: ImageByteFormat.rawRgba);
      int colorAt(int x, int y) =>
          pixels!.getUint32((y * result.width + x) * 4);
      expect(colorAt(0, 0), 0xF2B3ADFF);
      expect(colorAt(135, 135), 0xF2B3ADFF);
      expect(colorAt(135, 2047), 0x00FF00FF);
      expect(colorAt(135, 2048), 0x0000FFFF);
    },
    skip: rustTestSkipReason,
  );

  test("4:5 export preserves spacing, photo order and a zoomed crop", () async {
    final split = img.Image(width: 160, height: 80);
    for (final pixel in split) {
      pixel.setRgb(pixel.x < 80 ? 255 : 0, pixel.x < 80 ? 0 : 255, 0);
    }
    final blue = img.fill(
      img.Image(width: 80, height: 80),
      color: img.ColorRgb8(0, 0, 255),
    );
    const shape = CollageShape.portrait45;
    final document = CollageDocument(
      photos: [
        CollagePhoto(
          photo("split.png", split),
          zoom: 2,
          focus: const Offset(0.75, 0.5),
        ),
        CollagePhoto(photo("blue.png", blue)),
      ],
      shape: shape,
      layout: CollageLayout.initial(2, shape),
    );

    final result = await renderCollage(document);
    addTearDown(result.dispose);
    expect(result.width, 3277);
    expect(result.height, 4096);
    final pixels = await result.toByteData(format: ImageByteFormat.rawRgba);
    int colorAt(int x, int y) => pixels!.getUint32((y * result.width + x) * 4);
    expect(colorAt(0, 0), 0xFFFFFFFF);
    expect(colorAt(1638, 256), 0x00FF00FF);
    expect(colorAt(1638, 2048), 0xFFFFFFFF);
    expect(colorAt(1638, 3072), 0x0000FFFF);
  }, skip: rustTestSkipReason);
}
