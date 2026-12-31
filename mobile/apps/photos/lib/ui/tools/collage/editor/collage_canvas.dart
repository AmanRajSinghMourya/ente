import "dart:async";
import "dart:math" as math;
import "dart:ui" as ui;

import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/models/file/file.dart";
import "package:photos/ui/tools/collage/editor/collage_art.dart";
import "package:photos/ui/tools/collage/editor/collage_controller.dart";
import "package:photos/ui/tools/collage/editor/collage_document.dart";
import "package:photos/ui/tools/collage/editor/collage_images.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";
import "package:photos/ui/tools/collage/editor/collage_painter.dart";
import "package:photos/ui/tools/collage/editor/collage_rive.dart";
import "package:photos/ui/tools/collage/editor/collage_toolbar.dart";

const _glide = Duration(milliseconds: 320);
const _curve = Cubic(0.32, 0.72, 0, 1);
const _liftScale = 1.04;
const _seamOverlap = 0.5;
const _minPreviewScale = 2.0;
const _previewStepPixels = 512;
const _maxPreviewSide = 4096;

class CollageCanvas extends StatefulWidget {
  const CollageCanvas({
    required this.controller,
    required this.selected,
    required this.onSelect,
    required this.tools,
    super.key,
  });

  final CollageController controller;
  final int selected;
  final ValueChanged<EnteFile?> onSelect;
  final CollagePhotoTools? tools;

  @override
  State<CollageCanvas> createState() => _CollageCanvasState();
}

class _CollageCanvasState extends State<CollageCanvas> {
  late final _hold = _SwapHold()
    ..onLongPressStart = _lift
    ..onLongPressMoveUpdate = _drag;

  CollageDocument get _document => widget.controller.document;
  Duration get _duration =>
      widget.controller.isSliding ? Duration.zero : _glide;
  late CollageGeometry _geometry;
  CollageStyle _style = CollageStyle.none;
  CollageArt? _art;
  CollageRive? _rive;
  final _images = Map<EnteFile, ui.Image>.identity();
  late RRect _page;
  int _fingers = 0;
  int _source = -1;
  int _target = -1;
  Offset? _liftOffset;
  double _initialZoom = 1;
  Offset _lastFocal = Offset.zero;

  @override
  void initState() {
    super.initState();
    unawaited(_loadArt());
  }

  @override
  void didUpdateWidget(CollageCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    unawaited(_loadArt());
    if (!widget.controller.layoutHeld) _liftOffset = null;
  }

  Future<void> _loadArt() async {
    final style = _document.style;
    if (style == _style) return;
    _style = style;
    _art?.dispose();
    _art = null;
    if (style == CollageStyle.none) {
      _rive?.dispose();
      _rive = null;
      return;
    }
    if (_rive == null) unawaited(_loadRive());
    try {
      final art = await CollageArt.load(style);
      if (mounted && _style == style && _art == null) {
        setState(() => _art = art);
      } else {
        art.dispose();
      }
    } catch (e, s) {
      Logger(
        "CollageCanvas",
      ).warning("Could not load ${style.name} artwork", e, s);
    }
  }

  Future<void> _loadRive() async {
    final file = await collageRiveFile(_style);
    if (!mounted ||
        file == null ||
        _rive != null ||
        _style == CollageStyle.none) {
      return;
    }
    setState(() => _rive = CollageRive(file, () => setState(() {})));
  }

  void _loaded(EnteFile file, ui.Image image) {
    _images[file] = image;
    widget.controller.updateAspect(file, image.width / image.height);
    if (_rive != null) setState(() {});
  }

  @override
  void dispose() {
    _hold.dispose();
    _rive?.dispose();
    _art?.dispose();
    super.dispose();
  }

  Offset _inCell(Offset point, CollageCell cell) {
    final local = point - _page.outerRect.topLeft;
    if (cell.angle == 0) return local;
    final delta = local - cell.rect.center;
    return cell.rect.center +
        Offset.fromDirection(
          delta.direction - cell.angle * math.pi / 180,
          delta.distance,
        );
  }

