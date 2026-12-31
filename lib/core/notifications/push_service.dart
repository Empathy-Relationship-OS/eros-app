import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';
import 'package:eros_app/core/network/api_client.dart';
import 'package:eros_app/core/network/api_client_provider.dart';
import 'package:eros_app/core/network/api_endpoints.dart';
import 'package:eros_app/core/notifications/messaging_client.dart';
import 'package:eros_app/core/notifications/push_opt_out_store.dart';

/// Keeps the backend's list of this device's push tokens current (RFC-006 §6.4).
///
/// The token is posted to `POST /users/me/devices` when a user is signed in ([userChanged], which
/// covers sign-in and startup) and whenever FCM refreshes it. [removeToken] takes it off the
/// account before sign-out. Every call is best-effort: a failure is logged and never thrown, as
/// push must not get in the way of signing in or out.
///
/// While notifications are turned off in App Settings ([turnOff]), no token is posted, so the
/// backend has nowhere to send a push for this device.
///
/// The token itself is never logged.
class PushService {
  PushService({
    required MessagingClient messaging,
    required ApiClient Function() apiClient,
    required String platform,
    Future<String> Function()? timeZone,
    PushOptOutStore? optOut,
    DateTime Function()? now,
    Logger? logger,
  })  : _messaging = messaging,
        _apiClient = apiClient,
        _platform = platform,
        _timeZone = timeZone,
        _optOut = optOut,
        _now = now ?? DateTime.now,
        _logger = logger ?? Logger();

  final MessagingClient _messaging;

  /// Read at call time: `apiClientProvider` builds a new client for each user.
  final ApiClient Function() _apiClient;

  /// `IOS` or `ANDROID`, as `user_devices.platform` takes it.
  final String _platform;

  /// The phone's IANA time zone, such as `Europe/London`. The backend sends the daily push by it.
  final Future<String> Function()? _timeZone;

  final DateTime Function() _now;

  /// When the token was last posted, so [resumed] doesn't post it every time.
  DateTime? _lastSynced;

  /// Whether the user turned notifications off in App Settings. Null means they can't have.
  final PushOptOutStore? _optOut;
  final Logger _logger;

  StreamSubscription<String>? _refreshSubscription;

  /// The signed-in user whose devices the token is synced to, or null. Cleared at the start of
  /// [removeToken], so a refresh that lands during sign-out isn't posted to the old account.
  String? _uid;

  /// Starts listening for token refreshes. Call once.
  void start() {
    _refreshSubscription ??= _messaging.onTokenRefresh.listen((token) {
      _logger.d('🔔 Push token refreshed');
      syncToken(token: token);
    });
  }

  /// Tells the service who is signed in, from auth state. A new user gets the token posted.
  Future<void> userChanged(String? uid) async {
    if (uid == _uid) return;
    _uid = uid;
    if (uid != null) await syncToken();
  }

  /// The app came back to the foreground. Posts the token again if it has been [_resyncAfter] since
  /// the last time, as a phone can keep the app open for weeks: the backend stops the daily push for
  /// someone it hasn't seen lately, and the phone may be in another time zone by now.
  Future<void> resumed() async {
    final last = _lastSynced;
    if (last != null && _now().difference(last) < _resyncAfter) return;
    await syncToken();
  }

  static const Duration _resyncAfter = Duration(hours: 12);

  Future<PushPermission> permissionStatus() async {
    try {
      return await _messaging.permissionStatus();
    } catch (e) {
      _logger.w('⚠️  Could not read push permission', error: e);
      return PushPermission.notDetermined;
    }
  }

  bool get isTurnedOff => _optOut?.isTurnedOff ?? false;

  /// Whether pushes reach this device: the system allows them and they aren't turned off in App
  /// Settings.
  Future<bool> isOn() async =>
      !isTurnedOff && await permissionStatus() == PushPermission.granted;

