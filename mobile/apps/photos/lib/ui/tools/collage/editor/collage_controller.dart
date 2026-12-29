import "package:flutter/foundation.dart";
import "package:photos/models/file/file.dart";
import "package:photos/ui/tools/collage/editor/collage_document.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";

class CollageController extends ChangeNotifier {
  CollageController(List<EnteFile> files)
    : _history = [
        CollageDocument(
          photos: files.map(CollagePhoto.new).toList(),
          layout: CollageLayout.initial(files.length, CollageShape.square),
        ),
      ];

  final List<CollageDocument> _history;
  final _aspects = Map<EnteFile, double>.identity();
  int _index = 0;
  bool _layoutHeld = false;

  CollageDocument get document => _history[_index];
  bool get canUndo => _index > 0;
  bool get canRedo => _index + 1 < _history.length;

  void undo() {
    if (!canUndo) return;
    _index--;
    _refreshLayout();
  }

  void redo() {
    if (!canRedo) return;
    _index++;
    _refreshLayout();
  }

  void _commit(CollageDocument next) {
    _layoutHeld = false;
    _history.removeRange(_index + 1, _history.length);
    _history.add(next);
    _index++;
    notifyListeners();
  }

  List<CollageLayout> get layouts =>
      document.layout.choices(document.shape, _ratios(document.photos));

  void setShape(CollageShape shape) {
    final current = document;
    if (shape == current.shape && !current.layout.isStrip) return;
    _commit(
      CollageDocument(
        photos: current.photos,
        shape: shape,
        layout: current.layout.isStrip
            ? CollageLayout.initial(current.photos.length, shape)
            : current.layout.adapted(shape, _ratios(current.photos)),
      ),
    );
  }

  void setLayout(CollageLayout layout) {
    if (layout.id == document.layout.id) return;
    _commit(
      CollageDocument(
        photos: document.photos,
        shape: document.shape,
        layout: layout,
      ),
    );
  }

  void add(List<EnteFile> files) {
    if (files.isEmpty ||
        document.photos.length + files.length > collageMaxPhotos) {
      return;
    }
    _setPhotos([...document.photos, ...files.map(CollagePhoto.new)]);
  }

  void remove(int index) {
    if (document.photos.length <= collageMinPhotos) return;
    _setPhotos([...document.photos]..removeAt(index));
  }

  void replace(int index, EnteFile file) {
    if (document.photos[index].file == file) return;
    _setPhotos([...document.photos]..[index] = CollagePhoto(file));
  }

  void rotate(int index) {
    _setPhotos([...document.photos]..[index] = document.photos[index].rotate());
  }

  void swap(int from, int to) {
    if (from == to) return;
    final photos = [...document.photos];
    photos[from] = document.photos[to];
    photos[to] = document.photos[from];
    _setPhotos(photos);
  }

  void crop(int index, CollagePhoto photo) {
    final original = document.photos[index];
    if (photo.focus == original.focus && photo.zoom == original.zoom) return;
    _setPhotos([...document.photos]..[index] = photo);
  }

  void _setPhotos(List<CollagePhoto> photos) {
    _commit(
      CollageDocument(
        photos: photos,
        layout: document.layout.adapted(document.shape, _ratios(photos)),
        shape: document.shape,
      ),
    );
  }

  double? imageAspect(EnteFile file) => _aspects[file];

  void holdLayout() => _layoutHeld = document.layout.isSmart;

  void releaseLayout() {
    if (_layoutHeld) _refreshLayout();
  }

  void updateAspect(EnteFile file, double aspect) {
    if (_aspects[file] == aspect) return;
    _aspects[file] = aspect;
    if (!_layoutHeld) _refreshLayout();
  }

  void _refreshLayout() {
    _layoutHeld = false;
    final current = document;
    if (current.layout.isSmart) {
      final layout = current.layout.adapted(
        current.shape,
        _ratios(current.photos),
      );
      if (layout.id != current.layout.id ||
          !listEquals(layout.cells, current.layout.cells)) {
        _history[_index] = CollageDocument(
          photos: current.photos,
          shape: current.shape,
          layout: layout,
        );
      }
    }
    notifyListeners();
  }

  List<double> _ratios(List<CollagePhoto> photos) => photos.map((photo) {
    final file = photo.file;
    final aspect =
        _aspects[file] ??
        (file.width > 0 && file.height > 0 ? file.width / file.height : 0.75);
    return photo.turns.isOdd ? 1 / aspect : aspect;
  }).toList();
}
