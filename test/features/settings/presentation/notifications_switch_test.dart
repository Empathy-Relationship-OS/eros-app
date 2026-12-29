import 'dart:async';

import 'package:eros_app/core/notifications/messaging_client.dart';
import 'package:eros_app/core/notifications/push_opt_out_store.dart';
import 'package:eros_app/core/notifications/push_service.dart';
import 'package:eros_app/core/theme/app_theme.dart';
import 'package:eros_app/features/profile/domain/models/my_profile.dart';
import 'package:eros_app/features/profile/presentation/providers/my_profile_provider.dart';
import 'package:eros_app/features/profile/presentation/providers/profile_creation_provider.dart';
import 'package:eros_app/features/settings/data/services/notification_permission_service.dart';
import 'package:eros_app/features/settings/presentation/providers/app_settings_provider.dart';
import 'package:eros_app/features/settings/presentation/screens/app_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/notifications/fake_messaging.dart';

/// The phone number tile's profile, which never arrives: not what these tests are about.
class _PendingProfile extends MyProfileNotifier {
  @override
  Future<MyProfile> build() => Completer<MyProfile>().future;
}

class _FakeDeviceSettings extends NotificationPermissionService {
  int opened = 0;

  @override
  Future<bool> openAppSettingsPage() async {
    opened++;
    return true;
  }
}

void main() {
  late FakeMessagingClient messaging;
  late FakeDevicesApi api;
  late _FakeDeviceSettings deviceSettings;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    messaging = FakeMessagingClient();
    api = FakeDevicesApi(log: messaging.log);
    deviceSettings = _FakeDeviceSettings();
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final push = PushService(
      messaging: messaging,
      apiClient: () => api,
      platform: 'IOS',
      optOut: PushOptOutStore(prefs),
    );
    await push.userChanged('alice');
    api.posts.clear();
    messaging.log.clear();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        pushServiceProvider.overrideWithValue(push),
        notificationPermissionServiceProvider.overrideWithValue(deviceSettings),
        myProfileProvider.overrideWith(_PendingProfile.new),
      ],
      child: MaterialApp(theme: AppTheme.lightTheme, home: const AppSettingsScreen()),
    ));
    await tester.pump();
    await tester.pump();
  }

  bool isOn(WidgetTester tester) => tester.widget<Switch>(find.byType(Switch)).value;

  Future<void> tapSwitch(WidgetTester tester) async {
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> resume(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    await tester.pump();
  }

  const dialogTitle = 'Notification Permission Required';

  testWidgets('turning it on asks for permission and registers the device', (tester) async {
    await pump(tester);
    expect(isOn(tester), isFalse);

    await tapSwitch(tester);

    expect(messaging.requestPermissionCalls, 1);
    expect(isOn(tester), isTrue);
    expect(api.posts.single.path, '/users/me/devices');
    expect(find.text(dialogTitle), findsNothing);
  });

  testWidgets('shows on when permission was given elsewhere, such as after confirming a date',
      (tester) async {
    messaging.permission = PushPermission.granted;

    await pump(tester);

    expect(isOn(tester), isTrue);
  });

  testWidgets('turning it off takes the device off the account, and it stays off', (tester) async {
    messaging.permission = PushPermission.granted;
    await pump(tester);

    await tapSwitch(tester);

    expect(messaging.log, ['POST /users/me/devices/remove', 'deleteToken']);
    expect(isOn(tester), isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await pump(tester);
    expect(isOn(tester), isFalse);
  });

  testWidgets('says so when it cannot be turned off', (tester) async {
    messaging.permission = PushPermission.granted;
    await pump(tester);
    messaging.offline = true;

    await tapSwitch(tester);

    expect(isOn(tester), isTrue);
    expect(find.text(AppSettingsNotifier.turnOffFailed), findsOneWidget);
  });

  testWidgets('once refused, offers the device settings and follows what is chosen there',
      (tester) async {
    messaging.permissionAfterRequest = PushPermission.denied;
    await pump(tester);

    await tapSwitch(tester);
    expect(isOn(tester), isFalse);
    expect(find.text(dialogTitle), findsOneWidget);

    await tester.tap(find.text('Open Settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(deviceSettings.opened, 1);

    messaging.permission = PushPermission.granted;
    await resume(tester);

    expect(isOn(tester), isTrue);
    expect(find.text(dialogTitle), findsNothing);
  });

  testWidgets('coming back to the app does not open the dialog twice', (tester) async {
    messaging.permissionAfterRequest = PushPermission.denied;
    await pump(tester);
    await tapSwitch(tester);

    messaging.permission = PushPermission.granted;
    await resume(tester);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(dialogTitle), findsOneWidget);
  });

  testWidgets('closing the dialog by tapping outside it lets it open again', (tester) async {
    messaging.permissionAfterRequest = PushPermission.denied;
    await pump(tester);
    await tapSwitch(tester);

    await tester.tapAt(const Offset(5, 5));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(dialogTitle), findsNothing);

    await tapSwitch(tester);
    expect(find.text(dialogTitle), findsOneWidget);
  });

  testWidgets('opening the screen again shows what was changed elsewhere, such as in chat',
      (tester) async {
    messaging.permission = PushPermission.granted;
    await pump(tester);
    await tapSwitch(tester);
    expect(isOn(tester), isFalse);
    final context = tester.element(find.byType(AppSettingsScreen));
    final push = ProviderScope.containerOf(context).read(pushServiceProvider);
    final navigator = Navigator.of(context);

    navigator.pushReplacement(MaterialPageRoute<void>(builder: (_) => const Placeholder()));
    await tester.pumpAndSettle();
    await push.requestPermission();
    navigator.pushReplacement(MaterialPageRoute<void>(builder: (_) => const AppSettingsScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(isOn(tester), isTrue);
  });

  testWidgets('a slow refresh does not undo turning it off meanwhile', (tester) async {
    messaging.permission = PushPermission.granted;
    await pump(tester);
    final gate = messaging.permissionGate = Completer<void>();
    await resume(tester);

    await tapSwitch(tester);
    expect(isOn(tester), isFalse);
    gate.complete();
    await tester.pump();
    await tester.pump();

    expect(isOn(tester), isFalse);
  });
}
