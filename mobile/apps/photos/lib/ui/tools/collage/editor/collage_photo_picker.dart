import "dart:math" as math;

import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/models/file/dummy_file.dart";
import "package:photos/models/file/file.dart";
import "package:photos/models/file/file_type.dart";
import "package:photos/models/file_load_result.dart";
import "package:photos/models/selected_files.dart";
import "package:photos/services/filter/dedupe_by_upload_id.dart";
import "package:photos/services/search_service.dart";
import "package:photos/theme/colors.dart";
import "package:photos/ui/components/base_bottom_sheet.dart";
import "package:photos/ui/notification/toast.dart";
import "package:photos/ui/viewer/gallery/gallery.dart";
import "package:photos/ui/viewer/gallery/state/gallery_files_inherited_widget.dart";

Future<List<EnteFile>> showCollagePhotoPicker(
  BuildContext context, {
  required int limit,
  required List<EnteFile> exclude,
}) async {
  if (limit <= 0) return const [];
  final picked = await showBottomSheetComponent<List<EnteFile>>(
    context: context,
    barrierColor: backdropFaintDark,
    enableDrag: limit == 1,
    builder: (context) => _CollagePhotoPicker(limit: limit, exclude: exclude),
  );
  return picked ?? const [];
}

class _CollagePhotoPicker extends StatefulWidget {
  const _CollagePhotoPicker({required this.limit, required this.exclude});

  final int limit;
  final List<EnteFile> exclude;

  @override
  State<_CollagePhotoPicker> createState() => _CollagePhotoPickerState();
}

class _CollagePhotoPickerState extends State<_CollagePhotoPicker> {
  late final _selectedFiles = CollagePickedPhotos(
    widget.limit,
    onFull: () => showShortToast(
      context,
      context.strings.ritualPhotoLimit(maxPhotos: widget.limit),
    ),
  );

  @override
  void dispose() {
    _selectedFiles.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final single = widget.limit == 1;
    final height = MediaQuery.sizeOf(context).height;
    const inset = EdgeInsets.symmetric(horizontal: Spacing.xl);
    return SizedBox(
      height: math.min(height * 0.78, height - 80),
      child: BottomSheetComponent(
        padding: const EdgeInsets.symmetric(vertical: Spacing.xl),
        header: Padding(
          padding: inset,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  single ? strings.photos : strings.addPhotos,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyles.h2.copyWith(
                    color: context.componentColors.textBase,
                  ),
                ),
              ),
              const BottomSheetCloseButton(),
            ],
          ),
        ),
        content: Expanded(
          child: GalleryFilesState(
            child: Listener(
              onPointerDown: (_) => _selectedFiles.startTouch(),
              child: Gallery(
                asyncLoader: (start, end, {limit, asc}) async {
                  final files = await SearchService.instance
                      .getAllFilesForContactPhotoPicker();
                  return FileLoadResult(
                    collagePickerFiles(files, widget.exclude),
                    false,
                  );
                },
                tagPrefix: "pick_collage_photo_gallery",
                selectedFiles: _selectedFiles,
                limitSelectionToOne: single,
                inSelectionMode: !single,
                showSelectAll: false,
                disablePinnedGroupHeader: true,
                disableVerticalPaddingForScrollbar: true,
              ),
            ),
          ),
        ),
        actions: [
          Padding(
            padding: inset,
            child: ListenableBuilder(
              listenable: _selectedFiles,
              builder: (context, _) {
                final files = _selectedFiles.files;
                final add = files.isEmpty
                    ? strings.add
                    : "${strings.add} (${files.length})";
                return ButtonComponent(
                  label: single ? strings.useSelectedPhoto : add,
                  isDisabled: files.isEmpty,
                  shouldSurfaceExecutionStates: false,
                  onTap: () => Navigator.pop(context, files.toList()),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

List<EnteFile> collagePickerFiles(
  List<EnteFile> files,
  List<EnteFile> exclude,
) {
  final uploads = {for (final file in exclude) ?file.uploadedFileID};
  final local = {for (final file in exclude) ?file.localID};
  return [
    for (final file in files)
      if ((file.fileType == FileType.image ||
              file.fileType == FileType.livePhoto) &&
          !uploads.contains(file.uploadedFileID) &&
          !local.contains(file.localID) &&
          !exclude.contains(file))
        file,
  ];
}

class CollagePickedPhotos extends SelectedFiles {
  CollagePickedPhotos(this.limit, {required this.onFull})
    : super(dedupeByUploadID: true);

  final int limit;
  final VoidCallback onFull;
  final _range = <EnteFile>{};
  Set<EnteFile> _before = {};
  bool? _selecting;
  bool _limitShown = false;

  void startTouch() {
    _before = files.toSet();
    _range.clear();
    _selecting = null;
    _limitShown = false;
  }

  @override
  void toggleSelection(EnteFile fileToToggle) {
    if (fileToToggle is DummyFile) return;
    if (files.length >= limit && !isFileSelected(fileToToggle)) {
      onFull();
      return;
    }
    super.toggleSelection(fileToToggle);
  }

  @override
  void selectAll(Set<EnteFile> additions) => _swipe(additions, select: true);

  @override
  void unSelectAll(Set<EnteFile> removals, {bool skipNotify = false}) =>
      _swipe(removals, select: false);

  void _swipe(Set<EnteFile> changed, {required bool select}) {
    final selecting = _selecting ??= select;
    if (selecting == select) {
      _range.addAll(changed);
    } else {
      _range.removeAll(changed);
    }
    if (!selecting) {
      replaceSelection(_before.difference(_range));
      return;
    }

    final uploads = DedupeUploadIDFilter();
    final picks = <EnteFile>{};
    for (final file in _before.followedBy(_range)) {
      if (file is DummyFile || !uploads.filter(file)) continue;
      picks.add(file);
      if (picks.length > limit) {
        if (!_limitShown) onFull();
        _limitShown = true;
        picks.remove(file);
        break;
      }
    }
    replaceSelection(picks);
  }
}
