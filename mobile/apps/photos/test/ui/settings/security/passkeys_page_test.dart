import "dart:async";

import "package:dio/dio.dart";
import "package:ente_account_settings/account_settings.dart";
import "package:ente_components/ente_components.dart";
import "package:ente_frb/accounts.dart";
import "package:ente_lock_screen/local_authentication_service.dart";
import "package:ente_strings/ente_strings.dart";
import "package:flutter/services.dart";
import "package:flutter_secure_storage/flutter_secure_storage.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/core/configuration.dart";
import "package:photos/ente_theme_data.dart";
import "package:photos/service_locator.dart";
import "package:photos/ui/settings/security/passkeys_page.dart";
import "package:photos/ui/settings/security/two_factor_settings_page.dart";

import "../../account/accounts_test_support.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _PasskeysHost host;
  final launches = <String>[];
  const browser = MethodChannel("plugins.flutter.io/url_launcher");
  var serverFlag = 1 << 9;

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({
      Configuration.tokenKey: "token",
      Configuration.keyKey: "a2V5",
    });
    await initializeAccountsTest(
      FakeAccountsClient(),
      initialPreferences: {
        Configuration.userIDKey: 1,
        Configuration.hasSecureTokenKey: true,
      },
    );
    ServiceLocator.instance.enteDio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expectSync(options.path, "/remote-store/feature-flags");
          handler.resolve(
            Response(
              requestOptions: options,
              data: {"serverApiFlag": serverFlag},
            ),
          );
        },
      ),
    );
  });

  setUp(() async {
    host = _PasskeysHost();
    AccountSettings.instance.init(host: host);
    serverFlag = 1 << 9;
    await flagService.tryRefreshFlags();
    launches.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(browser, (call) async {
          launches.add(call.arguments["url"] as String);
          return true;
        });
  });

  Future<StringsLocalizations> openPasskeys(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightThemeData,
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        supportedLocales: StringsLocalizations.supportedLocales,
        home: const TwoFactorSettingsPage(),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = tester.element(find.byType(SettingsPageScaffold)).strings;
    LocalAuthenticationService.instance.lastAuthTime =
        DateTime.now().millisecondsSinceEpoch;
    await tester.tap(find.text(l10n.passkeys));
    await tester.pumpAndSettle();
    return l10n;
  }

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.byTooltip("More"));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets("Passkeys can be renamed and deleted after confirmation", (
    tester,
  ) async {
    host.keys.add(_key("MacBook Pro"));
    final l10n = await openPasskeys(tester);
    expect(find.text("Added Mar 12, 2026"), findsOneWidget);
    await choose(tester, l10n.rename);
    expect(find.text(l10n.renamePasskey), findsOneWidget);
    final input = find.byType(TextField);
    expect(tester.widget<TextField>(input).controller!.text, "MacBook Pro");
    final save = find.widgetWithText(ButtonComponent, l10n.save);
    for (final invalid in ["  ", "é" * 129]) {
      await tester.enterText(input, invalid);
      await tester.pump();
      expect(tester.widget<ButtonComponent>(save).isDisabled, isTrue);
    }
    await tester.enterText(input, "Work & home");
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text("Work & home"), findsOneWidget);
    await choose(tester, l10n.delete);
    expect(
      find.text("You won’t be able to log in with “Work & home”."),
      findsOneWidget,
    );
    expect(host.keys, hasLength(1));
    await tester.tap(find.widgetWithText(ButtonComponent, l10n.delete));
    await tester.pumpAndSettle();
    expect(host.keys, isEmpty);
    expect(find.text(l10n.noPasskeysYet), findsOneWidget);
  });

  for (final goBack in [false, true]) {
    testWidgets(
      goBack
          ? "Returning to settings during deletion updates the passkey count"
          : "Closing a pending delete keeps the passkeys page open",
      (tester) async {
        host.keys.add(_key("Phone"));
        final deletion = Completer<void>();
        host.pendingDelete = deletion.future;
        final l10n = await openPasskeys(tester);
        await choose(tester, l10n.delete);
        await tester.tap(find.widgetWithText(ButtonComponent, l10n.delete));
        await tester.pump();
        await tester.tapAt(const Offset(10, 10));
        await tester.pump();
        if (goBack) {
          await tester.pumpAndSettle();
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.widgetWithText(SettingsItem, "1"), findsOneWidget);
        }
        deletion.complete();
        await tester.pumpAndSettle();
        expect(
          find.text(goBack ? l10n.passkeysOff : l10n.noPasskeysYet),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets(
    "Delete failures preserve the key and only fall back on flag loss",
    (tester) async {
      host.keys.add(_key("Phone"));
      final l10n = await openPasskeys(tester);
      Future<void> tryDelete(AccountsError error) async {
        host.error = error;
        await choose(tester, l10n.delete);
        await tester.tap(find.widgetWithText(ButtonComponent, l10n.delete));
        await tester.pumpAndSettle();
      }

      await tryDelete(const AccountsError.network(timeout: true));
      expect(find.text(l10n.error), findsOneWidget);
      expect(launches, isEmpty);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text("Phone"), findsOneWidget);
      serverFlag = 0;
      await tryDelete(const AccountsError.sessionInvalid());
      expect(find.byType(PasskeysPage), findsNothing);
      expect(launches, [_PasskeysHost.url]);
    },
  );

  testWidgets("A failed list offers retry and never shows the empty state", (
    tester,
  ) async {
    host.error = const AccountsError.network(timeout: true);
    final l10n = await openPasskeys(tester);
    expect(find.text(l10n.noPasskeysYet), findsNothing);
    expect(find.text(l10n.addAPasskey), findsNothing);
    host.error = null;
    await tester.tap(find.text(l10n.retry));
    await tester.pumpAndSettle();
    expect(find.text(l10n.noPasskeysYet), findsOneWidget);
  });

  testWidgets("Returning from Add reloads the list and enforces the limit", (
    tester,
  ) async {
    final l10n = await openPasskeys(tester);
    final add = find.widgetWithText(ButtonComponent, l10n.addAPasskey);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(launches, [_PasskeysHost.url, _PasskeysHost.url]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    host.keys.addAll(List.generate(10, (i) => _key("Key $i")));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(host.listRequests, 2);
    expect(find.text("Key 0"), findsOneWidget);
    await tester.scrollUntilVisible(
      add,
      200,
      scrollable: find.byType(Scrollable).hitTestable(),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<ButtonComponent>(add).isDisabled, isTrue);
    expect(find.text(l10n.passkeyLimitReached), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.widgetWithText(SettingsItem, "10"), findsOneWidget);
  });

  testWidgets("Internal users without the server bit still use the browser", (
    tester,
  ) async {
    await ServiceLocator.instance.prefs.setString(
      "remote_flags",
      '{"internalUser":true}',
    );
    await openPasskeys(tester);
    expect(host.listRequests, 0);
    expect(launches, [_PasskeysHost.url]);
  });

  testWidgets("Browser return hides stale actions while checking support", (
    tester,
  ) async {
    host.keys.add(_key("Phone"));
    final l10n = await openPasskeys(tester);
    await tester.tap(find.text(l10n.addAPasskey));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    final refresh = Completer<List<Passkey>>();
    host.pendingList = refresh.future;
    serverFlag = 0;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byTooltip("More"), findsNothing);
    expect(find.text(l10n.addAPasskey), findsNothing);
    refresh.completeError(const AccountsError.sessionInvalid());
    await tester.pumpAndSettle();
    expect(find.byType(PasskeysPage), findsNothing);
    expect(launches, [_PasskeysHost.url, _PasskeysHost.url]);
  });

  testWidgets(
    "A session error falls back only if the refreshed flag disappeared",
    (tester) async {
      host.error = const AccountsError.sessionInvalid();
      final l10n = await openPasskeys(tester);
      expect(find.text(l10n.retry), findsOneWidget);
      expect(launches, isEmpty);
      serverFlag = 0;
      await tester.tap(find.text(l10n.retry));
      await tester.pumpAndSettle();
      expect(find.byType(PasskeysPage), findsNothing);
      expect(launches, [_PasskeysHost.url]);
    },
  );
}

Passkey _key(String name) => Passkey(
  id: "id-$name",
  friendlyName: name,
  createdAt: DateTime(2026, 3, 12).microsecondsSinceEpoch,
);

class _PasskeysHost extends Fake implements AccountSettingsHost, Session {
  static const url = "https://accounts.example.com/passkeys";
  final keys = <Passkey>[];
  int listRequests = 0;
  AccountsError? error;
  Future<List<Passkey>>? pendingList;
  Future<void>? pendingDelete;

  @override
  Session session() => this;

  @override
  Future<String> accountDetailsJson() async =>
      '''{
    "email": "person@example.com", "usage": 0,
    "subscription": {
      "productID": "free", "storage": 0, "expiryTime": 0,
      "originalTransactionID": "", "paymentProvider": "", "price": "", "period": ""
    },
    "profileData": {"isTwoFactorEnabled": true, "passkeyCount": ${keys.length}}
  }''';

  @override
  Future<List<Passkey>> listPasskeys() async {
    listRequests++;
    if (error != null) throw error!;
    return pendingList ?? keys.toList();
  }

  @override
  Future<void> renamePasskey({
    required String id,
    required String friendlyName,
  }) async {
    final index = keys.indexWhere((key) => key.id == id);
    keys[index] = Passkey(
      id: id,
      friendlyName: friendlyName,
      createdAt: keys[index].createdAt,
    );
  }

  @override
  Future<void> deletePasskey({required String id}) async {
    if (error != null) throw error!;
    await pendingDelete;
    keys.removeWhere((key) => key.id == id);
  }

  @override
  Future<String> passkeyManagementUrl() async => url;
}
