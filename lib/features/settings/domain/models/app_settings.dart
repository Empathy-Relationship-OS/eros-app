import 'package:eros_app/core/constants/languages.dart';

/// The settings saved on this device. Whether notifications are on isn't one of them: `PushService`
/// works that out from the system permission and the user's own switch.
class AppSettings {
  final Language language;

  const AppSettings({
    required this.language,
  });

  /// Default settings
  factory AppSettings.defaultSettings() {
    return AppSettings(
      language: AppLanguages.all.first, // English
    );
  }

  /// Create from JSON (for SharedPreferences)
  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      language: AppLanguages.getByCode(json['languageCode'] as String? ?? 'en'),
    );
  }

  /// Convert to JSON (for SharedPreferences)
  Map<String, dynamic> toJson() {
    return {
      'languageCode': language.code,
    };
  }

  /// Copy with
  AppSettings copyWith({
    Language? language,
  }) {
    return AppSettings(
      language: language ?? this.language,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettings &&
          runtimeType == other.runtimeType &&
          language == other.language;

  @override
  int get hashCode => language.hashCode;
}
