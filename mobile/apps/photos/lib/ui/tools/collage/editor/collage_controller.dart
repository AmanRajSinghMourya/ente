import "package:flutter/foundation.dart";
import "package:photos/models/file/file.dart";
import "package:photos/ui/tools/collage/editor/collage_document.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";

const _fallbackPhotoAspect = 3 / 4;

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
  List<CollagePhoto>? _heldPhotos;
  CollageFrame? _slide;

  CollageDocument get document => _history[_index];
  CollageDocument get preview => _heldPhotos == null && _slide == null
      ? document
      : document.copyWith(photos: _heldPhotos, frame: _slide);
  bool get canUndo => _index > 0;
  bool get canRedo => _index + 1 < _history.length;

  void undo() {
    if (!canUndo) return;
    _slide = null;
    _index--;
    _refreshLayout();
  }

  void redo() {
    if (!canRedo) return;
    _slide = null;
    _index++;
    _refreshLayout();
  }

  void _commit(CollageDocument next, {bool keepGesture = false}) {
    if (!keepGesture) _heldPhotos = null;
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
      current.copyWith(
        shape: shape,
        layout: current.layout.isStrip
            ? CollageLayout.initial(current.photos.length, shape)
            : current.layout.adapted(shape, _ratios(current.photos)),
      ),
    );
  }

  void setLayout(CollageLayout layout) {
    if (layout.id == document.layout.id) return;
    _commit(document.copyWith(layout: layout));
  }

  void setStyle(CollageStyle style) {
    final current = document;
    if (current.style == style) return;
    var photos = current.photos;
    if (style != CollageStyle.none) {
      final order = style.photoOrder(_ratios(photos), current.shape);
      photos = [for (final index in order) photos[index]];
    }
    _commit(
      current.copyWith(
        style: style,
        frame: style.frame,
        flip: 0,
        photos: photos,
        layout: current.layout.isStrip
            ? CollageLayout.initial(photos.length, current.shape)
            : current.layout.adapted(current.shape, _ratios(photos)),
      ),
    );
  }

  void setFlip(int flip) {
    if (document.flip != flip) _commit(document.copyWith(flip: flip));
  }

  bool get isSliding => _slide != null;
  CollageFrame get frame => _slide ?? document.frame;

  void startFrameEdit() => _slide = document.frame;

  void previewFrame(CollageFrame next) {
    if (!isSliding || next == frame) return;
    _slide = next;
    notifyListeners();
  }

  void commitFrame([CollageFrame? value]) {
    final next = value ?? _slide;
    if (next == null) return;
    _slide = null;
    if (next == document.frame) {
      notifyListeners();
      return;
    }
    _commit(document.copyWith(frame: next), keepGesture: true);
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

  void commitCrop() {
    final photos = _heldPhotos;
    if (photos == null) return;
    for (final (index, photo) in photos.indexed) {
      final original = document.photos[index];
      if (photo.focus != original.focus || photo.zoom != original.zoom) {
        _setPhotos(photos);
        return;
      }
    }
  }

  void _setPhotos(List<CollagePhoto> photos) {
    _commit(
      document.copyWith(
        photos: photos,
        layout: document.layout.adapted(document.shape, _ratios(photos)),
      ),
    );
  }

  double? imageAspect(EnteFile file) => _aspects[file];

  bool get layoutHeld => _heldPhotos != null;

  void holdLayout() => _heldPhotos = document.photos.toList();

  CollagePhoto previewPhoto(int index) =>
      (_heldPhotos ?? document.photos)[index];

  void previewCrop(int index, CollagePhoto photo) {
    _heldPhotos?[index] = photo;
  }

  void releaseLayout() {
    if (!layoutHeld) return;
    _heldPhotos = null;
    if (document.layout.isSmart) _refreshLayout();
  }

  void updateAspect(EnteFile file, double aspect) {
    if (_aspects[file] == aspect) return;
    _aspects[file] = aspect;
    if (!layoutHeld) _refreshLayout();
  }

  void _refreshLayout() {
    _heldPhotos = null;
    final current = document;
    if (current.layout.isSmart) {
      final layout = current.layout.adapted(
        current.shape,
        _ratios(current.photos),
      );
      if (layout.id != current.layout.id ||
          !listEquals(layout.cells, current.layout.cells)) {
        _history[_index] = current.copyWith(layout: layout);
      }
    }
    notifyListeners();
  }

  List<double> _ratios(List<CollagePhoto> photos) => photos.map((photo) {
    final file = photo.file;
    final aspect =
        _aspects[file] ??
        (file.width > 0 && file.height > 0
            ? file.width / file.height
            : _fallbackPhotoAspect);
    return photo.turns.isOdd ? 1 / aspect : aspect;
  }).toList();
}
