import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/core/notifications/messaging_client.dart';
import 'package:eros_app/core/notifications/push_opt_out_store.dart';
import 'package:eros_app/core/notifications/push_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_messaging.dart';

void main() {
  late FakeMessagingClient messaging;
  late FakeDevicesApi api;
  late PushService service;

  setUp(() {
    messaging = FakeMessagingClient();
    api = FakeDevicesApi(log: messaging.log);
    service = PushService(messaging: messaging, apiClient: () => api, platform: 'IOS')..start();
  });

  tearDown(() => service.dispose());

  group('syncToken', () {
    test('posts the token and platform on sign-in (and at startup for a signed-in user)', () async {
      await service.userChanged('alice');

      expect(api.posts, hasLength(1));
      expect(api.posts.single.path, '/users/me/devices');
      expect(api.posts.single.data, {'token': 'fcm-token-1', 'platform': 'IOS'});
    });

    test('posts nothing while signed out', () async {
      await service.userChanged(null);
      await service.syncToken();

      expect(api.posts, isEmpty);
    });

    test('the same user again does not post twice', () async {
      await service.userChanged('alice');
      await service.userChanged('alice');

      expect(api.posts, hasLength(1));
    });

    test('a new user gets the token posted again', () async {
      await service.userChanged('alice');
      await service.userChanged(null);
      await service.userChanged('bob');

      expect(api.posts, hasLength(2));
    });

    test('posts the new token on refresh', () async {
      await service.userChanged('alice');
      messaging.tokenRefresh.add('fcm-token-2');
      await pumpEventQueue();

      expect(api.posts.last.data, {'token': 'fcm-token-2', 'platform': 'IOS'});
    });

    test('a refresh while signed out is not posted', () async {
      messaging.tokenRefresh.add('fcm-token-2');
      await pumpEventQueue();

      expect(api.posts, isEmpty);
    });

    test('no token yet (iOS before APNs) posts nothing, and the token posts when it arrives', () async {
      messaging.token = null;
      await service.userChanged('alice');
      expect(api.posts, isEmpty);

      messaging.tokenRefresh.add('fcm-token-late');
      await pumpEventQueue();

      expect(api.posts.single.data, {'token': 'fcm-token-late', 'platform': 'IOS'});
    });

    test('a failed post is swallowed', () async {
      api.error = ServerException('down');

      await expectLater(service.userChanged('alice'), completes);
    });
  });

  group('time zone', () {
    Future<void> signInWith(Future<String> Function() timeZone) async {
      service.dispose();
      service = PushService(
        messaging: messaging,
        apiClient: () => api,
        platform: 'IOS',
        timeZone: timeZone,
      );
      await service.userChanged('alice');
    }

    test('goes with the token', () async {
      await signInWith(() async => 'Europe/London');

      expect(api.posts.single.data,
          {'token': 'fcm-token-1', 'platform': 'IOS', 'timeZone': 'Europe/London'});
    });

    test('is left out when the phone cannot say, and the token still posts', () async {
      await signInWith(() async => throw StateError('no such method'));

      expect(api.posts.single.data, {'token': 'fcm-token-1', 'platform': 'IOS'});
    });
  });

  group('resumed', () {
    late DateTime now;
    late String zone;

    setUp(() {
      now = DateTime(2026, 12, 30, 9);
      zone = 'Europe/London';
      service.dispose();
      service = PushService(
        messaging: messaging,
        apiClient: () => api,
        platform: 'IOS',
        timeZone: () async => zone,
        now: () => now,
      );
    });

    test('posts again after 12 hours, with where the phone is now', () async {
      await service.userChanged('alice');
      now = now.add(const Duration(hours: 11, minutes: 59));
      await service.resumed();
      expect(api.posts, hasLength(1));

      now = now.add(const Duration(minutes: 1));
      zone = 'America/Chicago';
      await service.resumed();
      await service.resumed();

      expect(api.posts, hasLength(2));
      expect(api.posts.last.data['timeZone'], 'America/Chicago');
    });

    test('tries again at once if the last post failed', () async {
      api.error = ServerException('down');
      await service.userChanged('alice');
      api.error = null;

      await service.resumed();

      expect(api.posts, hasLength(2));
    });

    test('posts nothing while signed out', () async {
      await service.resumed();

      expect(api.posts, isEmpty);
    });
  });

  group('removeToken', () {
    test('posts the token to /remove, then deletes it locally', () async {
      await service.userChanged('alice');
      messaging.log.clear();

      await service.removeToken();

      expect(api.posts.last.path, '/users/me/devices/remove');
      expect(api.posts.last.data, {'token': 'fcm-token-1'});
      expect(messaging.log, ['POST /users/me/devices/remove', 'deleteToken']);
    });

    test('still deletes the token locally when the post fails, and never throws', () async {
      await service.userChanged('alice');
      api.error = NetworkException('offline');
      messaging.log.clear();

      await expectLater(service.removeToken(), completes);

      expect(messaging.log, ['POST /users/me/devices/remove', 'deleteToken']);
    });

    test('a refresh during sign-out is not posted to the old account', () async {
      await service.userChanged('alice');
      await service.removeToken();
      api.posts.clear();

      messaging.tokenRefresh.add('fcm-token-2');
      await pumpEventQueue();

      expect(api.posts, isEmpty);
    });
  });

  group('requestPermission', () {
    test('syncs the token once granted', () async {
      await service.userChanged('alice');
      api.posts.clear();

      expect(await service.requestPermission(), PushPermission.granted);
      expect(messaging.requestPermissionCalls, 1);
      expect(api.posts.single.path, '/users/me/devices');
    });

    test('does not sync when denied', () async {
      await service.userChanged('alice');
      api.posts.clear();
      messaging.permissionAfterRequest = PushPermission.denied;

      expect(await service.requestPermission(), PushPermission.denied);
      expect(api.posts, isEmpty);
    });
  });

  group('turned off in App Settings', () {
    late PushOptOutStore optOut;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      optOut = PushOptOutStore(await SharedPreferences.getInstance());
      service.dispose();
      service = PushService(
        messaging: messaging,
        apiClient: () => api,
        platform: 'IOS',
        optOut: optOut,
      )..start();
      messaging.permission = PushPermission.granted;
      await service.userChanged('alice');
      api.posts.clear();
      messaging.log.clear();
    });

    test('takes the token off the account and deletes it', () async {
      expect(await service.isOn(), isTrue);

      expect(await service.turnOff(), isTrue);

      expect(messaging.log, ['POST /users/me/devices/remove', 'deleteToken']);
      expect(await service.isOn(), isFalse);
    });

    test('a token FCM mints afterwards is not posted, nor is one at the next sign-in', () async {
      await service.turnOff();
      api.posts.clear();

      messaging.token = 'fcm-token-2';
      messaging.tokenRefresh.add('fcm-token-2');
      await pumpEventQueue();
      await service.userChanged(null);
      await service.userChanged('bob');

      expect(api.posts, isEmpty);
    });

    test('turning them on again posts a token', () async {
      await service.turnOff();
      api.posts.clear();
      messaging.token = 'fcm-token-2';

      expect(await service.requestPermission(), PushPermission.granted);

      expect(api.posts.single.data, {'token': 'fcm-token-2', 'platform': 'IOS'});
      expect(await service.isOn(), isTrue);
    });

    test('a refused permission leaves them off', () async {
      await service.turnOff();
      api.posts.clear();
      messaging
        ..token = 'fcm-token-2'
        ..permissionAfterRequest = PushPermission.denied;

      await service.requestPermission();

      expect(service.isTurnedOff, isTrue);
      expect(api.posts, isEmpty);
    });

    test('deleting the token is enough when the backend call fails', () async {
      api.error = ServerException('down');

      expect(await service.turnOff(), isTrue);
      expect(service.isTurnedOff, isTrue);
    });

    test('stays on when neither works', () async {
      messaging.offline = true;

      expect(await service.turnOff(), isFalse);
      expect(service.isTurnedOff, isFalse);
    });

    test('having no token yet does not count as taking it off', () async {
      messaging
        ..token = null
        ..deleteFails = true;

      expect(await service.turnOff(), isFalse);
    });

    test('when it fails, registers again in case the server had removed the token', () async {
      messaging.deleteFails = true;
      api.error = ServerException('timed out');

      expect(await service.turnOff(), isFalse);
      await pumpEventQueue();

      expect(api.posts.map((p) => p.path), ['/users/me/devices/remove', '/users/me/devices']);
    });

    for (final throws in [false, true]) {
      test('stays on, and touches nothing, when it cannot be saved (throws: $throws)', () async {
        final broken = PushService(
          messaging: messaging,
          apiClient: () => api,
          platform: 'IOS',
          optOut: PushOptOutStore(_BrokenPrefs(throws: throws)),
        );
        addTearDown(broken.dispose);

        expect(await broken.turnOff(), isFalse);

        expect(broken.isTurnedOff, isFalse);
        expect(messaging.log, isEmpty);
      });
    }
  });
}

/// Preferences that can't be saved. Like the plugin, it changes its own copy before it tries.
class _BrokenPrefs implements SharedPreferences {
  _BrokenPrefs({required this.throws});

  final bool throws;
  final Map<String, bool> _copy = {};

  @override
  bool? getBool(String key) => _copy[key];

  @override
  Future<bool> setBool(String key, bool value) async {
    _copy[key] = value;
    if (throws) throw StateError('disk full');
    return false;
  }

  @override
  Future<void> reload() async => _copy.clear();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
