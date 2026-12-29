import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../domain/models/app_settings.dart';
import '../../data/repositories/app_settings_repository.dart';
import '../../data/services/notification_permission_service.dart';
import 'package:eros_app/core/constants/languages.dart';
import 'package:eros_app/core/notifications/messaging_client.dart';
import 'package:eros_app/core/notifications/push_service.dart';

/// Provider for NotificationPermissionService
final notificationPermissionServiceProvider = Provider<NotificationPermissionService>((ref) {
  return NotificationPermissionService();
});

/// App settings state that includes both data and UI state
class AppSettingsState {
  final AppSettings settings;

  /// Whether notifications reach this device (`PushService.isOn`).
  final bool notificationsEnabled;
  final bool isProcessing; // For showing loading on specific actions
  final String? errorMessage;
  final bool showPermissionDeniedDialog;

  const AppSettingsState({
    required this.settings,
    this.notificationsEnabled = false,
    this.isProcessing = false,
    this.errorMessage,
    this.showPermissionDeniedDialog = false,
  });

  AppSettingsState copyWith({
    AppSettings? settings,
    bool? notificationsEnabled,
    bool? isProcessing,
    String? errorMessage,
    bool? showPermissionDeniedDialog,
    bool clearError = false,
  }) {
    return AppSettingsState(
      settings: settings ?? this.settings,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      isProcessing: isProcessing ?? this.isProcessing,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      showPermissionDeniedDialog: showPermissionDeniedDialog ?? this.showPermissionDeniedDialog,
    );
  }
}

/// App settings async notifier that properly handles initialization
class AppSettingsNotifier extends AsyncNotifier<AppSettingsState> {
  AppSettingsRepository? _repository;

  /// Bumped by each [toggleNotifications], so a refresh that was already reading doesn't undo it.
  int _toggles = 0;

  @override
  Future<AppSettingsState> build() async {
    // Initialize SharedPreferences and repository
    final prefs = await SharedPreferences.getInstance();
    _repository = AppSettingsRepository(prefs);

    // Load settings
    final settings = await _repository!.loadSettings();

    return AppSettingsState(
      settings: settings,
      notificationsEnabled: await ref.read(pushServiceProvider).isOn(),
    );
  }

  /// Turns notifications on or off for this device. Turning them on shows the system prompt the
  /// first time; once refused, only the device's settings can allow them, so a dialog offers those.
  Future<void> toggleNotifications(bool enabled) async {
    final currentState = state.valueOrNull;
    if (currentState == null || currentState.isProcessing) return;

    _toggles++;
    final push = ref.read(pushServiceProvider);
    state = AsyncValue.data(currentState.copyWith(isProcessing: true, clearError: true));

    if (enabled) {
      final permission = await push.requestPermission();
      final granted = permission == PushPermission.granted;
      state = AsyncValue.data(currentState.copyWith(
        notificationsEnabled: granted && !push.isTurnedOff,
        isProcessing: false,
        clearError: true,
        showPermissionDeniedDialog: !granted,
      ));
    } else {
      final isOff = await push.turnOff();
      state = AsyncValue.data(currentState.copyWith(
        notificationsEnabled: !isOff,
        isProcessing: false,
        clearError: isOff,
        errorMessage: isOff ? null : turnOffFailed,
      ));
    }
  }

  static const turnOffFailed =
      "We couldn't turn notifications off. Check your connection and try again.";

  /// Reads the switch again, for when it may have changed elsewhere: in the device's settings, or
  /// from the chat's banner.
  Future<void> refreshNotifications() async {
    if (state.valueOrNull?.isProcessing ?? true) return;
    final toggles = _toggles;
    final isOn = await ref.read(pushServiceProvider).isOn();
    if (toggles != _toggles) return;
    final currentState = state.valueOrNull;
    if (currentState == null || currentState.isProcessing) return;
    if (currentState.notificationsEnabled == isOn) return;
    state = AsyncValue.data(currentState.copyWith(notificationsEnabled: isOn, clearError: true));
  }

  /// Update language
  Future<void> updateLanguage(Language language) async {
    final currentState = state.valueOrNull;
    if (currentState == null || _repository == null) return;

    try {
      // Update state to show processing
      state = AsyncValue.data(currentState.copyWith(
        isProcessing: true,
        clearError: true,
      ));

      final updatedSettings = await _repository!.updateLanguage(
        currentSettings: currentState.settings,
        language: language,
      );

      state = AsyncValue.data(currentState.copyWith(
        settings: updatedSettings,
        isProcessing: false,
      ));
    } catch (e) {
      state = AsyncValue.data(currentState.copyWith(
        isProcessing: false,
        errorMessage: 'Failed to update language',
      ));
    }
  }

  /// Open device settings (for permission)
  Future<void> openDeviceSettings() async {
    await ref.read(notificationPermissionServiceProvider).openAppSettingsPage();
  }

  /// Dismiss permission denied dialog
  void dismissPermissionDialog() {
    final currentState = state.valueOrNull;
    if (currentState == null) return;

    state = AsyncValue.data(currentState.copyWith(
      showPermissionDeniedDialog: false,
    ));
  }

  /// Refresh settings
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => build());
  }
}

/// Provider for app settings state
final appSettingsProvider = AsyncNotifierProvider<AppSettingsNotifier, AppSettingsState>(() {
  return AppSettingsNotifier();
});
