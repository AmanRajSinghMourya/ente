import "package:ente_strings/ente_strings.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/theme/ente_theme.dart";

class CollageLayoutHeading extends StatelessWidget {
  const CollageLayoutHeading({super.key});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 20, 0, 4),
        child: Text(
          context.strings.collageLayout,
          style: TextStyle(color: getEnteColorScheme(context).textBase),
        ),
      ),
    );
  }
}

class CollageLayoutIconButton extends StatelessWidget {
  const CollageLayoutIconButton({
    super.key,
    required this.child,
    required this.onTap,
  });

  final Widget child;
  final void Function() onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(4), child: child),
    );
  }
}

class CollageSwapBadge extends StatelessWidget {
  const CollageSwapBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = getEnteColorScheme(context);
    return IgnorePointer(
      child: Align(
        alignment: Alignment.topRight,
        child: Container(
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: colorScheme.backgroundElevated,
            borderRadius: const BorderRadius.all(Radius.circular(8)),
          ),
          child: Icon(
            Icons.swap_horiz,
            size: 16,
            color: colorScheme.primary500,
          ),
        ),
      ),
    );
  }
}