  /// Turns notifications on: shows the OS prompt (if the user hasn't answered it before), then, once
  /// granted, undoes [turnOff] and syncs the token.
  Future<PushPermission> requestPermission() async {
    try {
      final permission = await _messaging.requestPermission();
      _logger.i('🔔 Push permission: ${permission.name}');
      if (permission == PushPermission.granted) {
        await _optOut?.setTurnedOff(false);
        await syncToken();
      }
      return permission;
    } catch (e) {
      _logger.w('⚠️  Push permission request failed', error: e);
      return PushPermission.notDetermined;
    }
  }

  /// Turns notifications off for this device, whatever the system permission: takes the token off
  /// the account and deletes it. Either one stops the pushes, so this returns false, and they stay
  /// on, only if both fail or the choice can't be saved. Never throws.
  Future<bool> turnOff() async {
    // Set first, so the token FCM may mint after the delete isn't posted straight back.
    if (!(await _optOut?.setTurnedOff(true) ?? true)) return false;
    if (await _dropToken()) return true;
    await _optOut?.setTurnedOff(false);
    // The server may have removed the token even though its answer never arrived.
    unawaited(syncToken());
    return false;
  }

  /// Posts the token to `POST /users/me/devices`. Does nothing while no one is signed in, while
  /// notifications are turned off, or while the token isn't available yet (it then arrives through
  /// `onTokenRefresh`).
  Future<void> syncToken({String? token}) async {
    if (_uid == null || isTurnedOff) return;
    try {
      final current = token ?? await _messaging.getToken();
      if (current == null) {
        _logger.d('🔔 No push token yet, will sync when it arrives');
        return;
      }
      final timeZone = await _readTimeZone();
      if (_uid == null || isTurnedOff) return;
      await _apiClient().post<void>(
        ApiEndpoints.devices.register(),
        data: {'token': current, 'platform': _platform, 'timeZone': ?timeZone},
      );
      _lastSynced = _now();
      _logger.d('🔔 Push token synced');
    } catch (e) {
      _logger.w('⚠️  Push token sync failed', error: e);
    }
  }

  /// Null if the phone won't say, in which case the backend keeps the last one it was given.
  Future<String?> _readTimeZone() async {
    try {
      return await _timeZone?.call();
    } catch (e) {
      _logger.w('⚠️  Could not read the time zone', error: e);
      return null;
    }
  }

  /// Takes this device off the signed-in account: `POST /users/me/devices/remove`, then deletes
  /// the token locally so the next account gets a fresh one. Needs a valid session, so call it
  /// before Firebase sign-out. Never throws.
  Future<void> removeToken() async {
    _uid = null;
    await _dropToken();
  }

  /// Takes the token off the account and deletes it. False if neither worked. Never throws.
  Future<bool> _dropToken() async {
    var dropped = false;
    try {
      final token = await _messaging.getToken();
      if (token != null) {
        await _apiClient().post<void>(
          ApiEndpoints.devices.remove(),
          data: {'token': token},
        );
        _logger.d('🔔 Push token removed from account');
        dropped = true;
      }
    } catch (e) {
      _logger.w('⚠️  Push token removal failed', error: e);
    }
    try {
      await _messaging.deleteToken();
      dropped = true;
    } catch (e) {
      _logger.w('⚠️  Push token delete failed', error: e);
    }
    return dropped;
  }

  void dispose() {
    _refreshSubscription?.cancel();
    _refreshSubscription = null;
  }
}

/// `IOS` or `ANDROID`, the values `POST /users/me/devices` accepts.
String devicePlatform() => defaultTargetPlatform == TargetPlatform.iOS ? 'IOS' : 'ANDROID';

// Typed explicitly: it sits on a provider cycle (signOutServiceProvider reads it, and its
// apiClient closure reads apiClientProvider), which top-level inference can't follow.
final Provider<PushService> pushServiceProvider = Provider<PushService>((ref) {
  final service = PushService(
    messaging: ref.watch(messagingClientProvider),
    apiClient: () => ref.read(apiClientProvider),
    platform: devicePlatform(),
    timeZone: () async => (await FlutterTimezone.getLocalTimezone()).identifier,
    optOut: ref.watch(pushOptOutStoreProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});
