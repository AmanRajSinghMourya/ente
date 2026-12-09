import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";
import "package:launcher_icon_switcher/launcher_icon_switcher.dart";
import 'package:logging/logging.dart';
import 'package:media_extension/media_extension_action_types.dart';
import "package:photos/db/ml/db.dart";
import "package:photos/service_locator.dart";
import "package:shared_preferences/shared_preferences.dart";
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

class AppLifecycleService {
  static const String keyLastAppOpenTime = "last_app_open_time";

  final appIcon = ValueNotifier<({String id, bool showChristmas})?>(null);
  final _iconSwitcher = LauncherIconSwitcher();
  final _iconLock = Lock();
  AppLifecycleListener? _iconListener;

  final _logger = Logger("AppLifecycleService");

  bool isForeground = false;
  DateTime foregroundedAt = DateTime.now();
  MediaExtentionAction mediaExtensionAction = MediaExtentionAction(
    action: IntentAction.main,
  );
  late SharedPreferences _preferences;

  static final AppLifecycleService instance =
      AppLifecycleService._privateConstructor();

  AppLifecycleService._privateConstructor();

  void init(SharedPreferences preferences) {
    _preferences = preferences;
  }

  void startAppIconUpdates() {
    if (_iconListener != null ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    void refresh() => unawaited(updateAppIcon(DateTime.now()));
    _iconListener = AppLifecycleListener(onResume: refresh);
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      refresh();
    }
  }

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
        appIcon.value = (id: current, showChristmas: period != null);
        final christmas = AppIcon.iconChristmas.id;
        final regular = current == christmas
            ? localSettings.preferredAppIcon ?? AppIcon.iconGreen.id
            : current;
        final String desired;
        if (selection != null && selection != AppIcon.iconChristmas) {
          desired = selection.id;
          await localSettings.saveAppIcon(desired, dismissedPeriod: period);
        } else if (period != null &&
            (selection == AppIcon.iconChristmas ||
                localSettings.dismissedAppIconPeriod != period)) {
          desired = christmas;
          if (current != christmas || selection != null) {
            await localSettings.saveAppIcon(regular);
          }
        } else {
          desired = regular;
        }
        if (desired != current) {
          await _iconSwitcher.setIcon(
            desired,
            shouldKeepAlive: selection?.id == desired,
          );
          appIcon.value = (id: desired, showChristmas: period != null);
        }
      });
    } catch (error, stack) {
      _logger.warning("Could not update app icon", error, stack);
    }
  }

  void setMediaExtensionAction(MediaExtentionAction mediaExtensionAction) {
    _logger.info("App invoked via ${mediaExtensionAction.action}");
    this.mediaExtensionAction = mediaExtensionAction;
  }

  void onAppInForeground(String reason) {
    _logger.info("App in foreground via $reason");
    isForeground = true;
    foregroundedAt = DateTime.now();
  }

  void onAppInBackground(String reason) {
    _logger.info("App in background $reason");
    if (isForeground) {
      _preferences.setInt(
        keyLastAppOpenTime,
        DateTime.now().microsecondsSinceEpoch,
      );
    } else {
      _logger.info("App already in background, skipping open time update");
    }
    isForeground = false;
    unawaited(MLDataDB.releaseVectorIndexes());
  }

  int getLastAppOpenTime() {
    return _preferences.getInt(keyLastAppOpenTime) ?? 0;
  }
}
