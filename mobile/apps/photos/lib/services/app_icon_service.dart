import "dart:async";
import "dart:io";

import "package:flutter/widgets.dart";
import "package:launcher_icon_switcher/launcher_icon_switcher.dart";
import "package:logging/logging.dart";
import "package:photos/models/app_icon.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:synchronized/synchronized.dart";

class AppIconService extends ChangeNotifier {
  static const _preferredIcon = "ls.preferred_app_icon";

  final List<String> _icons;
  final String _defaultIconId;
  final SharedPreferencesAsync _prefs;
  final _logger = Logger("AppIconService");
  final ChristmasIconPeriod? Function() activePeriod;
  final _switcher = LauncherIconSwitcher();
  final _lock = Lock();
  String? currentIcon;

  AppIconService(
    this._icons,
    this._defaultIconId,
    this._prefs,
    this.activePeriod,
  );

  void start() {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return;
    }
    void refreshIcon() => unawaited(refresh());
    AppLifecycleListener(onResume: refreshIcon);
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      refreshIcon();
    }
  }

  Future<void> refresh({String? selection}) async {
    try {
      await _lock.synchronized(() async {
        await _switcher.initialize(_icons, _defaultIconId);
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
      final dismissedKey = "ls.christmas_icon_2026_dismissed_${period.name}";
      if (selection != null) {
        await _prefs.setBool(dismissedKey, selection != christmasAppIconId);
      }
      if (await _prefs.getBool(dismissedKey) != true) {
        if (current != christmasAppIconId) {
          await _prefs.setString(_preferredIcon, current);
        }
        return christmasAppIconId;
      }
    }
    if (selection != null && selection != christmasAppIconId) {
      await _prefs.setString(_preferredIcon, selection);
      return selection;
    }
    if (current == christmasAppIconId) {
      return await _prefs.getString(_preferredIcon) ?? _defaultIconId;
    }
    return current;
  }
}
