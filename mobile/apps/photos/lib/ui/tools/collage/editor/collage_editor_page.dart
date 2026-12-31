import "package:ente_components/ente_components.dart";
import "package:ente_components/hugeicons.dart";
import "package:ente_strings/ente_strings.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/models/file/file.dart";
import "package:photos/ui/components/buttons/button_widget.dart";
import "package:photos/ui/tools/collage/collage_save.dart";
import "package:photos/ui/tools/collage/editor/collage_canvas.dart";
import "package:photos/ui/tools/collage/editor/collage_controller.dart";
import "package:photos/ui/tools/collage/editor/collage_export.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";
import "package:photos/ui/tools/collage/editor/collage_photo_picker.dart";
import "package:photos/ui/tools/collage/editor/collage_rive.dart";
import "package:photos/ui/tools/collage/editor/collage_toolbar.dart";
import "package:photos/utils/dialog_util.dart";

class CollageEditorPage extends StatefulWidget {
  const CollageEditorPage(this.files, {super.key});

  final List<EnteFile> files;

  static bool isValidCount(int count) =>
      count >= collageMinPhotos && count <= collageMaxPhotos;

  @override
  State<CollageEditorPage> createState() => _CollageEditorPageState();
}

class _CollageEditorPageState extends State<CollageEditorPage> {
  late final _controller = CollageController(widget.files)
    ..addListener(_refresh);
  EnteFile? _selected;
  bool _saving = false;
  bool _swapping = false;

  int get _selection => _controller.document.photos.indexWhere(
    (photo) => identical(photo.file, _selected),
  );

  void _refresh() {
    setState(() {
      if (_selection < 0) {
        _selected = null;
        _swapping = false;
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final index = _selection;
    final count = _controller.document.photos.length;
    return PopScope<bool>(
      canPop: !_saving && !_controller.canUndo,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _confirmDiscard();
      },
      child: AbsorbPointer(
        absorbing: _saving,
        child: Scaffold(
          appBar: _appBar(),
          body: SafeArea(
            top: false,
            child: FutureBuilder(
              future: collageRiveFile,
              builder: (context, styles) => Column(
                children: [
                  Expanded(
                    child: CollageCanvas(
                      controller: _controller,
                      styles: styles.data,
                      selected: index,
                      onSelect: _select,
                      tools: index < 0 || _swapping
                          ? null
                          : CollagePhotoTools(
                              onReplace: () => _pick(replace: index),
                              onRemove: count > collageMinPhotos
                                  ? () => _controller.remove(index)
                                  : null,
                            ),
                    ),
                  ),
                  CollageToolbar(
                    controller: _controller,
                    styles: styles.data,
                    onClearSelection: () => _select(null),
                    onAdd: count < collageMaxPhotos ? () => _pick() : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  AppBar _appBar() {
    final strings = context.strings;
    final colors = context.componentColors;
    final label = _selected == null ? strings.save : strings.done;
    Widget action(String text, Color color, VoidCallback onTap) => TextButton(
      key: ValueKey(text),
      onPressed: onTap,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, style: TextStyles.large.copyWith(color: color)),
      ),
    );
    return AppBar(
      automaticallyImplyLeading: false,
      elevation: 0,
      title: Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: action(
                strings.cancel,
                colors.textBase,
                () => Navigator.maybePop(context),
              ),
            ),
          ),
          IconButton(
            tooltip: strings.undo,
            onPressed: _controller.canUndo
                ? () => _history(_controller.undo)
                : null,
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedUndo03,
              color: _controller.canUndo ? colors.textBase : colors.textLight,
            ),
          ),
          const SizedBox(width: Spacing.md),
          IconButton(
            tooltip: strings.redo,
            onPressed: _controller.canRedo
                ? () => _history(_controller.redo)
                : null,
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedRedo03,
              color: _controller.canRedo ? colors.textBase : colors.textLight,
            ),
          ),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: AnimatedSwitcher(
                duration: Motion.standard,
                child: action(
                  label,
                  colors.primary,
                  _selected == null ? _save : () => _select(null),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _history(VoidCallback edit) {
    if (_swapping) _select(null);
    edit();
  }

  void _select(EnteFile? file, {bool swap = false}) {
    setState(() {
      final same = identical(file, _selected) && swap == _swapping;
      _selected = same ? null : file;
      _swapping = swap && _selected != null;
    });
  }

  Future<void> _pick({int? replace}) async {
    final document = _controller.document;
    final files = await showCollagePhotoPicker(
      context,
      limit: replace == null ? collageMaxPhotos - document.photos.length : 1,
      exclude: [for (final photo in document.photos) photo.file],
    );
    if (!mounted || files.isEmpty) return;
    if (replace == null) {
      _controller.add(files);
    } else {
      _selected = files.single;
      _controller.replace(replace, files.single);
    }
  }

  Future<void> _confirmDiscard() async {
    final strings = context.strings;
    final result = await showChoiceActionSheet(
      context,
      title: strings.discardEditsQuestion,
      body: strings.doYouWantToDiscardTheEditsYouHaveMade,
      firstButtonLabel: strings.yesDiscardChanges,
      secondButtonLabel: strings.no,
      isCritical: true,
    );
    if (mounted && result?.action == ButtonAction.first) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final document = _controller.preview;
    _controller.commitCrop();
    setState(() => _saving = true);
    try {
      await saveCollage(
        context,
        () => exportCollage(document),
        showProgress: true,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
