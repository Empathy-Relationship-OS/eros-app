import 'package:flutter/material.dart';
import 'package:eros_app/core/theme/app_radius.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/core/constants/languages.dart';
import 'package:eros_app/features/devtools/devtools_config.dart';
import 'package:eros_app/features/devtools/presentation/dev_menu_navigation.dart';
import 'package:eros_app/features/legal/presentation/screens/privacy_settings_screen.dart';
import 'package:eros_app/features/legal/presentation/widgets/legal_copy.dart';
import 'package:eros_app/features/profile/presentation/widgets/phone_number_settings_tile.dart';
import 'package:eros_app/features/settings/presentation/screens/delete_account_screen.dart';
import '../providers/app_settings_provider.dart';

/// App Settings Screen - Allows users to configure app-level settings
/// - Add, change or remove their phone number (RFC-010)
/// - Toggle notifications on/off (with permission handling)
/// - Change app language
/// - Open "Privacy, safety and legal" (RFC-009 §5.11)
class AppSettingsScreen extends ConsumerStatefulWidget {
  const AppSettingsScreen({super.key});

  @override
  ConsumerState<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends ConsumerState<AppSettingsScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // The settings outlive this screen, and chat can turn notifications on too.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(appSettingsProvider.notifier).refreshNotifications();
    });
    // They may have changed the permission in the device's settings.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(appSettingsProvider.notifier).refreshNotifications(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(appSettingsProvider);

    // Listen for permission dialog and errors
    ref.listen<AsyncValue<AppSettingsState>>(appSettingsProvider, (previous, next) {
      next.whenData((state) {
        // Show permission denied dialog if needed, once each time it's asked for
        final alreadyAsked = previous?.valueOrNull?.showPermissionDeniedDialog ?? false;
        if (state.showPermissionDeniedDialog && !alreadyAsked) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showPermissionDeniedDialog();
          });
        }

        // Show error snackbar if needed
        if (state.errorMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.errorMessage!),
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.error,
            ),
          );
        }
      });
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('App Settings'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 64,
                  color: AppColors.error,
                ),
                const SizedBox(height: 16),
                Text(
                  'Failed to load settings',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  error.toString(),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () {
                    ref.read(appSettingsProvider.notifier).refresh();
                  },
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (state) => _buildSettingsContent(state),
      ),
    );
  }

  Widget _buildSettingsContent(AppSettingsState state) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Account. Only the phone number so far (RFC-010 PH-F2); the Profile tab's "Account
        // settings" row is still a placeholder, so it lives here for now.
        const _SettingsSection(
          title: 'Account',
          children: [PhoneNumberSettingsTile()],
        ),

        const SizedBox(height: 24),

        // Notifications Section
        _SettingsSection(
          title: 'Notifications',
          children: [
            _NotificationToggleTile(
              isEnabled: state.notificationsEnabled,
              isProcessing: state.isProcessing,
              onChanged: (value) {
                ref.read(appSettingsProvider.notifier).toggleNotifications(value);
              },
            ),
          ],
        ),

        const SizedBox(height: 24),

        // Language Section
        _SettingsSection(
          title: 'Language',
          children: [
            _LanguageSelectorTile(
              currentLanguage: state.settings.language,
              isProcessing: state.isProcessing,
              onLanguageSelected: (language) {
                ref.read(appSettingsProvider.notifier).updateLanguage(language);
              },
            ),
          ],
        ),

        const SizedBox(height: 24),

        // Privacy, safety and legal (RFC-009 §5.11): documents, consents, data requests and
        // account deletion.
        _SettingsSection(
          title: PrivacySettingsCopy.settingsSectionTitle,
          children: [
            ListTile(
              key: const ValueKey('privacy-settings'),
              leading: const Icon(Icons.shield_outlined, color: AppColors.textPrimary),
              title: const Text(PrivacySettingsCopy.settingsRowTitle),
              subtitle: const Text(PrivacySettingsCopy.settingsRowSubtitle),
              trailing: const Icon(Icons.chevron_right, color: AppColors.textSecondary),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const PrivacySettingsScreen()),
              ),
            ),
          ],
        ),

        const SizedBox(height: 24),

        // Delete account (RFC-011 §5.6, Apple guideline 5.1.1(v)), last among the user's own
        // settings. The same screen opens from "Privacy, safety and legal".
        _SettingsSection(
          title: PrivacySettingsCopy.accountTitle,
          children: [
            ListTile(
              key: const ValueKey('settings-delete-account'),
              leading: const Icon(Icons.delete_outline, color: AppColors.error),
              title: Text(
                PrivacySettingsCopy.deleteAccountTitle,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.error),
              ),
              trailing: const Icon(Icons.chevron_right, color: AppColors.textSecondary),
              onTap: () => DeleteAccountScreen.open(context),
            ),
          ],
        ),

        // Developer tools: compiled in only for local/develop builds with
        // DEVTOOLS=true (DevtoolsConfig.enabled is a compile-time const).
        if (DevtoolsConfig.enabled) ...[
          const SizedBox(height: 24),
          _SettingsSection(
            title: 'Developer',
            children: [
              ListTile(
                leading: const Icon(Icons.developer_mode, color: AppColors.textPrimary),
                title: const Text('Developer tools'),
                subtitle: const Text('Personas, time travel and scenarios'),
                trailing: const Icon(Icons.chevron_right, color: AppColors.textSecondary),
                onTap: () => openDevMenu(context: context),
              ),
            ],
          ),
        ],

        const SizedBox(height: 24),

        // Info text
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            'Changes to language will take effect immediately. Notification settings require system permissions.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  Future<void> _showPermissionDeniedDialog() async {
    if (!mounted) return;
    final notifier = ref.read(appSettingsProvider.notifier);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Notification Permission Required'),
        content: const Text(
          'To receive notifications, you need to enable permissions in your device settings. Would you like to open settings now?',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
            },
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              notifier.openDeviceSettings();
              Navigator.pop(context);
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
    // However it was closed, so it can open again.
    notifier.dismissPermissionDialog();
  }
}

