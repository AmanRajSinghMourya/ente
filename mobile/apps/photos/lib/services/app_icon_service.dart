import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";
import "package:launcher_icon_switcher/launcher_icon_switcher.dart";
import "package:logging/logging.dart";
import "package:photos/models/app_icon.dart";
import "package:photos/service_locator.dart";
import "package:photos/settings/local_settings.dart";
import "package:synchronized/synchronized.dart";

class AppIconService extends ChangeNotifier {
  static final instance = AppIconService(
    localSettings,
    () => ChristmasIconPeriod.active(
      DateTime.now(),
      internalUser: flagService.internalUser,
    ),
  );

  final LocalSettings _settings;
  final ChristmasIconPeriod? Function() activePeriod;
  final _logger = Logger("AppIconService");
  final _switcher = LauncherIconSwitcher();
  final _lock = Lock();
  AppLifecycleListener? _listener;
  String? currentIcon;

  AppIconService(this._settings, this.activePeriod);

  void start() {
    if (_listener != null ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    void refreshIcon() => unawaited(refresh());
    _listener = AppLifecycleListener(onResume: refreshIcon);
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      refreshIcon();
    }
  }

  @override
  void dispose() {
    _listener?.dispose();
    super.dispose();
  }

  Future<void> refresh({String? selection}) async {
    try {
      await _lock.synchronized(() async {
        await _switcher.initialize(
          AppIcon.values.map((icon) => icon.id).toList(),
          AppIcon.iconGreen.id,
        );
        final current = await _switcher.getCurrentIcon();
        currentIcon = current;
        final desired = await _desiredIcon(current, selection);
        if (current != desired) {
          await _switcher.setIcon(
            desired,
            shouldKeepAlive: selection == desired,
          );
        }
        currentIcon = desired;
      });
    } catch (error, stackTrace) {
      _logger.warning("Could not update app icon", error, stackTrace);
    } finally {
      notifyListeners();
    }
  }

  Future<String> _desiredIcon(String current, String? selection) async {
    final period = activePeriod();
    if (period != null) {
      if (selection != null) {
        await _settings.setDismissedAppIconPeriod(
          selection == AppIcon.iconChristmas.id ? null : period,
        );
      }
      if (!_settings.isAppIconDismissed(period)) {
        if (current != AppIcon.iconChristmas.id) {
          await _settings.setPreferredAppIcon(current);
        }
        return AppIcon.iconChristmas.id;
      }
    }
    if (selection != null && selection != AppIcon.iconChristmas.id) {
      await _settings.setPreferredAppIcon(selection);
      return selection;
    }
    if (current == AppIcon.iconChristmas.id) {
      return _settings.preferredAppIcon ?? AppIcon.iconGreen.id;
    }
    return current;
  }
}
