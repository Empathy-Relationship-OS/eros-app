import 'package:eros_app/core/notifications/messaging_client.dart';
import 'package:eros_app/core/notifications/push_prompt_store.dart';
import 'package:eros_app/core/notifications/push_service.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/screens/deposit_sheet.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/profile/presentation/providers/profile_creation_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/notifications/fake_messaging.dart';
import '../../safety/fake_safety_api.dart';
import 'verification_wall_harness.dart';

/// Paying the deposit is where the app first asks for notifications: the reminders to confirm the
/// date are pushes, and whoever forgets to confirm loses the deposit.
void main() {
  late SharedPreferences prefs;
  late FakeMessagingClient messaging;
  late FakeSafetyApi api;
  final date = DateDetail.fromJson(wallDateJson('AWAITING_DEPOSIT', verificationRequired: false));
  final question = find.text(DatesCopy.pushPromptReminderBody(date.partnerName));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    messaging = FakeMessagingClient();
    api = wallApi(date: wallDateJson('AWAITING_DEPOSIT', verificationRequired: false))
      ..responses['POST /dates/7/deposit'] = {
        'newBalance': '15.00',
        'bothPaid': false,
        'transitionedToRanking': false,
      };
  });

  /// Opens the sheet as the date screen does, and commits.
  Future<void> pay(WidgetTester tester) async {
    tallScreen(tester);
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...wallOverrides(api),
        sharedPreferencesProvider.overrideWithValue(prefs),
        pushServiceProvider.overrideWith(
          (ref) => PushService(messaging: messaging, apiClient: () => FakeDevicesApi(), platform: 'IOS'),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => DepositSheet(
                  dateDetail: date,
                  currentUid: 'user1',
                  agreedTimeRange: 'Fri 20 Nov, 19:00 - 21:00',
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(question, findsNothing);
    await tester.tap(find.text('Commit 5.00'));
    // Not pumpAndSettle: the button behind the question spins until it is answered.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  void expectPaidAndClosed() {
    expect(find.text(DatesCopy.depositSuccessWaiting(date.partnerName)), findsOneWidget);
    expect(find.byType(DepositSheet), findsNothing);
  }

  testWidgets('asks once the deposit is paid, then carries on', (tester) async {
    await pay(tester);
    expect(question, findsOneWidget);

    await tester.tap(find.text(DatesCopy.pushPromptTurnOn));
    await tester.pumpAndSettle();

    expect(messaging.requestPermissionCalls, 1);
    expectPaidAndClosed();
  });

  testWidgets('"Not now" carries on too, and it never asks again', (tester) async {
    await pay(tester);
    await tester.tap(find.text(DatesCopy.pushPromptLater));
    await tester.pumpAndSettle();
    expect(messaging.requestPermissionCalls, 0);
    expectPaidAndClosed();
    expect(prefs.getBool(PushPromptStore.shownKey('user1', PushPromptReason.confirmReminders)), isTrue);

    await pay(tester);
    expect(question, findsNothing);
    expectPaidAndClosed();
  });

  testWidgets('says nothing when notifications are already on', (tester) async {
    messaging.permission = PushPermission.granted;
    await pay(tester);

    expect(question, findsNothing);
    expectPaidAndClosed();
  });

  testWidgets('does not ask when the payment fails', (tester) async {
    api.responses['POST /dates/7/deposit'] = verificationRequiredError;
    await pay(tester);

    expect(question, findsNothing);
  });
}
