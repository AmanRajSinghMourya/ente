import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:photos/models/app_icon.dart";
import "package:photos/services/app_icon_service.dart";
import "package:photos/settings/local_settings.dart";
import "package:shared_preferences/shared_preferences.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("preview and holiday use inclusive local dates for internal users", () {
    for (final (time, period) in [
      (DateTime(2026, 12, 10, 23, 59, 59), null),
      (DateTime(2026, 12, 11), ChristmasIconPeriod.preview),
      (DateTime(2026, 12, 12, 23, 59, 59), ChristmasIconPeriod.preview),
      (DateTime(2026, 12, 13), null),
      (DateTime(2026, 12, 24, 23, 59, 59), null),
      (DateTime(2026, 12, 25), ChristmasIconPeriod.holiday),
      (DateTime(2026, 12, 27, 23, 59, 59), ChristmasIconPeriod.holiday),
      (DateTime(2026, 12, 28), null),
      (DateTime(2027, 12, 25), null),
    ]) {
      expect(
        ChristmasIconPeriod.active(time.toUtc(), internalUser: true),
        period,
      );
      expect(ChristmasIconPeriod.active(time, internalUser: false), isNull);
    }
  });

  late String launcherIcon;
  late SharedPreferences prefs;
  ChristmasIconPeriod? period;
  AppIconService service() =>
      AppIconService(LocalSettings(prefs), () => period);
  Future<void> launch({String? selection}) =>
      service().refresh(selection: selection);
  const channel = MethodChannel("launcher_icon_switcher");

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    launcherIcon = "IconDuckyHuggingE";
    period = ChristmasIconPeriod.preview;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == "getCurrentIcon") {
            return launcherIcon;
          }
          if (call.method == "setIcon") {
            launcherIcon = call.arguments["icon"] as String;
          }
          return null;
        });
  });

  test("restores the existing launcher icon after a cold start", () async {
    await launch();
    expect(launcherIcon, "IconChristmas");
    await launch();
    period = null;
    await launch();
    expect(launcherIcon, "IconDuckyHuggingE");
  });

  test(
    "a manual choice survives resume and only dismisses that window",
    () async {
      await launch();
      await launch(selection: "IconGreen");
      await launch();
      expect(launcherIcon, "IconGreen");
      period = ChristmasIconPeriod.holiday;
      await launch();
      expect(launcherIcon, "IconChristmas");
      await launch(selection: "IconDark");
      await launch(selection: "IconChristmas");
      expect(launcherIcon, "IconChristmas");
      period = null;
      await launch();
      expect(launcherIcon, "IconDark");
    },
  );

  test(
    "logout clears account preferences and keeps the launcher choice",
    () async {
      await prefs.setString("account-data", "clear on logout");
      await launch();
      await LocalSettings(prefs).clearForLogout();
      expect(prefs.containsKey("account-data"), isFalse);
      period = null;
      await launch();
      expect(launcherIcon, "IconDuckyHuggingE");
    },
  );

  test("starting twice registers only one resume callback", () async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.detached);
    final icons = service();
    addTearDown(icons.dispose);
    var refreshes = 0;
    icons.addListener(() => refreshes++);
    icons.start();
    icons.start();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    expect(launcherIcon, "IconChristmas");
    expect(refreshes, 1);
  });
}
