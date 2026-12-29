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

  Future<void> setTurnedOff(bool value) => _prefs.setBool(key, value);
}

final pushOptOutStoreProvider = Provider<PushOptOutStore>((ref) {
  return PushOptOutStore(ref.watch(sharedPreferencesProvider));
});
