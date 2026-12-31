import "dart:math" as math;
import "dart:ui" as ui;

import "package:ente_components/ente_components.dart";
import "package:flutter/widgets.dart";
import "package:logging/logging.dart";
import "package:photos/models/file/dummy_file.dart";
import "package:photos/ui/tools/collage/editor/collage_export.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";
import "package:photos/ui/tools/collage/editor/collage_painter.dart";
import "package:rive/rive.dart" as rive;

class CollageStyleIcon extends StatefulWidget {
  const CollageStyleIcon(this.file, this.style, {super.key});

  final rive.File file;
  final CollageStyle style;

  @override
  State<CollageStyleIcon> createState() => _CollageStyleIconState();
}

class _CollageStyleIconState extends State<CollageStyleIcon> {
  ui.Image? _preview;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    const colors = [
      Color(0xFF8F8F8F),
      Color(0xFFA9A9A9),
      Color(0xFF7D7D7D),
      Color(0xFF9C9C9C),
    ];
    final style = widget.style;
    final geometry = style.geometry(colors.length, const Size.square(132), 0);
    try {
      final preview = await renderCollageBoard(widget.file, style, geometry, (
        i,
        size,
      ) async {
        final tile = await rasterizeCollage(size, (canvas) {
          canvas.drawColor(colors[i], BlendMode.src);
        });
        return (DummyFile(groupID: "collage", index: i), tile);
      });
      if (!mounted) {
        preview.dispose();
        return;
      }
      setState(() => _preview = preview);
    } catch (error, stack) {
      Logger(
        "CollageStyleIcon",
      ).warning("Could not render ${style.name}", error, stack);
    }
  }

  @override
  void dispose() {
    _preview?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: SizedBox.expand(
        child: _preview == null
            ? ColoredBox(color: widget.style.frame.color)
            : RawImage(image: _preview, fit: BoxFit.cover),
      ),
    );
  }
}

class CollageLayoutIcon extends StatelessWidget {
  const CollageLayoutIcon(
    this.style,
    this.count,
    this.shape,
    this.flip, {
    super.key,
  });

  final CollageStyle style;
  final int count;
  final CollageShape shape;
  final int flip;

  @override
  Widget build(BuildContext context) {
    final size = Size(30 * shape.ratio, 30);
    final geometry = style.geometry(count, size, flip);
    final color = context.componentColors.iconColor;
    return SizedBox.fromSize(
      size: size,
      child: Stack(
        children: [
          for (final cell in geometry.cells)
            Positioned.fromRect(
              rect: cell.isPage ? cell.rect : cell.rect.deflate(0.5),
              child: Transform.rotate(
                angle: cell.angle * math.pi / 180,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: cell.isPage ? color.withValues(alpha: 0.38) : color,
                    borderRadius: cell.corners,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
