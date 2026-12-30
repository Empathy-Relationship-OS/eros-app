import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eros_app/features/profile/presentation/providers/profile_creation_provider.dart';

/// Why the app is asking to turn on notifications. Each reason is asked about once, except that
/// [liked] and [timesSent] count as one: they are about the same news, so whichever comes first asks.
enum PushPromptReason {
  /// After liking someone: whether they like the user back.
  liked('push_updates_prompt_shown_'),

  /// After sending times for a date: whether one suits both, and the steps after it.
  timesSent('push_updates_prompt_shown_'),

  /// After paying a deposit: reminders to confirm the date.
  confirmReminders('push_reminder_prompt_shown_'),

  /// After confirming a date: the other person's messages (RFC-006 §6.4).
  messages('push_prompt_shown_');

  const PushPromptReason(this._keyPrefix);

  final String _keyPrefix;
}

/// Remembers, per user uid on this device, that the "Turn on notifications" prompt has been shown
/// for a [PushPromptReason], so it's shown once for each.
///
/// The key is per-user, so `SignOutService` clears it with the rest of the user's data.
class PushPromptStore {
  PushPromptStore(this._prefs);

  final SharedPreferences _prefs;

  static String shownKey(String uid, PushPromptReason reason) => '${reason._keyPrefix}$uid';

  bool hasShown(String uid, PushPromptReason reason) =>
      _prefs.getBool(shownKey(uid, reason)) ?? false;

  Future<void> markShown(String uid, PushPromptReason reason) =>
      _prefs.setBool(shownKey(uid, reason), true);
}

final pushPromptStoreProvider = Provider<PushPromptStore>((ref) {
  return PushPromptStore(ref.watch(sharedPreferencesProvider));
});
