import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/models/file/dummy_file.dart";
import "package:photos/models/file/file.dart";
import "package:photos/models/file/file_type.dart";
import "package:photos/ui/tools/collage/editor/collage_photo_picker.dart";
import "package:photos/ui/viewer/gallery/component/gallery_file_widget.dart";
import "package:photos/ui/viewer/gallery/swipe_to_select_helper.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("only offers photos outside the collage in gallery order", () {
    final used = _photo(1)..uploadedFileID = 11;
    final local = _photo(2)..localID = "local";
    final live = _photo(3)..fileType = FileType.livePhoto;
    final image = _photo(4);
    final files = [
      _photo(5)..uploadedFileID = 11,
      live,
      _photo(6)..fileType = FileType.video,
      _photo(7)..localID = "local",
      image,
      _photo(8)..fileType = FileType.other,
      _photo(9),
    ];
    expect(collagePickerFiles(files, [used, local, _photo(9)]), [live, image]);
  });

  testWidgets("tapping a second gallery tile replaces the first photo", (
    tester,
  ) async {
    final selection = CollagePickedPhotos(1, onFull: () => fail("Full"));
    addTearDown(selection.dispose);
    final tiles = [
      GallerySelectionTile(const ColoredBox(color: Colors.red)),
      GallerySelectionTile(const ColoredBox(color: Colors.blue)),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final tile in tiles)
              Expanded(
                child: GalleryFileWidget(
                  file: tile,
                  selectedFiles: selection,
                  limitSelectionToOne: true,
                  tag: "picker",
                  photoGridSize: 3,
                  currentUserID: null,
                ),
              ),
          ],
        ),
      ),
    );
    for (final tile in tiles) {
      await tester.tap(find.byWidget(tile.child));
      await tester.pump();
      expect(selection.files.single, same(tile));
    }
  });

  test("a full selection can release an album alias and add another photo", () {
    var warnings = 0;
    final selection = CollagePickedPhotos(2, onFull: () => warnings++);
    addTearDown(selection.dispose);
    final first = _photo(1)..uploadedFileID = 11;
    final other = _photo(2);
    final last = _photo(3);
    selection.toggleSelection(first);
    selection.toggleSelection(other);
    selection.toggleSelection(last);
    expect(selection.files.toList(), [first, other]);
    expect(warnings, 1);
    selection.toggleSelection(_photo(4)..uploadedFileID = 11);
    selection.toggleSelection(last);
    expect(selection.files.toList(), [other, last]);
    expect(warnings, 1);
  });

  test("a swipe caps unique picks and keeps earlier picks on reversal", () {
    var warnings = 0;
    final selection = CollagePickedPhotos(3, onFull: () => warnings++);
    addTearDown(selection.dispose);
    final first = _photo(1)..uploadedFileID = 11;
    final existing = _photo(2);
    final next = _photo(3);
    final files = [
      first,
      DummyFile(groupID: "day", index: 0),
      _photo(4)..uploadedFileID = 11,
      existing,
      next,
      _photo(5),
      _photo(6),
    ];
    final swipe = SwipeToSelectHelper(
      allFiles: files,
      selectedFiles: selection,
    );
    addTearDown(swipe.dispose);
    selection.toggleSelection(existing);
    selection.startTouch();
    swipe.startSelection(first);
    swipe.updateSelection(files[5]);
    swipe.updateSelection(files.last);
    expect(selection.files.toList(), [existing, first, next]);
    expect(warnings, 1);
    swipe.updateSelection(first);
    expect(selection.files.toList(), [existing, first]);
    swipe.endSelection();
  });

  test("a swipe across its starting tile fills the freed slot", () {
    final files = List.generate(3, _photo);
    final selection = CollagePickedPhotos(2, onFull: () {});
    addTearDown(selection.dispose);
    final swipe = SwipeToSelectHelper(
      allFiles: files,
      selectedFiles: selection,
    );
    addTearDown(swipe.dispose);
    selection.startTouch();
    swipe.startSelection(files[1]);
    swipe.updateSelection(files[2]);
    swipe.updateSelection(files[0]);
    expect(selection.files.toList(), [files[1], files[0]]);
  });

  test("reversing a deselection restores the original picking order", () {
    final files = List.generate(5, _photo);
    final selection = CollagePickedPhotos(3, onFull: () => fail("Full"));
    addTearDown(selection.dispose);
    final swipe = SwipeToSelectHelper(
      allFiles: files,
      selectedFiles: selection,
    );
    addTearDown(swipe.dispose);
    selection.selectAll({files[2], files[4], files.first});
    selection.startTouch();
    swipe.startSelection(files.first);
    swipe.updateSelection(files[3]);
    expect(selection.files.toList(), [files[4]]);
    swipe.updateSelection(files.first);
    expect(selection.files.toList(), [files[2], files[4]]);
    swipe.endSelection();
  });
}

EnteFile _photo(int id) => EnteFile()
  ..generatedID = id
  ..fileType = FileType.image;
