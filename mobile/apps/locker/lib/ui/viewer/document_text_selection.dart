import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:ente_ui/ocr/text_detection.dart";
import "package:ente_ui/ocr/text_overlay_widget.dart";
import "package:ente_ui/utils/toast_util.dart";
import "package:flutter/material.dart";
import "package:logging/logging.dart";

class DocumentTextSelection extends StatefulWidget {
  const DocumentTextSelection({
    super.key,
    required this.transformation,
    required this.viewport,
    required this.recognize,
    required this.child,
    this.sceneOrigin = Offset.zero,
    this.active = true,
    this.panFirst = false,
    this.topInset = 0,
    this.onActivate,
    this.onLongPressSelection,
    this.onTap,
  });

  final TransformationController transformation;
  final Size viewport;
  final Future<TextDetectionResult> Function() recognize;
  final Widget child;
  final Offset sceneOrigin;
  final bool active;
  final bool panFirst;
  final double topInset;
  final VoidCallback? onActivate;
  final VoidCallback? onLongPressSelection;
  final VoidCallback? onTap;

  @override
  State<DocumentTextSelection> createState() => _DocumentTextSelectionState();
}

class _DocumentTextSelectionState extends State<DocumentTextSelection> {
  static final _logger = Logger("DocumentOcr");
  final _selection = TextOverlayController();
  Future<TextDetectionResult>? _pending;
  TextDetectionResult? _result;

  @override
  void didUpdateWidget(DocumentTextSelection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      _pending = null;
      _result = null;
    }
  }

  Future<void> _onLongPress(LongPressStartDetails details) async {
    if (_pending != null) return;
    if (_result != null) {
      if (_selection.isPointOnSelectableText(details.globalPosition)) {
        _selection.selectTextAtPosition(details.globalPosition);
      }
      return;
    }
    final viewportAtPress = widget.viewport;
    widget.onActivate?.call();
    final pending = Future.sync(widget.recognize);
    setState(() {
      _pending = pending;
    });
    try {
      final result = await pending;
      if (!mounted || _pending != pending) return;
      setState(() => _result = result);
      if (ModalRoute.isCurrentOf(context) == false) return;
      if (result.blocks.isEmpty) {
        showShortToast(context, context.strings.ocrNoTextDetected);
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            _result != result ||
            !widget.active ||
            widget.viewport != viewportAtPress ||
            ModalRoute.isCurrentOf(context) == false) {
          return;
        }
        final box = context.findRenderObject() as RenderBox;
        _selection.selectTextAtPosition(
          box.localToGlobal(details.localPosition),
        );
      });
    } catch (error, stackTrace) {
      if (!mounted || _pending != pending) return;
      _logger.warning(
        "Could not recognize text",
        error.runtimeType,
        stackTrace,
      );
      if (ModalRoute.isCurrentOf(context) != false) {
        showShortToast(
          context,
          context.strings.somethingWentWrongPleaseTryAgain,
        );
      }
    } finally {
      if (mounted && _pending == pending) setState(() => _pending = null);
    }
  }

  void _onTap() {
    if (_selection.hasActiveSelection) {
      _selection.clearSelection();
    }
    widget.onTap?.call();
  }

  Rect _visibleSceneRect() {
    final view = widget.transformation;
    return Rect.fromPoints(
      view.toScene(Offset(0, widget.topInset)) - widget.sceneOrigin,
      view.toScene(widget.viewport.bottomRight(Offset.zero)) -
          widget.sceneOrigin,
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPressStart: _onLongPress,
      onTap: result == null ? null : _onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_pending != null)
            IgnorePointer(
              child: Center(
                child: LoadingComponent(
                  semanticsLabel: context.strings.ocrRecognizingText,
                ),
              ),
            ),
          if (widget.active && result != null && result.blocks.isNotEmpty)
            ListenableBuilder(
              listenable: widget.transformation,
              builder: (_, _) {
                final scale = widget.transformation.value.getMaxScaleOnAxis();
                return LayoutBuilder(
                  builder: (context, constraints) => TextOverlayWidget(
                    imageSize: result.imageSize,
                    textBlocks: result.blocks,
                    controller: _selection,
                    toolbarButtonTextStyle: TextStyles.body.copyWith(
                      color: Colors.white,
                    ),
                    isImageZoomed: scale > 1.01,
                    scrollable: widget.panFirst,
                    uiScale: scale,
                    uiOffset: Offset.zero,
                    visibleSceneRect: _visibleSceneRect().intersect(
                      Offset.zero & constraints.biggest,
                    ),
                    onLongPressSelection: widget.onLongPressSelection,
                    onTextCopied: () => showShortToast(
                      context,
                      context.strings.copiedToClipboard,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
