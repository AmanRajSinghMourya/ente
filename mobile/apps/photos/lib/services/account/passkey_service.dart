import "package:cupertino_ui/cupertino_ui.dart";
import "package:logging/logging.dart";
import 'package:photos/services/account/user_service.dart';
import "package:photos/utils/dialog_util.dart";
import 'package:url_launcher/url_launcher_string.dart';

class PasskeyService {
  AppLifecycleListener? _browserListener;

  void dispose() {
    _browserListener?.dispose();
    _browserListener = null;
  }

  Future<void> openPasskeyPage(
    BuildContext context, {
    VoidCallback? onResume,
  }) async {
    try {
      final url = await UserService.instance.passkeyManagementUrl();
      if (!context.mounted) return;
      _browserListener?.dispose();
      _browserListener = AppLifecycleListener(
        onResume: () {
          dispose();
          if (onResume != null) {
            onResume();
          } else {
            UserService.instance.getUserDetails().ignore();
          }
        },
      );
      final launched = await launchUrlString(
        url,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) dispose();
    } catch (e) {
      dispose();
      Logger('PasskeyService').severe("failed to open passkey page", e);
      if (!context.mounted) return;
      showGenericErrorDialog(context: context, error: e).ignore();
    }
  }
}
