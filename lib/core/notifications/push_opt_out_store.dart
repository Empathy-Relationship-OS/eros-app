import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eros_app/features/profile/presentation/providers/profile_creation_provider.dart';

/// Remembers that notifications were turned off with the switch in App Settings.
///
/// It is for this device, not a user, and `SignOutService` keeps it, so signing out and back in
/// doesn't quietly turn them on again. The system permission is separate: the app can't take that
/// back itself.
class PushOptOutStore {
  PushOptOutStore(this._prefs);

  final SharedPreferences _prefs;

  static const key = 'push_turned_off';

  bool get isTurnedOff => _prefs.getBool(key) ?? false;

  /// False if it couldn't be saved, and then [isTurnedOff] is what it was before. Never throws.
  Future<bool> setTurnedOff(bool value) async {
    try {
      if (await _prefs.setBool(key, value)) return true;
    } catch (_) {
      // Handled below, like a write that answers false.
    }
    try {
      // The plugin changes its copy before it saves, so go back to what is on disk.
      await _prefs.reload();
    } catch (_) {
      // Nothing more to try: the next start reads what is on disk.
    }
    return false;
  }
}

final pushOptOutStoreProvider = Provider<PushOptOutStore>((ref) {
  return PushOptOutStore(ref.watch(sharedPreferencesProvider));
});
