import "dart:math" as math;

import "package:ente_components/ente_components.dart";
import "package:ente_components/hugeicons.dart";
import "package:ente_strings/ente_strings.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/ui/tools/collage/editor/collage_colors.dart";
import "package:photos/ui/tools/collage/editor/collage_controller.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";
import "package:photos/ui/tools/editor/image_editor/circular_icon_button.dart";

enum CollageFramePart { outer, inner, corners, color }

class CollageFramePanel extends StatelessWidget {
  const CollageFramePanel({
    required this.controller,
    required this.part,
    required this.onPart,
    required this.onBack,
    super.key,
  });

  final CollageController controller;
  final CollageFramePart part;
  final ValueChanged<CollageFramePart> onPart;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final frame = controller.frame;
    final document = controller.document;
    final tools = [
      (
        CollageFramePart.outer,
        strings.collageFrameOuter,
        HugeIcons.strokeRoundedSquareSquare,
      ),
      if (document.hasSpacing)
        (
          CollageFramePart.inner,
          strings.collageFrameInner,
          HugeIcons.strokeRoundedBorderInner,
        ),
      (
        CollageFramePart.corners,
        strings.collageFrameCorners,
        HugeIcons.strokeRoundedSquareRoundCorner,
      ),
      if (document.style == CollageStyle.none)
        (CollageFramePart.color, strings.color, null),
    ];
    return Column(
      children: [
        SizedBox(
          height: 60,
          child: switch (part) {
            CollageFramePart.outer => _slider(
              context,
              frame.outer,
              (v) => frame.copyWith(outer: v),
            ),
            CollageFramePart.inner => _slider(
              context,
              frame.inner,
              (v) => frame.copyWith(inner: v),
            ),
            CollageFramePart.corners => _slider(
              context,
              frame.corners,
              (v) => frame.copyWith(corners: v),
            ),
            CollageFramePart.color => _swatches(),
          },
        ),
        const SizedBox(height: Spacing.md),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                CircularIconButton(
                  width: 72,
                  label: strings.back,
                  hugeIcon: HugeIcons.strokeRoundedArrowLeft01,
                  onTap: () {
                    controller.commitFrame();
                    onBack();
                  },
                ),
                for (final (tool, label, icon) in tools)
                  CircularIconButton(
                    width: 72,
                    label: label,
                    hugeIcon: icon,
                    isSelected: tool == part,
                    onTap: () {
                      if (tool == part) return;
                      controller.commitFrame();
                      onPart(tool);
                    },
                    child: icon == null
                        ? _dot(context, frame.color, IconSizes.medium)
                        : null,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _slider(
    BuildContext context,
    int value,
    CollageFrame Function(int) update,
  ) {
    final colors = context.componentColors;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 10, end: Spacing.xxl),
      child: Row(
        children: [
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 24,
                activeTrackColor: colors.primary,
                inactiveTrackColor: colors.fillLight,
                overlayShape: SliderComponentShape.noOverlay,
                thumbColor: colors.specialWhite,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 14),
              ),
              child: Slider(
                key: ValueKey(part),
                max: 100,
                value: value.toDouble(),
                onChangeStart: (_) => controller.startFrameEdit(),
                onChanged: (v) => controller.previewFrame(update(v.round())),
                onChangeEnd: (_) => controller.commitFrame(),
              ),
            ),
          ),
          SizedBox(
            width: 30,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                "$value",
                style: TextStyles.body.copyWith(
                  color: colors.textLight,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _swatches() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(
          34.0,
          (constraints.maxWidth - 34) / collagePalette.length,
        );
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 17),
          child: Row(
            children: [
              for (final (i, color) in collagePalette.indexed)
                SizedBox(width: width, child: _swatch(context, color, i)),
            ],
          ),
        );
      },
    );
  }

  Widget _swatch(BuildContext context, Color color, int index) {
    final frame = controller.frame;
    final selected = frame.color == color;
    return Semantics(
      label: "${context.strings.color} ${index + 1}",
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => controller.commitFrame(frame.copyWith(color: color)),
        child: Center(
          child: AnimatedContainer(
            duration: Motion.standard,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected
                    ? context.componentColors.fillBase
                    : Colors.transparent,
                width: 2,
              ),
            ),
            child: _dot(context, color, 26),
          ),
        ),
      ),
    );
  }

  Widget _dot(BuildContext context, Color color, double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      border: Border.all(color: context.componentColors.strokeFaint),
    ),
  );
}
