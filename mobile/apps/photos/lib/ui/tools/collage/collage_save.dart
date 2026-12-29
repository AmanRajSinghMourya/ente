import "dart:typed_data";

import "package:ente_pure_utils/ente_pure_utils.dart";
import "package:ente_strings/ente_strings.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";
import "package:photo_manager/photo_manager.dart";
import "package:photos/module/metadata/local_file.dart";
import "package:photos/services/sync/sync_service.dart";
import "package:photos/ui/common/photo_library_add_permission.dart";
import "package:photos/ui/notification/toast.dart";
import "package:photos/ui/viewer/file/detail_page.dart";
import "package:photos/utils/dialog_util.dart";

Future<void> saveCollage(
  BuildContext context,
  Future<Uint8List?> Function() render, {
  bool showProgress = false,
}) async {
  if (!await ensurePhotoLibraryAddPermission(context) || !context.mounted) {
    return;
  }

  final dialog = showProgress
      ? createProgressDialog(context, context.strings.saving)
      : null;
  try {
    const folder = "ente Collages";
    final AssetEntity asset;
    await dialog?.show();
    try {
      final bytes = await render();
      if (bytes == null) return;
      final name = "ente_collage_${DateTime.now().microsecondsSinceEpoch}.jpeg";
      asset = await PhotoManager.editor
          .saveImage(bytes, filename: name, relativePath: folder)
          .onError(
            (_, _) => PhotoManager.editor.saveImage(bytes, filename: name),
          );
    } finally {
      await dialog?.hide();
    }
    final file = fileFromAsset(folder, asset);
    SyncService.instance.sync().ignore();
    if (!context.mounted) return;
    showShortToast(context, context.strings.collageSaved);
    replacePage(
      context,
      DetailPage(DetailPageConfiguration([file], 0, "collage")),
      result: true,
    );
  } catch (e, s) {
    Logger("Collage").severe("Failed to create collage", e, s);
    if (context.mounted) {
      showShortToast(context, context.strings.somethingWentWrong);
    }
  }
}