/// Settings section widget
class _SettingsSection extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SettingsSection({
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.cardBackground,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.divider),
          ),
          child: Column(
            children: children,
          ),
        ),
      ],
    );
  }
}

/// Notification toggle tile
class _NotificationToggleTile extends StatelessWidget {
  final bool isEnabled;
  final bool isProcessing;
  final ValueChanged<bool> onChanged;

  const _NotificationToggleTile({
    required this.isEnabled,
    required this.isProcessing,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          // Icon
          Icon(
            isEnabled ? Icons.notifications_active : Icons.notifications_off_outlined,
            size: 24,
            color: AppColors.textPrimary,
          ),

          const SizedBox(width: 16),

          // Title and subtitle
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Push Notifications',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  isEnabled
                      ? 'Get notified about new people, your dates and messages'
                      : 'Turn on to receive notifications',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                ),
              ],
            ),
          ),

          // Toggle switch or loading indicator
          if (isProcessing)
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Switch(
              value: isEnabled,
              onChanged: onChanged,
            ),
        ],
      ),
    );
  }
}

/// Language selector tile - reuses the existing language selection popup
class _LanguageSelectorTile extends StatelessWidget {
  final Language currentLanguage;
  final bool isProcessing;
  final ValueChanged<Language> onLanguageSelected;

  const _LanguageSelectorTile({
    required this.currentLanguage,
    required this.isProcessing,
    required this.onLanguageSelected,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: isProcessing
          ? null
          : () {
              _showLanguageSelector(context);
            },
      borderRadius: BorderRadius.circular(AppRadius.input),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          children: [
            // Icon
            const Icon(
              Icons.language,
              size: 24,
              color: AppColors.textPrimary,
            ),

            const SizedBox(width: 16),

            // Title and current language
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'App Language',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                  ),
                  const SizedBox(height: 4),
                  if (isProcessing)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Row(
                      children: [
                        Text(
                          currentLanguage.flag,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          currentLanguage.nativeName,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                        ),
                      ],
                    ),
                ],
              ),
            ),

            // Chevron
            Icon(
              Icons.chevron_right,
              size: 24,
              color: isProcessing ? AppColors.divider : AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }

  void _showLanguageSelector(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _LanguageSelectionPopupWithCallback(
        onLanguageSelected: onLanguageSelected,
      ),
    );
  }
}

/// Wrapper for language selection popup to handle selection callback
class _LanguageSelectionPopupWithCallback extends ConsumerWidget {
  final ValueChanged<Language> onLanguageSelected;

  const _LanguageSelectionPopupWithCallback({
    required this.onLanguageSelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(appSettingsProvider);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              margin: const EdgeInsets.symmetric(vertical: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.divider,
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
            ),

            // Title
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: Text(
                'Select Language',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),

            const SizedBox(height: 16),

            // Language list
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: AppLanguages.all.length,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemBuilder: (context, index) {
                  final language = AppLanguages.all[index];
                  final currentLanguageCode = settingsAsync.when(
                    data: (state) => state.settings.language.code,
                    loading: () => 'en',
                    error: (error, stackTrace) => 'en',
                  );
                  final isSelected = language.code == currentLanguageCode;

                  return ListTile(
                    leading: Text(
                      language.flag,
                      style: Theme.of(context).textTheme.displaySmall,
                    ),
                    title: Text(
                      language.nativeName,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontWeight:
                                isSelected ? FontWeight.w600 : FontWeight.normal,
                            color: AppColors.textPrimary,
                          ),
                    ),
                    subtitle: Text(
                      language.name,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                    ),
                    trailing: isSelected
                        ? const Icon(
                            Icons.check_circle,
                            color: AppColors.primaryDeep,
                          )
                        : null,
                    onTap: () {
                      // Update selected language
                      onLanguageSelected(language);
                      // Close popup
                      Navigator.pop(context);
                    },
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.input),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