  int _hit(Offset point) {
    if (!_page.contains(point)) return -1;
    return _geometry.cells.lastIndexWhere((cell) {
      final local = _inCell(point, cell);
      return cell.mat == CollageMat.round
          ? cell.corners.toRRect(cell.paper).contains(local)
          : cell.paper.contains(local);
    });
  }

  void _down(PointerDownEvent event) {
    if (_fingers++ != 0) {
      if (_liftOffset == null) _hold.cancel();
      return;
    }
    _source = _hit(event.localPosition);
    if (_source < 0) return;
    widget.controller.holdLayout();
    if (!_geometry.cells[_source].isPage) _hold.addPointer(event);
  }

  void _scaleStart(ScaleStartDetails details) {
    if (!widget.controller.layoutHeld) return;
    _lastFocal = details.localFocalPoint;
    _initialZoom = widget.controller.previewPhoto(_source).zoom;
  }

  void _scale(ScaleUpdateDetails details) {
    if (!widget.controller.layoutHeld || _liftOffset != null) return;
    final photo = widget.controller.previewPhoto(_source);
    final aspect = widget.controller.imageAspect(photo.file);
    if (aspect == null) return;
    final cell = _geometry.cells[_source];
    final next = reframePhoto(
      photo,
      image: Size(aspect, 1),
      cell: cell.rect.size,
      from: _inCell(_lastFocal, cell) - cell.rect.topLeft,
      to: _inCell(details.localFocalPoint, cell) - cell.rect.topLeft,
      zoom: _initialZoom * details.scale,
    );
    _lastFocal = details.localFocalPoint;
    if (next != photo) {
      setState(() => widget.controller.previewCrop(_source, next));
    }
  }

