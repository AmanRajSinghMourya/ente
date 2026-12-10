import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:ente_ui/ocr/text_detection.dart";
import "package:ente_ui/ocr/text_reading_order.dart";
import "package:ente_ui/utils/toast_util.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:logging/logging.dart";

final _logger = Logger("DocumentOcr");

Future<void> copyRecognizedText(
  BuildContext context,
  Future<TextDetectionResult> Function() recognize,
) async {
  final l10n = context.strings;
  final progress = showLoadingComponent(
    context,
    l10n.ocrRecognizingText,
    isDismissible: true,
  );
  String? text;
  try {
    final result = await recognize();
    text = fullTextInReadingOrder(result.blocks).trim();
  } catch (error, stackTrace) {
    _logger.warning("Could not recognize text", error.runtimeType, stackTrace);
  }
  if (!progress.isShowing()) return;
  await progress.hide();
  if (!context.mounted || ModalRoute.isCurrentOf(context) == false) return;
  if (text == null) {
    showShortToast(context, l10n.somethingWentWrongPleaseTryAgain);
    return;
  }
  if (text.isEmpty) {
    showShortToast(context, l10n.ocrNoTextDetected);
    return;
  }
  try {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) showShortToast(context, l10n.copiedToClipboard);
  } on PlatformException catch (error, stackTrace) {
    _logger.warning("Could not copy recognized text", error.code, stackTrace);
    if (context.mounted) {
      showShortToast(context, l10n.somethingWentWrongPleaseTryAgain);
    }
  }
}
