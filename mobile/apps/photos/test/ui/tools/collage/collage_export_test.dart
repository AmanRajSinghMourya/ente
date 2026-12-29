import "dart:async";
import "dart:io";
import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:image/image.dart" as img;
import "package:photos/core/cache/image_cache.dart";
import "package:photos/core/cache/thumbnail_in_memory_cache.dart";
import "package:photos/models/file/file.dart";
import "package:photos/models/file/file_type.dart";
import "package:photos/ui/tools/collage/editor/collage_document.dart";
import "package:photos/ui/tools/collage/editor/collage_export.dart";
import "package:photos/ui/tools/collage/editor/collage_images.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
    "a missing original leaves a preview but prevents a partial export",
    () async {
      final missing = photo("missing.png", null);
      final preview = await collagePreviews(missing, 64).single;
      addTearDown(preview.dispose);
      expect(preview.width, 8);
      final document = CollageDocument(
        photos: [CollagePhoto(missing), CollagePhoto(photo("other.png", null))],
        layout: CollageLayout.initial(2, CollageShape.square),
      );
      await expectLater(renderCollage(document), throwsStateError);
    },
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
    "4:5 export preserves spacing, photo order and a rotated crop",
    () async {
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
            turns: 1,
            zoom: 2,
            focus: const Offset(0.5, 0.75),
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
      int colorAt(int x, int y) =>
          pixels!.getUint32((y * result.width + x) * 4);
      expect(colorAt(0, 0), 0xFFFFFFFF);
      expect(colorAt(1638, 256), 0x00FF00FF);
      expect(colorAt(1638, 2048), 0xFFFFFFFF);
      expect(colorAt(1638, 3072), 0x0000FFFF);
    },
  );
}