  void _lift(LongPressStartDetails details) {
    if (!widget.controller.layoutHeld || _fingers != 1) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _liftOffset = Offset.zero;
      _target = _source;
    });
  }

  void _drag(LongPressMoveUpdateDetails details) {
    if (_liftOffset == null) return;
    final over = _hit(details.localPosition);
    final canSwap = over >= 0 && !_geometry.cells[over].isPage;
    setState(() {
      _liftOffset = details.offsetFromOrigin;
      if (canSwap && over != _target) {
        HapticFeedback.selectionClick();
      }
      _target = canSwap ? over : _source;
    });
  }

  void _release(PointerEvent event) {
    _fingers--;
    final controller = widget.controller;
    if (!controller.layoutHeld) return;
    if (event is! PointerCancelEvent) {
      if (_fingers != 0) return;
      if (_liftOffset != null) {
        controller.swap(_source, _target);
      } else {
        controller.commitCrop();
      }
    }
    controller.releaseLayout();
    setState(() => _liftOffset = null);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stage = constraints.biggest;
        final available = const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.md,
        ).deflateSize(stage);
        final preview = widget.controller.preview;
        final size = applyBoxFit(
          BoxFit.contain,
          Size(preview.ratio, 1),
          available,
        ).destination;
        if (size.isEmpty) {
          _images.clear();
          return const SizedBox.shrink();
        }
        final page = Alignment.center.inscribe(size, Offset.zero & stage);
        _geometry = preview.geometry(size);
        _page = _geometry.pageCorners.toRRect(page);
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                onPointerDown: _down,
                onPointerUp: _release,
                onPointerCancel: _release,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) {
                    final slot = _hit(details.localPosition);
                    widget.onSelect(
                      slot < 0 ? null : _document.photos[slot].file,
                    );
                  },
                  onScaleStart: _scaleStart,
                  onScaleUpdate: _scale,
                  child: Center(child: _sheet(preview, available)),
                ),
              ),
            ),
            if (widget.tools != null && _liftOffset == null)
              AnimatedPositioned.fromRect(
                rect: _toolRect(stage, _geometry.cells[widget.selected]),
                duration: _duration,
                curve: _curve,
                child: widget.tools!,
              ),
          ],
        );
      },
    );
  }

  Widget _sheet(CollageDocument preview, Size available) {
    final frame = preview.frame;
    _images.removeWhere(
      (file, _) => !preview.photos.any((photo) => identical(photo.file, file)),
    );
    final layer = _rive?.preview(
      document: preview,
      geometry: _geometry,
      images: _images,
      viewport: available * MediaQuery.devicePixelRatioOf(context),
      source: _source,
      target: _target,
      drag: _liftOffset,
      cropping: widget.controller.layoutHeld,
      immediate:
          widget.controller.isSliding ||
          MediaQuery.disableAnimationsOf(context),
    );
    final native = layer != null && _rive!.visible;
    final corners = _geometry.pageCorners;
    final art = native ? null : _art;
    final page = Offset.zero & _geometry.size;
    final hideDecor =
        _liftOffset != null &&
        (_style == CollageStyle.magnets || _style == CollageStyle.stamps);
    return AnimatedContainer(
      duration: _duration,
      curve: _curve,
      width: _page.width,
      height: _page.height,
      decoration: BoxDecoration(color: frame.color, borderRadius: corners),
      child: ClipRRect(
        borderRadius: corners,
        clipBehavior: _liftOffset == null ? Clip.antiAlias : Clip.none,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (layer != null)
              Positioned.fill(child: IgnorePointer(child: layer)),
            if (art != null)
              Positioned.fill(
                child: CustomPaint(
                  painter: _ArtPainter(
                    page,
                    (canvas) => art.paintPage(canvas, _geometry),
                  ),
                ),
              ),
            for (var i = 0; i < _geometry.cells.length; i++)
              if (_liftOffset == null || i != _source) _tile(i, native),
            if (art != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    duration: Motion.standard,
                    opacity: hideDecor ? 0 : 1,
                    child: CustomPaint(
                      painter: _ArtPainter(
                        page,
                        (canvas) => art.paintOver(canvas, _geometry),
                      ),
                    ),
                  ),
                ),
              ),
            if (_liftOffset != null) _tile(_source, false),
          ],
        ),
      ),
    );
  }

  Widget _tile(int index, bool native) {
    final photo = _document.photos[index];
    final art = native ? null : _art;
    final lifted = _liftOffset != null && index == _source;
    final selected = widget.selected == index;
    final slot = _liftOffset != null && index == _target ? _source : index;
    final cell = _geometry.cells[slot];
    final corners = cell.corners;
    final rect = lifted ? cell.paper.shift(_liftOffset!) : cell.paper;
    final bleed =
        _style == CollageStyle.none && widget.controller.frame.inner == 0;
    return AnimatedPositioned.fromRect(
      key: ObjectKey(photo.file),
      rect: bleed ? rect.inflate(_seamOverlap) : rect,
      duration: lifted ? Duration.zero : _duration,
      curve: _curve,
      child: Semantics(
        button: true,
        selected: selected,
        label: context.strings.photoViewerFilmstripPosition(
          current: index + 1,
          total: _geometry.cells.length,
        ),
        onTap: () => widget.onSelect(photo.file),
        child: AnimatedRotation(
          turns: lifted ? 0 : cell.angle / 360,
          duration: _duration,
          curve: _curve,
          child: AnimatedScale(
            duration: _glide,
            curve: _curve,
            scale: lifted ? _liftScale : 1,
            child: CustomPaint(
              painter: art == null
                  ? null
                  : _ArtPainter(
                      cell.paper,
                      (canvas) => art.paintCell(canvas, _geometry, cell),
                    ),
              foregroundPainter: art == null || selected && !cell.isPage
                  ? null
                  : _ArtPainter(
                      cell.paper,
                      (canvas) => art.paintEdge(canvas, _geometry, cell),
                    ),
              child: Container(
                margin: EdgeInsets.all(cell.pad),
                decoration: BoxDecoration(
                  borderRadius: corners,
                  boxShadow: lifted ? Shadows.floating : null,
                ),
                clipBehavior: Clip.antiAlias,
                foregroundDecoration: BoxDecoration(
                  borderRadius: corners,
                  border: selected
                      ? Border.all(
                          color: context.componentColors.primary,
                          width: 2,
                        )
                      : null,
                ),
                child: _PhotoTile(
                  photo: widget.controller.previewPhoto(index),
                  previewSize:
                      _geometry.cells[index].rect.longestSide *
                      MediaQuery.devicePixelRatioOf(context) *
                      math.max(_minPreviewScale, photo.zoom),
                  onLoaded: _loaded,
                  hidden: native,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Rect _toolRect(Size stage, CollageCell tile) {
    final cell = tile.paper.shift(_page.outerRect.topLeft);
    const size = CollagePhotoTools.size;
    const gap = Spacing.sm;
    final left = (cell.center.dx - size.width / 2).clamp(
      0.0,
      math.max(0.0, stage.width - size.width),
    );
    final above = cell.top - size.height - gap;
    final below = cell.bottom + gap;
    final top = above >= 0
        ? above
        : below + size.height <= stage.height
        ? below
        : cell.top + gap;
    return Offset(
          left.toDouble(),
          top.clamp(0.0, math.max(0.0, stage.height - size.height)).toDouble(),
        ) &
        size;
  }
}

class _ArtPainter extends CustomPainter {
  const _ArtPainter(this.bounds, this.draw);

  final Rect bounds;
  final void Function(Canvas) draw;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / bounds.width, size.height / bounds.height)
      ..translate(-bounds.left, -bounds.top);
    draw(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ArtPainter oldDelegate) => true;
}

class _SwapHold extends LongPressGestureRecognizer {
  _SwapHold() : super(duration: const Duration(milliseconds: 300));

  void cancel() {
    if (state == GestureRecognizerState.possible) {
      resolve(GestureDisposition.rejected);
    }
  }
}

class _PhotoTile extends StatefulWidget {
  const _PhotoTile({
    required this.photo,
    required this.previewSize,
    required this.onLoaded,
    required this.hidden,
  });

  final CollagePhoto photo;
  final double previewSize;
  final void Function(EnteFile, ui.Image) onLoaded;
  final bool hidden;

  @override
  State<_PhotoTile> createState() => _PhotoTileState();
}

class _PhotoTileState extends State<_PhotoTile> {
  StreamSubscription<ui.Image>? _subscription;
  ui.Image? _image;
  bool _failed = false;
  int _requested = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_PhotoTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    _load();
  }

  void _load() {
    final steps = (widget.previewSize / _previewStepPixels).ceil();
    final limit = widget.hidden ? CollageRive.previewSide : _maxPreviewSide;
    final side = math.min(limit, steps * _previewStepPixels);
    if (side <= _requested) return;
    _requested = side;
    unawaited(_subscription?.cancel());
    final file = widget.photo.file;
    _subscription = collagePreviews(file, side, withThumbnail: _image == null)
        .listen((image) {
          _image?.dispose();
          setState(() => _image = image);
          widget.onLoaded(file, image);
        }, onError: (Object error) => setState(() => _failed = true));
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.hidden) return const SizedBox.expand();
    final image = _image;
    if (image == null) {
      return ColoredBox(
        color: context.componentColors.fillLight,
        child: _failed
            ? Icon(
                Icons.broken_image_outlined,
                color: context.componentColors.iconColor,
                semanticLabel: context.strings.somethingWentWrong,
              )
            : null,
      );
    }
    return CustomPaint(painter: _PhotoPainter(image, widget.photo));
  }
}

class _PhotoPainter extends CustomPainter {
  const _PhotoPainter(this.image, this.photo);

  final ui.Image image;
  final CollagePhoto photo;

  @override
  void paint(Canvas canvas, Size size) {
    paintCollagePhoto(canvas, Offset.zero & size, image, photo);
  }

  @override
  bool shouldRepaint(_PhotoPainter oldDelegate) =>
      image != oldDelegate.image || photo != oldDelegate.photo;
}
