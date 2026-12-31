import "dart:async";
import "dart:convert";
import "dart:io";

import "package:ente_components/ente_components.dart";
import "package:ente_components/hugeicons.dart";
import "package:ente_frb/accounts.dart"
    show AccountsError_SessionInvalid, Passkey;
import "package:ente_strings/ente_strings.dart";
import "package:intl/intl.dart" show DateFormat;
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";
import "package:photos/core/event_bus.dart";
import "package:photos/events/passkeys_changed_event.dart";
import "package:photos/service_locator.dart";
import "package:photos/services/account/passkey_service.dart";
import "package:photos/services/account/user_service.dart";
import "package:photos/utils/dialog_util.dart";

enum _PasskeyAction { rename, delete }

class PasskeysPage extends StatefulWidget {
  const PasskeysPage({super.key});

  @override
  State<PasskeysPage> createState() => _PasskeysPageState();
}

class _PasskeysPageState extends State<PasskeysPage> {
  final _passkeyService = PasskeyService();
  late final StreamSubscription<PasskeysChangedEvent> _passkeysChanged;
  late Future<List<Passkey>?> _passkeys = _load();

  @override
  void initState() {
    super.initState();
    _passkeysChanged = Bus.instance.on<PasskeysChangedEvent>().listen(
      (_) => _refresh(),
    );
  }

  @override
  void dispose() {
    _passkeysChanged.cancel();
    _passkeyService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;
    final contentHeight = MediaQuery.sizeOf(context).height / 2;
    return FutureBuilder<List<Passkey>?>(
      future: _passkeys,
      builder: (context, snapshot) {
        final done = snapshot.connectionState == ConnectionState.done;
        final keys = done ? snapshot.data : null;
        final atLimit = (keys?.length ?? 0) >= 10;
        final addButton = ButtonComponent(
          label: l10n.addAPasskey,
          variant: ButtonComponentVariant.secondary,
          isDisabled: atLimit,
          shouldShowSuccessState: false,
          onTap: () =>
              _passkeyService.openPasskeyPage(context, onResume: _refresh),
        );
        return SettingsPageScaffold(
          title: l10n.passkeys,
          bottomNavigationBar: keys != null && keys.isNotEmpty
              ? SafeArea(
                  top: false,
                  minimum: const EdgeInsets.all(Spacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: Spacing.md,
                    children: [
                      addButton,
                      _note(
                        atLimit
                            ? l10n.passkeyLimitReached
                            : l10n.passkeysDescription,
                      ),
                    ],
                  ),
                )
              : null,
          children: [
            if (!done)
              SizedBox(
                height: contentHeight,
                child: const Center(child: LoadingComponent()),
              )
            else if (keys == null) ...[
              _note(l10n.somethingWentWrong),
              const SizedBox(height: Spacing.md),
              ButtonComponent(
                label: l10n.retry,
                variant: ButtonComponentVariant.secondary,
                onTap: _refresh,
              ),
            ] else if (keys.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
                constraints: BoxConstraints(minHeight: contentHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: Spacing.md,
                  children: [
                    Text(
                      l10n.noPasskeysYet,
                      textAlign: TextAlign.center,
                      style: TextStyles.display2.copyWith(
                        color: colors.textBase,
                      ),
                    ),
                    Text(
                      Platform.isIOS
                          ? l10n.noPasskeysDescription
                          : l10n.noPasskeysDescriptionGeneric,
                      textAlign: TextAlign.center,
                      style: TextStyles.body.copyWith(color: colors.textLight),
                    ),
                    addButton,
                    _note(l10n.passkeysAddedInBrowser),
                  ],
                ),
              )
            else
              Column(
                spacing: Spacing.sm,
                children: keys.map(_passkeyRow).toList(),
              ),
          ],
        );
      },
    );
  }

