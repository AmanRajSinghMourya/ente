import "dart:async";
import "dart:math" as math;
import "dart:ui" as ui;

import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/models/file/file.dart";
import "package:photos/ui/tools/collage/editor/collage_controller.dart";
import "package:photos/ui/tools/collage/editor/collage_document.dart";
import "package:photos/ui/tools/collage/editor/collage_images.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";
import "package:photos/ui/tools/collage/editor/collage_painter.dart";
import "package:photos/ui/tools/collage/editor/collage_toolbar.dart";

const _glide = Duration(milliseconds: 320);
const _curve = Cubic(0.32, 0.72, 0, 1);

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
  late RRect _page;
  int _fingers = 0;
  int _source = -1;
  int _target = -1;
  Offset? _liftOffset;
  double _initialZoom = 1;
  Offset _lastFocal = Offset.zero;

  @override
  void didUpdateWidget(CollageCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.controller.layoutHeld) _liftOffset = null;
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  Rect _cellRect(int index) =>
      _geometry.cells[index].rect.shift(_page.outerRect.topLeft);

  int _hit(Offset point) {
    if (!_page.contains(point)) return -1;
    final local = point - _page.outerRect.topLeft;
    return _geometry.cells.indexWhere((cell) => cell.rect.contains(local));
  }

  void _down(PointerDownEvent event) {
    if (_fingers++ != 0) {
      if (_liftOffset == null) _hold.cancel();
      return;
    }
    _source = _hit(event.localPosition);
    if (_source < 0) return;
    widget.controller.holdLayout();
    _hold.addPointer(event);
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
    final rect = _cellRect(_source);
    final next = reframePhoto(
      photo,
      image: Size(aspect, 1),
      cell: rect.size,
      from: _lastFocal - rect.topLeft,
      to: details.localFocalPoint - rect.topLeft,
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
    setState(() {
      _liftOffset = details.offsetFromOrigin;
      if (over >= 0 && over != _target) {
        HapticFeedback.selectionClick();
        _target = over;
      }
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
        controller.crop(_source, controller.previewPhoto(_source));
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
        final available = EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.md,
        ).deflateSize(stage);
        final preview = widget.controller.preview;
        final frame = preview.frame;
        final size = applyBoxFit(
          BoxFit.contain,
          Size(preview.ratio, 1),
          available,
        ).destination;
        final page = Alignment.center.inscribe(size, Offset.zero & stage);
        _geometry = preview.layout.geometry(size, frame);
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
                  child: Center(child: _sheet(frame)),
                ),
              ),
            ),
            if (widget.tools != null && _liftOffset == null)
              AnimatedPositioned.fromRect(
                rect: _toolRect(stage, _cellRect(widget.selected)),
                duration: _duration,
                curve: _curve,
                child: widget.tools!,
              ),
          ],
        );
      },
    );
  }

  Widget _sheet(CollageFrame frame) {
    final corners = _geometry.pageCorners;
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
            for (var i = 0; i < _geometry.cells.length; i++)
              if (_liftOffset == null || i != _source) _tile(i),
            if (_liftOffset != null) _tile(_source),
          ],
        ),
      ),
    );
  }

  Widget _tile(int index) {
    final photo = _document.photos[index];
    final frame = widget.controller.frame;
    final lifted = _liftOffset != null && index == _source;
    final selected = widget.selected == index;
    final slot = _liftOffset != null && index == _target ? _source : index;
    final cell = _geometry.cells[slot];
    final corners = cell.corners;
    final rect = lifted ? cell.rect.shift(_liftOffset!) : cell.rect;
    return AnimatedPositioned.fromRect(
      key: ObjectKey(photo.file),
      rect: frame.inner == 0 ? rect.inflate(0.5) : rect,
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
        child: AnimatedScale(
          duration: _glide,
          curve: _curve,
          scale: lifted ? 1.04 : 1,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: corners,
              boxShadow: lifted ? Shadows.floating : null,
            ),
            clipBehavior: Clip.antiAlias,
            foregroundDecoration: BoxDecoration(
              borderRadius: corners,
              border: selected
                  ? Border.all(color: context.componentColors.primary, width: 2)
                  : null,
            ),
            child: _PhotoTile(
              photo: widget.controller.previewPhoto(index),
              previewSize:
                  _geometry.cells[index].rect.longestSide *
                  MediaQuery.devicePixelRatioOf(context) *
                  math.max(2.0, photo.zoom),
              onAspect: widget.controller.updateAspect,
            ),
          ),
        ),
      ),
    );
  }

  Rect _toolRect(Size stage, Rect cell) {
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
    required this.onAspect,
  });

  final CollagePhoto photo;
  final double previewSize;
  final void Function(EnteFile, double) onAspect;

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
    final side = math.min(4096, (widget.previewSize / 512).ceil() * 512);
    if (side <= _requested) return;
    _requested = side;
    unawaited(_subscription?.cancel());
    final file = widget.photo.file;
    _subscription = collagePreviews(file, side, withThumbnail: _image == null)
        .listen((image) {
          _image?.dispose();
          setState(() => _image = image);
          widget.onAspect(file, image.width / image.height);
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
    return TweenAnimationBuilder<double>(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : _glide,
      curve: _curve,
      tween: Tween(end: widget.photo.turns.toDouble()),
      builder: (_, turns, _) =>
          CustomPaint(painter: _PhotoPainter(image, widget.photo, turns)),
    );
  }
}

class _PhotoPainter extends CustomPainter {
  const _PhotoPainter(this.image, this.photo, this.turns);

  final ui.Image image;
  final CollagePhoto photo;
  final double turns;

  @override
  void paint(Canvas canvas, Size size) {
    final angle = (turns - photo.turns) * math.pi / 2;
    if (angle == 0) {
      paintCollagePhoto(canvas, Offset.zero & size, image, photo);
      return;
    }
    final cos = math.cos(angle).abs();
    final sin = math.sin(angle).abs();
    final bounds = Rect.fromCenter(
      center: Offset.zero,
      width: size.width * cos + size.height * sin,
      height: size.height * cos + size.width * sin,
    );
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(size.width / 2, size.height / 2)
      ..rotate(angle);
    paintCollagePhoto(canvas, bounds, image, photo);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PhotoPainter oldDelegate) =>
      image != oldDelegate.image ||
      photo != oldDelegate.photo ||
      turns != oldDelegate.turns;
}
