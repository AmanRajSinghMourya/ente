import "package:cupertino_ui/cupertino_ui.dart";
import "package:logging/logging.dart";
import 'package:photos/services/account/user_service.dart';
import "package:photos/utils/dialog_util.dart";
import 'package:url_launcher/url_launcher_string.dart';

class PasskeyService {
  PasskeyService._privateConstructor();
  static final PasskeyService instance = PasskeyService._privateConstructor();

  AppLifecycleListener? _browserListener;

  Future<void> openPasskeyPage(
    BuildContext context, {
    VoidCallback? onResume,
  }) async {
    try {
      final url = await UserService.instance.passkeyManagementUrl();
      if (!context.mounted) return;
      final launched = await launchUrlString(
        url,
        mode: LaunchMode.externalApplication,
      );
      if (!launched || !context.mounted) return;

      _browserListener?.dispose();
      _browserListener = AppLifecycleListener(
        onResume: () {
          _browserListener?.dispose();
          _browserListener = null;
          if (!context.mounted) return;
          UserService.instance.getUserDetails().ignore();
          onResume?.call();
        },
      );
    } catch (e) {
      Logger('PasskeyService').severe("failed to open passkey page", e);
      if (!context.mounted) return;
      showGenericErrorDialog(context: context, error: e).ignore();
    }
  }
}