  Widget _passkeyRow(Passkey passkey) {
    final l10n = context.strings;
    final date = DateTime.fromMicrosecondsSinceEpoch(passkey.createdAt);
    final locale = Localizations.localeOf(context).languageCode;
    return SettingsItem(
      title: passkey.friendlyName,
      subtitle: l10n.passkeyAdded(date: DateFormat.yMMMd(locale).format(date)),
      icon: HugeIcons.strokeRoundedFingerAccess,
      trailing: EntePopupMenuButton<_PasskeyAction>(
        optionsBuilder: () => [
          EntePopupMenuOption(
            value: _PasskeyAction.rename,
            label: l10n.rename,
            leadingWidget: const HugeIcon(
              icon: HugeIcons.strokeRoundedPencilEdit01,
            ),
          ),
          EntePopupMenuOption(
            value: _PasskeyAction.delete,
            label: l10n.delete,
            leadingWidget: const HugeIcon(
              icon: HugeIcons.strokeRoundedDelete02,
            ),
          ),
        ],
        onSelected: (action) => switch (action) {
          _PasskeyAction.rename => _rename(passkey),
          _PasskeyAction.delete => _delete(passkey),
        },
      ),
    );
  }

  Widget _note(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyles.mini.copyWith(color: context.componentColors.textLight),
  );

  Future<void> _rename(Passkey passkey) {
    final l10n = context.strings;
    var name = passkey.friendlyName;
    return showBottomSheetComponent<void>(
      context: context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final tooLong = utf8.encode(name).length > 256;
          return BottomSheetComponent(
            title: l10n.renamePasskey,
            isKeyboardAware: true,
            isScrollable: true,
            shrinkWrap: true,
            content: TextInputComponent(
              initialValue: passkey.friendlyName,
              autofocus: true,
              autocorrect: false,
              shouldUnfocusOnClearOrSubmit: true,
              message: tooLong ? l10n.passkeyNameTooLong : null,
              messageType: tooLong
                  ? TextInputComponentMessageType.error
                  : TextInputComponentMessageType.helper,
              onChanged: (value) => setSheetState(() => name = value.trim()),
            ),
            actions: [
              ButtonComponent(
                label: l10n.save,
                isDisabled:
                    name.isEmpty || name == passkey.friendlyName || tooLong,
                shouldShowSuccessState: false,
                onTap: () => _update(
                  sheetContext,
                  UserService.instance.renamePasskey(passkey.id, name),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _delete(Passkey passkey) {
    final l10n = context.strings;
    return showBottomSheetComponent<void>(
      context: context,
      builder: (sheetContext) => BottomSheetComponent(
        title: l10n.deletePasskeyQuestion,
        message: l10n.deletePasskeyWarning(name: passkey.friendlyName),
        illustration: Image.asset("assets/warning-red.png"),
        isScrollable: true,
        shrinkWrap: true,
        actions: [
          ButtonComponent(
            label: l10n.delete,
            variant: ButtonComponentVariant.critical,
            shouldShowSuccessState: false,
            onTap: () => _update(
              sheetContext,
              UserService.instance.deletePasskey(passkey.id),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _update(BuildContext sheetContext, Future<void> change) async {
    final sheet = ModalRoute.of(sheetContext)!;
    try {
      await change.whenComplete(() {
        if (sheet.isCurrent) sheet.navigator!.pop();
      });
    } catch (error) {
      if (!await _fallBackToBrowser(error) && mounted) {
        await showGenericErrorBottomSheet(context: context, error: error);
      }
    }
  }

  void _refresh() {
    setState(() {
      _passkeys = _load();
    });
  }

  Future<List<Passkey>?> _load() async {
    try {
      return await UserService.instance.listPasskeys();
    } catch (error, stack) {
      if (!await _fallBackToBrowser(error)) {
        Logger("PasskeysPage").warning("Failed to load passkeys", error, stack);
      }
      return null;
    }
  }

  Future<bool> _fallBackToBrowser(Object error) async {
    if (error is! AccountsError_SessionInvalid) return false;
    await flagService.tryRefreshFlags();
    if (!mounted || flagService.passkeyManagement) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    Navigator.of(context).pop(true);
    return true;
  }
}
