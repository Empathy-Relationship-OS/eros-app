import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:logger/logger.dart';
import '../../domain/models/app_settings.dart';
import 'package:eros_app/core/constants/languages.dart';

/// Repository for managing app settings
class AppSettingsRepository {
  static const String _settingsKey = 'app_settings';

  final SharedPreferences _prefs;
  final Logger _logger = Logger();

  AppSettingsRepository(this._prefs);

  /// Load settings from local storage
  Future<AppSettings> loadSettings() async {
    try {
      final settingsJson = _prefs.getString(_settingsKey);

      if (settingsJson == null) {
        _logger.d('📱 No saved settings found, using defaults');
        return AppSettings.defaultSettings();
      }

      final json = jsonDecode(settingsJson) as Map<String, dynamic>;
      final settings = AppSettings.fromJson(json);

      _logger.d('📱 Loaded settings: language=${settings.language.code}');

      return settings;
    } catch (e) {
      _logger.e('🚨 Error loading settings', error: e);
      return AppSettings.defaultSettings();
    }
  }

  /// Save settings to local storage
  Future<void> saveSettings(AppSettings settings) async {
    try {
      final json = settings.toJson();
      final settingsJson = jsonEncode(json);

      await _prefs.setString(_settingsKey, settingsJson);

      _logger.d('💾 Saved settings: language=${settings.language.code}');
    } catch (e) {
      _logger.e('🚨 Error saving settings', error: e);
      rethrow;
    }
  }

  /// Update language setting
  Future<AppSettings> updateLanguage({
    required AppSettings currentSettings,
    required Language language,
  }) async {
    try {
      final updatedSettings = currentSettings.copyWith(language: language);
      await saveSettings(updatedSettings);
      _logger.d('🌍 Updated language to: ${language.code}');
      return updatedSettings;
    } catch (e) {
      _logger.e('🚨 Error updating language', error: e);
      rethrow;
    }
  }
}
