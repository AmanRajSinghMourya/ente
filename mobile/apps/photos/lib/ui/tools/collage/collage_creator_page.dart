import "package:flutter_image_compress/flutter_image_compress.dart";
import "package:material_ui/material_ui.dart";
import 'package:photos/models/file/file.dart';
import "package:photos/ui/tools/collage/collage_app_bar.dart";
import "package:photos/ui/tools/collage/collage_save.dart";
import "package:photos/ui/tools/collage/collage_test_grid.dart";
import "package:photos/ui/tools/collage/collage_with_five_items.dart";
import "package:photos/ui/tools/collage/collage_with_four_items.dart";
import "package:photos/ui/tools/collage/collage_with_six_items.dart";
import "package:photos/ui/tools/collage/collage_with_three_items.dart";
import "package:photos/ui/tools/collage/collage_with_two_items.dart";
import "package:widgets_to_image/widgets_to_image.dart";

class CollageCreatorPage extends StatefulWidget {
  static const int _collageItemsMin = 2;
  static const int _collageItemsMax = 6;
  static bool isValidCount(int count) {
    return count >= _collageItemsMin && count <= _collageItemsMax;
  }

  final List<EnteFile> files;

  const CollageCreatorPage(this.files, {super.key});

  @override
  State<CollageCreatorPage> createState() => _CollageCreatorPageState();
}

class _CollageCreatorPageState extends State<CollageCreatorPage> {
  WidgetsToImageController? _controller;
  bool _isSaving = false;
  VoidCallback? _clearSwapSelection;

  void _onControllerReady(WidgetsToImageController controller) {
    setState(() {
      _controller = controller;
    });
  }

  Future<void> _saveCollage() async {
    final controller = _controller;
    if (controller == null || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      await saveCollage(context, () async {
        _clearSwapSelection?.call();
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return null;
        final bytes = await controller.capture();
        if (bytes == null) throw StateError("Could not capture collage");
        return FlutterImageCompress.compressWithList(bytes, quality: 80);
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CollageAppBar(
        onSave: _saveCollage,
        isSaveEnabled: _controller != null && !_isSaving,
      ),
      body: _getBody(context),
    );
  }

  Widget _getBody(BuildContext context) {
    final count = widget.files.length;
    Widget collage;
    switch (count) {
      case 2:
        collage = CollageWithTwoItems(
          widget.files[0],
          widget.files[1],
          onControllerReady: _onControllerReady,
          onSelectionClearSetter: (fn) => _clearSwapSelection = fn,
        );
        break;
      case 3:
        collage = CollageWithThreeItems(
          widget.files[0],
          widget.files[1],
          widget.files[2],
          onControllerReady: _onControllerReady,
          onSelectionClearSetter: (fn) => _clearSwapSelection = fn,
        );
        break;
      case 4:
        collage = CollageWithFourItems(
          widget.files[0],
          widget.files[1],
          widget.files[2],
          widget.files[3],
          onControllerReady: _onControllerReady,
          onSelectionClearSetter: (fn) => _clearSwapSelection = fn,
        );
        break;
      case 5:
        collage = CollageWithFiveItems(
          widget.files[0],
          widget.files[1],
          widget.files[2],
          widget.files[3],
          widget.files[4],
          onControllerReady: _onControllerReady,
          onSelectionClearSetter: (fn) => _clearSwapSelection = fn,
        );
        break;
      case 6:
        collage = CollageWithSixItems(
          widget.files[0],
          widget.files[1],
          widget.files[2],
          widget.files[3],
          widget.files[4],
          widget.files[5],
          onControllerReady: _onControllerReady,
          onSelectionClearSetter: (fn) => _clearSwapSelection = fn,
        );
        break;
      default:
        collage = const TestGrid();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: collage,
    );
  }
}
