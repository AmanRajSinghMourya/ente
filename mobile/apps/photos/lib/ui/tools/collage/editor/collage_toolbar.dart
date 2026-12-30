import "package:ente_components/ente_components.dart";
import "package:ente_components/hugeicons.dart";
import "package:ente_strings/ente_strings.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/ui/tools/collage/collage_common_widgets.dart";
import "package:photos/ui/tools/collage/editor/collage_controller.dart";
import "package:photos/ui/tools/collage/editor/collage_frame_panel.dart";
import "package:photos/ui/tools/collage/editor/collage_layout.dart";
import "package:photos/ui/tools/collage/editor/collage_style_icon.dart";
import "package:photos/ui/tools/editor/image_editor/circular_icon_button.dart";

class CollageToolbar extends StatefulWidget {
  const CollageToolbar({
    required this.controller,
    required this.onClearSelection,
    required this.onAdd,
    super.key,
  });

  final CollageController controller;
  final VoidCallback onClearSelection;
  final VoidCallback? onAdd;

  @override
  State<CollageToolbar> createState() => _CollageToolbarState();
}

enum _Panel { shape, style, layout, frame }

class _CollageToolbarState extends State<CollageToolbar> {
  _Panel _panel = _Panel.shape;
  CollageFramePart _part = CollageFramePart.outer;

  @override
  void didUpdateWidget(CollageToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_panel != _Panel.frame) return;
    final document = widget.controller.document;
    if (!document.style.hasFrame) _panel = _Panel.layout;
    if ((_part == CollageFramePart.inner && !document.hasSpacing) ||
        (_part == CollageFramePart.color &&
            document.style != CollageStyle.none)) {
      _part = CollageFramePart.outer;
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 164,
    child: _panel == _Panel.frame
        ? CollageFramePanel(
            controller: widget.controller,
            part: _part,
            onPart: (part) => setState(() => _part = part),
            onBack: () => setState(() => _panel = _Panel.layout),
          )
        : _controls(),
  );

