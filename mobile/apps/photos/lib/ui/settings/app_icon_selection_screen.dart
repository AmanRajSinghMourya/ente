import "dart:async";

import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:ente_ui/components/loading_widget.dart";
import "package:figma_squircle/figma_squircle.dart";
import "package:flutter/material.dart";
import "package:launcher_icon_switcher/launcher_icon_switcher.dart";
import "package:logging/logging.dart";
import "package:photos/service_locator.dart";
import "package:photos/theme/ente_theme.dart";
import "package:synchronized/synchronized.dart";

enum AppIcon {
  iconChristmas(
    "Christmas",
    "IconChristmas",
    "assets/launcher_icon/icon-christmas.png",
  ),
  iconGreen("Default", "IconGreen", "assets/launcher_icon/icon-green.png"),
  iconLight("Light", "IconLight", "assets/launcher_icon/icon-light.png"),
  iconDark("Dark", "IconDark", "assets/launcher_icon/icon-dark.png"),
  iconOG("OG", "IconOG", "assets/launcher_icon/icon-og.png"),
  iconDuckyHuggingE(
    "Ducky",
    "IconDuckyHuggingE",
    "assets/launcher_icon/icon-ducky-hugging-e.png",
  );

  final String name;
  final String id;
  final String path;
  const AppIcon(this.name, this.id, this.path);
}

final _appIcon = ValueNotifier<({String id, bool showChristmas})?>(null);
final _iconSwitcher = LauncherIconSwitcher();
final _iconLock = Lock();

Future<void> updateAppIcon(DateTime date, {AppIcon? selection}) async {
  try {
    await _iconLock.synchronized(() async {
      var period = switch ((date.year, date.month, date.day)) {
        (2026, 12, 11 || 12) => "preview",
        (2026, 12, >= 25 && <= 27) => "holiday",
        _ => null,
      };
      if (period != null) {
        if (!flagService.hasSyncedAccountFlags()) {
          await flagService.tryRefreshFlags();
        }
        if (!flagService.internalUser) {
          period = null;
        }
      }
      await _iconSwitcher.initialize(
        AppIcon.values.map((icon) => icon.id).toList(),
        AppIcon.iconGreen.id,
      );
      final current = await _iconSwitcher.getCurrentIcon();
      _appIcon.value = (id: current, showChristmas: period != null);
      final christmas = AppIcon.iconChristmas.id;
      final firstVisit =
          period != null && !localSettings.hasAppliedChristmasIcon(period);
      var desired = current;
      if (selection != null &&
          (selection != AppIcon.iconChristmas || period != null)) {
        if (firstVisit) {
          await localSettings.markChristmasIconApplied(period);
        }
        desired = selection.id;
      } else if (firstVisit) {
        desired = christmas;
      } else if (period == null && current == christmas) {
        desired = localSettings.preferredAppIcon ?? AppIcon.iconGreen.id;
      }
      if (desired != current) {
        if (desired == christmas) {
          await localSettings.rememberAppIcon(current);
        }
        await _iconSwitcher.setIcon(
          desired,
          shouldKeepAlive: selection?.id == desired,
        );
        _appIcon.value = (id: desired, showChristmas: period != null);
      }
      if (firstVisit && selection == null) {
        await localSettings.markChristmasIconApplied(period);
      }
    });
  } catch (error, stack) {
    Logger("AppIcon").warning("Could not update app icon", error, stack);
  }
}

class AppIconSelectionScreen extends StatefulWidget {
  const AppIconSelectionScreen({super.key});

  @override
  State<AppIconSelectionScreen> createState() => _AppIconSelectionScreenState();
}

class _AppIconSelectionScreenState extends State<AppIconSelectionScreen> {
  @override
  void initState() {
    super.initState();
    _appIcon.addListener(_iconChanged);
    unawaited(updateAppIcon(DateTime.now()));
  }

  @override
  void dispose() {
    _appIcon.removeListener(_iconChanged);
    super.dispose();
  }

  void _iconChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final currentIcon = _appIcon.value;
    return SettingsPageScaffold(
      title: context.strings.appIcon,
      children: currentIcon == null
          ? [
              SizedBox(
                height: MediaQuery.sizeOf(context).height / 2,
                child: EnteLoadingWidget(
                  color: context.componentColors.strokeDark,
                ),
              ),
            ]
          : [
              for (final icon in AppIcon.values)
                if (icon != AppIcon.iconChristmas || currentIcon.showChristmas)
                  _AppIconTile(
                    icon,
                    icon.id == currentIcon.id,
                    () => unawaited(
                      updateAppIcon(DateTime.now(), selection: icon),
                    ),
                  ),
            ],
    );
  }
}

class _AppIconTile extends StatelessWidget {
  final AppIcon appIcon;
  final bool isSelected;
  final Function() onSelect;
  const _AppIconTile(this.appIcon, this.isSelected, this.onSelect);

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: GestureDetector(
        onTap: () {
          onSelect();
        },
        child: Container(
          decoration: BoxDecoration(
            color: colors.fillLight,
            borderRadius: const BorderRadius.all(Radius.circular(Radii.sm)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              RadioGroup<bool>(
                groupValue: true,
                onChanged: (_) {
                  onSelect();
                },
                child: Radio<bool>(
                  value: isSelected,
                  fillColor: WidgetStateProperty.resolveWith<Color>((states) {
                    if (isSelected) {
                      return getEnteColorScheme(context).primary700;
                    } else {
                      return getEnteColorScheme(context).fillMuted;
                    }
                  }),
                  visualDensity: VisualDensity.compact,
                  splashRadius: 0,
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    ClipSmoothRect(
                      radius: SmoothBorderRadius(
                        cornerRadius: 12,
                        cornerSmoothing: 1,
                      ),
                      child: Image(
                        width: 60,
                        height: 60,
                        image: AssetImage(appIcon.path),
                      ),
                    ),
                    const SizedBox(width: 12),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      switchInCurve: Curves.easeOutQuart,
                      switchOutCurve: Curves.easeInQuart,
                      child: Text(
                        key: ValueKey(isSelected),
                        appIcon.name,
                        style: isSelected
                            ? TextStyles.bodyBold.copyWith(
                                color: colors.textBase,
                              )
                            : TextStyles.body.copyWith(color: colors.textLight),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
