import 'package:permission_handler/permission_handler.dart';
import 'package:logger/logger.dart';

/// Opens the device's settings for this app, where a refused notification permission can be
/// changed.
///
/// Asking for the permission and reading it go through `PushService`. `permission_handler` must
/// not be used for that: its iOS notification support isn't compiled in, so it answers "denied"
/// without ever showing the prompt.
class NotificationPermissionService {
  final Logger _logger = Logger();

  Future<bool> openAppSettingsPage() async {
    try {
      _logger.d('📱 Opening app settings');
      return await openAppSettings();
    } catch (e) {
      _logger.e('🚨 Error opening app settings', error: e);
      return false;
    }
  }
}