  Widget _controls() {
    final showLayouts = _panel == _Panel.layout;
    final controller = widget.controller;
    final document = controller.document;
    final layout = document.layout;
    final shape = document.shape;
    final strings = context.strings;
    final colors = context.componentColors;
    final style = document.style;
    final styled = style != CollageStyle.none;
    late final layouts = controller.layouts;
    late final flips = style.flips(document.photos.length, shape);
    late final current = styled
        ? flips.indexOf(document.flip)
        : layouts.indexWhere((choice) => choice.id == layout.id);
    late final count = styled ? flips.length : layouts.length;

    void applyLayout(int index) {
      if (styled) {
        controller.setFlip(flips[index]);
      } else {
        controller.setLayout(layouts[index]);
      }
    }

    Widget layoutChoice(int index) {
      final selected = count == 1 || index == current;
      final adjust = selected && style.hasFrame;
      return _Choice(
        label: "${strings.layout} ${index + 1}",
        selected: selected,
        onTap: adjust ? _openFrame : () => applyLayout(index),
        child: adjust
            ? HugeIcon(
                icon: HugeIcons.strokeRoundedSlidersHorizontal,
                color: colors.iconColor,
              )
            : styled
            ? CollageStyleIcon.layout(
                style,
                document.photos.length,
                shape,
                flips[index],
              )
            : _layoutIcon(layouts[index], colors.iconColor),
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        SizedBox(
          height: 56,
          child: SingleChildScrollView(
            key: PageStorageKey(_panel),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
            child: Row(
              spacing: _panel == _Panel.shape ? Spacing.xxl : 18,
              children: [
                if (showLayouts)
                  for (var i = 0; i < count; i++) layoutChoice(i)
                else if (_panel == _Panel.style)
                  for (final choice in CollageStyle.values)
                    _Choice(
                      label: switch (choice) {
                        CollageStyle.none => strings.collageStyleNone,
                        CollageStyle.torn => strings.collageStyleTorn,
                        CollageStyle.stamps => strings.collageStyleStamps,
                        CollageStyle.magnets => strings.collageStyleMagnets,
                        CollageStyle.grain => strings.collageStyleGrain,
                      },
                      selected: style == choice,
                      onTap: () => _setStyle(choice),
                      child: choice == CollageStyle.none
                          ? _layoutIcon(
                              CollageLayout.initial(4, CollageShape.square),
                              colors.iconColor,
                            )
                          : CollageStyleIcon(choice),
                    )
                else
                  for (final choice in CollageShape.values)
                    _Choice(
                      selected: !layout.isStrip && choice == shape,
                      onTap: () => controller.setShape(choice),
                      size: switch (choice) {
                        CollageShape.square => const Size.square(40),
                        CollageShape.portrait45 => const Size(35, 44),
                        CollageShape.story => const Size(32, 48),
                      },
                      child: Text(
                        choice.label,
                        textScaler: TextScaler.noScaling,
                        style: TextStyles.mini.copyWith(
                          fontSize: 11,
                          color: colors.textBase,
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                CircularIconButton(
                  width: 84,
                  label: layout.isStrip
                      ? _stripLabel(document.ratio)
                      : shape.label,
                  isSelected: _panel == _Panel.shape,
                  onTap: () {
                    setState(() => _panel = _Panel.shape);
                    HapticFeedback.selectionClick();
                    const shapes = CollageShape.values;
                    controller.setShape(
                      layout.isStrip
                          ? shape
                          : shapes[(shape.index + 1) % shapes.length],
                    );
                  },
                  child: SizedBox.square(
                    dimension: IconSizes.medium,
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: document.ratio,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: colors.iconColor,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                CircularIconButton(
                  width: 84,
                  label: strings.collageStyle,
                  hugeIcon: HugeIcons.strokeRoundedPaintBoard,
                  isSelected: _panel == _Panel.style,
                  onTap: () {
                    setState(() => _panel = _Panel.style);
                    HapticFeedback.selectionClick();
                    const styles = CollageStyle.values;
                    _setStyle(styles[(style.index + 1) % styles.length]);
                  },
                ),
                CircularIconButton(
                  width: 84,
                  label: strings.layout,
                  hugeIcon: HugeIcons.strokeRoundedLayout04,
                  isSelected: showLayouts,
                  onTap: () {
                    setState(() => _panel = _Panel.layout);
                    HapticFeedback.selectionClick();
                    if (count > 1) applyLayout((current + 1) % count);
                  },
                ),
                IgnorePointer(
                  ignoring: widget.onAdd == null,
                  child: Opacity(
                    opacity: widget.onAdd == null ? 0.4 : 1,
                    child: CircularIconButton(
                      width: 84,
                      label: strings.add,
                      hugeIcon: HugeIcons.strokeRoundedImageAdd02,
                      onTap: () => widget.onAdd?.call(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _setStyle(CollageStyle style) {
    if (widget.controller.document.style == style) return;
    widget.onClearSelection();
    widget.controller.setStyle(style);
  }

  void _openFrame() {
    widget.onClearSelection();
    setState(() => _panel = _Panel.frame);
  }

  Widget _layoutIcon(CollageLayout layout, Color color) {
    final size = applyBoxFit(
      BoxFit.contain,
      Size(layout.ratio(CollageShape.square), 1),
      const Size.square(34),
    ).destination;
    final tile = DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(1),
      ),
    );
    return SizedBox.fromSize(
      size: size,
      child: Stack(
        children: [
          for (final cell in layout.cells)
            Positioned.fromRect(
              rect: Rect.fromLTRB(
                cell.left * size.width,
                cell.top * size.height,
                cell.right * size.width,
                cell.bottom * size.height,
              ).deflate(1),
              child: tile,
            ),
        ],
      ),
    );
  }

  String _stripLabel(double ratio) {
    final long = (ratio >= 1 ? ratio : 1 / ratio)
        .toStringAsFixed(1)
        .replaceFirst(RegExp(r"\.0$"), "");
    return ratio >= 1 ? "$long:1" : "1:$long";
  }
}

class _Choice extends StatefulWidget {
  const _Choice({
    this.label,
    required this.selected,
    required this.onTap,
    required this.child,
    this.size = const Size.square(44),
  });

  final String? label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final Size size;

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  @override
  void didUpdateWidget(_Choice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Scrollable.ensureVisible(
            context,
            duration: Motion.standard,
            alignment: 0.5,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Semantics(
      button: true,
      label: widget.label,
      selected: widget.selected,
      child: AnimatedContainer(
        duration: Motion.standard,
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(
            color: widget.selected ? colors.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: CollageLayoutIconButton(
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap();
          },
          child: Container(
            width: widget.size.width,
            height: widget.size.height,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              color: Theme.of(context).brightness == Brightness.dark
                  ? colors.fillDarkest
                  : colors.fillLight,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class CollagePhotoTools extends StatelessWidget {
  const CollagePhotoTools({
    required this.onReplace,
    required this.onRotate,
    required this.onRemove,
    super.key,
  });

  static const size = Size(148, 44);
  final VoidCallback onReplace;
  final VoidCallback onRotate;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final strings = context.strings;
    Widget tool(String label, List<List<dynamic>> icon, VoidCallback? action) =>
        IconButton(
          tooltip: label,
          onPressed: action,
          icon: HugeIcon(
            icon: icon,
            size: 20,
            color: action == null ? colors.textLight : colors.iconColor,
          ),
        );
    return Material(
      color: colors.fillDarkest,
      elevation: 4,
      shape: const StadiumBorder(),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          tool(
            strings.collageReplace,
            HugeIcons.strokeRoundedArrowLeftRight,
            onReplace,
          ),
          tool(strings.rotate, HugeIcons.strokeRoundedRotate01, onRotate),
          tool(strings.remove, HugeIcons.strokeRoundedDelete02, onRemove),
        ],
      ),
    );
  }
}
