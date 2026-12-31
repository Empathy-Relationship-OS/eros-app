import 'package:eros_app/core/time/server_clock.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/screens/availability_picker_screen.dart';
import 'package:eros_app/features/dates/presentation/screens/date_detail_screen.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/dates/presentation/widgets/deadline_countdown.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../safety/fake_safety_api.dart';
import 'verification_wall_harness.dart';

/// The deadline to pick times: how long is left and what happens after it, for whoever still has to
/// pick and for whoever is waiting (backend #231).
void main() {
  String inHours(int hours) =>
      ServerClock.instance.now().toUtc().add(Duration(hours: hours, minutes: 30)).toIso8601String();

  Map<String, dynamic> date({String? deadline, bool? submitted, int round = 1}) => {
        ...wallDateJson('AWAITING_AVAILABILITY', verificationRequired: false),
        'availabilityRound': round,
        'availabilityDeadline': ?deadline,
        'youSubmittedTimes': ?submitted,
      };

  Future<FakeSafetyApi> pump(WidgetTester tester, Map<String, dynamic> json) async {
    final api = wallApi(date: json, status: statusJson('VERIFIED'));
    await pumpWall(tester, api, const DateDetailScreen(dateId: '7'));
    return api;
  }

  testWidgets('someone who still has to pick sees how long is left and what happens', (tester) async {
    await pump(tester, date(deadline: inHours(75), submitted: false));

    expect(find.text('3d 3h left'), findsOneWidget);
    expect(find.text(DatesCopy.availabilityDeadlineCaption), findsOneWidget);
    expect(find.text('Pick your times'), findsNWidgets(2)); // the status and the button
  });

  testWidgets('someone who has picked is told who they are waiting for, and can still change them',
      (tester) async {
    await pump(tester, date(deadline: inHours(75), submitted: true));

    expect(find.text('Waiting for Sam\'s times'), findsOneWidget);
    expect(find.text('3d 3h left'), findsOneWidget);
    expect(find.text('Your times are sent. Waiting for Sam.'), findsOneWidget);
    expect(find.text('Pick your times'), findsNothing);

    await tester.tap(find.text('Change your times'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(AvailabilityPickerScreen), findsOneWidget);
  });

  testWidgets('a second round says so, with its own time left', (tester) async {
    await pump(tester, date(deadline: inHours(47), submitted: false, round: 2));

    expect(find.text('No overlap last time. Round 2 of 2.'), findsOneWidget);
    expect(find.text('1d 23h left'), findsOneWidget);
  });

  testWidgets('refetches when the deadline passes, and shows the date is over', (tester) async {
    addTearDown(() => _moveServerClock(Duration.zero));
    final api = await pump(tester, date(deadline: inHours(1), submitted: true));
    expect(find.text('Your times are sent. Waiting for Sam.'), findsOneWidget);
    final reads = count(api, dateRequest);

    api.responses[dateRequest] = wallDateJson('EXPIRED', verificationRequired: false);
    _moveServerClock(const Duration(hours: 2));
    await tester.pump(const Duration(minutes: 1)); // the countdown's next tick
    await tester.pumpAndSettle();

    expect(count(api, dateRequest), reads + 1);
    expect(find.text('Change your times'), findsNothing);
    expect(find.text('No longer active'), findsOneWidget);
  });

  testWidgets('a backend with no deadline yet shows no countdown', (tester) async {
    await pump(tester, date());

    expect(find.byType(DeadlineCountdown), findsNothing);
    expect(find.text(DatesCopy.availabilityDeadlineCaption), findsNothing);
    expect(find.text('Pick your times'), findsNWidgets(2));
  });

  test('reads the deadline and whether the viewer has picked', () {
    final parsed = DateDetail.fromJson(date(deadline: '2026-11-22T10:15:00Z', submitted: true));

    expect(parsed.availabilityDeadline, DateTime.utc(2026, 11, 22, 10, 15));
    expect(parsed.youSubmittedTimes, isTrue);
    expect(DateDetail.fromJson(date()).youSubmittedTimes, isFalse);
  });
}

/// As if the server's next answer came from [ahead] of the phone's clock.
void _moveServerClock(Duration ahead) {
  final now = DateTime.now().toUtc();
  ServerClock.instance.updateFromHeaders(
    serverTime: now.add(ahead).toIso8601String(),
    offsetSeconds: null,
    receivedAt: now,
  );
}
