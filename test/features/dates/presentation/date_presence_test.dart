import 'dart:async';

import 'package:dio/dio.dart';
import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/core/notifications/messaging_client.dart';
import 'package:eros_app/core/notifications/push_service.dart';
import 'package:eros_app/core/time/server_clock.dart';
import 'package:eros_app/core/widgets/app_button.dart';
import 'package:eros_app/features/dates/presentation/screens/date_detail_screen.dart';
import 'package:eros_app/features/dates/presentation/widgets/booking_card.dart';
import 'package:eros_app/features/dates/presentation/widgets/date_formats.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/dates/presentation/widgets/presence_panel.dart';
import 'package:eros_app/features/profile/presentation/providers/profile_creation_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/notifications/fake_messaging.dart';
import '../../safety/fake_safety_api.dart';
import 'verification_wall_harness.dart';

const _confirmRequest = 'POST /dates/7/confirm-presence';
const _presenceRequest = 'GET /dates/7/presence-status';
const _listRequest = 'GET /dates?filter=active';

/// Holds the answer to the confirmation until [answer] completes.
class _SlowConfirmApi extends FakeSafetyApi {
  _SlowConfirmApi(Map<String, Object> responses) : super(responses: responses);

  final Completer<void> answer = Completer<void>();

  @override
  Future<T> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    if (path.endsWith('/confirm-presence')) await answer.future;
    return super.post<T>(path, data: data, queryParameters: queryParameters, options: options);
  }
}

/// A booked date, seen on the real date screen: confirming attendance (eros-app #44) and the
/// booking details. Whoever doesn't confirm loses their deposit, so the button has to work there,
/// not only in a widget of its own.
void main() {
  late SharedPreferences prefs;
  late DateTime start;

  tearDown(ServerClock.instance.reset);

  setUp(() async {
    // Inside the 24 hours in which people confirm.
    start = ServerClock.instance.now().add(const Duration(hours: 20));
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Map<String, dynamic> dateJson(String state) => {
        ...dateDetailJson(state: state, scheduledStart: start.toIso8601String()),
        'verificationRequired': false,
        'venueId': 1,
        'venueName': 'The Ivy',
        'venueAddress': '1 West St',
        'venuePriceRange': {'value': 'PREMIUM', 'symbol': '£££'},
        'bookingReference': 'IVY-42',
      };

  Map<String, dynamic> presenceJson({required bool me, required bool partner}) => {
        'dateId': 7,
        'user1': {'userId': 'user1', 'confirmed': me},
        'user2': {'userId': 'user2', 'confirmed': partner},
      };

  FakeSafetyApi apiFor(String state, {bool me = false, bool partner = false, Duration? startsIn}) {
    if (startsIn != null) start = ServerClock.instance.now().add(startsIn);
    return wallApi(date: dateJson(state), status: statusJson('VERIFIED'))
      ..responses[_presenceRequest] = presenceJson(me: me, partner: partner);
  }

  /// Moves the server's clock and the timers on together.
  Future<void> passTime(WidgetTester tester, Duration duration) async {
    ServerClock.instance.updateFromHeaders(
      serverTime: ServerClock.instance.now().add(duration).toIso8601String(),
      offsetSeconds: null,
      receivedAt: DateTime.now().toUtc(),
    );
    await tester.pump(duration);
    await tester.pumpAndSettle();
  }

  Future<void> pumpDate(WidgetTester tester, FakeSafetyApi api) async {
    tallScreen(tester);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...wallOverrides(api),
        sharedPreferencesProvider.overrideWithValue(prefs),
        // Notifications already on, so the push prompt stays out of the way.
        pushServiceProvider.overrideWith(
          (ref) => PushService(
            messaging: FakeMessagingClient()..permission = PushPermission.granted,
            apiClient: () => FakeDevicesApi(),
            platform: 'IOS',
          ),
        ),
      ],
      child: const MaterialApp(home: DateDetailScreen(dateId: '7')),
    ));
    await tester.pumpAndSettle();
  }

  final button = find.widgetWithText(AppButton, DatesCopy.presenceButtonText);

  group('confirming', () {
    testWidgets('tells the server, then waits for the partner', (tester) async {
      final api = apiFor('AWAITING_PRESENCE_CONFIRMATION')
        ..responses[_confirmRequest] = presenceJson(me: true, partner: false);
      await pumpDate(tester, api);
      api.responses[_presenceRequest] = presenceJson(me: true, partner: false);

      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(count(api, _confirmRequest), 1);
      expect(button, findsNothing);
      // In the panel and the message.
      expect(find.text(DatesCopy.presenceConfirmedWaiting('Sam')), findsNWidgets(2));
      expect(find.text('Waiting for final confirmation'), findsOneWidget);
    });

    testWidgets('second shows that both have confirmed', (tester) async {
      final api = apiFor('AWAITING_PRESENCE_CONFIRMATION', partner: true)
        ..responses[_confirmRequest] = presenceJson(me: true, partner: true);
      await pumpDate(tester, api);
      expect(find.text(DatesCopy.presencePartnerConfirmed('Sam')), findsOneWidget);
      api.responses[dateRequest] = dateJson('READY');

      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(button, findsNothing);
      expect(find.text('You\'re both confirmed. See you there.'), findsOneWidget);
      expect(find.text(DatesCopy.presenceConfirmedWaiting('Sam')), findsNothing);
    });

    testWidgets('second doesn\'t say it\'s waiting when the date can\'t be reread', (tester) async {
      final api = apiFor('AWAITING_PRESENCE_CONFIRMATION')
        ..responses[_confirmRequest] = presenceJson(me: true, partner: true);
      await pumpDate(tester, api);
      api.responses[dateRequest] = const NetworkException('offline');
      api.responses[_presenceRequest] = const NetworkException('offline');

      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.text(DatesCopy.presenceConfirmedWaiting('Sam')), findsNothing);
      expect(
        find.descendant(
          of: find.byType(PresencePanel),
          matching: find.text(DatesCopy.presenceBothConfirmed),
        ),
        findsOneWidget,
      );
    });

    testWidgets('updates the Dates list even if the user has left the screen', (tester) async {
      final api = _SlowConfirmApi(apiFor('AWAITING_PRESENCE_CONFIRMATION').responses)
        ..responses[_confirmRequest] = presenceJson(me: true, partner: false);
      await pumpDate(tester, api);
      await tester.tap(button);
      await tester.pump();
      tester.state<NavigatorState>(find.byType(Navigator)).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('elsewhere'))),
          );
      await tester.pumpAndSettle();
      expect(find.byType(PresencePanel), findsNothing);
      final reads = count(api, _listRequest);

      api.answer.complete();
      await tester.pumpAndSettle();

      expect(count(api, _listRequest), reads + 1);
    });

    testWidgets('already done isn\'t asked for again', (tester) async {
      await pumpDate(tester, apiFor('AWAITING_PRESENCE_CONFIRMATION', me: true));

      expect(button, findsNothing);
      expect(find.text(DatesCopy.presenceConfirmedWaiting('Sam')), findsOneWidget);
    });

    testWidgets('says by when, and what it costs not to', (tester) async {
      await pumpDate(tester, apiFor('AWAITING_PRESENCE_CONFIRMATION'));

      final deadline = DateFormats.formatDateTime(start.subtract(const Duration(hours: 3)));
      expect(
        find.text('Confirm by $deadline. If you don\'t, the date is cancelled and you lose your '
            'deposit.'),
        findsOneWidget,
      );
    });

    // The server only leaves a date waiting this late if its table was booked after the deadline.
    // Nobody loses a deposit on that date.
    testWidgets('a table booked late is still possible, with no warning', (tester) async {
      final api = apiFor(
        'AWAITING_PRESENCE_CONFIRMATION',
        partner: true,
        startsIn: const Duration(hours: 2),
      )..responses[_confirmRequest] = presenceJson(me: true, partner: true);
      await pumpDate(tester, api);

      expect(find.text(DatesCopy.presenceAfterDeadline('Sam')), findsOneWidget);
      expect(find.text(DatesCopy.presencePartnerConfirmed('Sam')), findsOneWidget);
      expect(find.textContaining('deposit'), findsNothing);
      expect(find.text('Refreshing'), findsNothing);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(count(api, _confirmRequest), 1);
    });

    testWidgets('the status explanation has no warning for a table booked late', (tester) async {
      Future<void> openExplanation(Duration startsIn) async {
        await tester.pumpWidget(const SizedBox());
        await pumpDate(tester, apiFor('AWAITING_PRESENCE_CONFIRMATION', startsIn: startsIn));
        await tester.tap(find.byIcon(Icons.info_outline));
        await tester.pumpAndSettle();
      }

      await openExplanation(const Duration(hours: 20));
      expect(find.text('Final check. ${DatesCopy.presenceRule}'), findsOneWidget);

      await openExplanation(const Duration(hours: 2));
      expect(find.text('Final check. ${DatesCopy.presenceAfterDeadlineExplanation}'), findsOneWidget);
      expect(find.textContaining('deposit'), findsNothing);
    });

    testWidgets('someone who has confirmed isn\'t asked to again by the status explanation',
        (tester) async {
      await pumpDate(
        tester,
        apiFor('AWAITING_PRESENCE_CONFIRMATION', me: true, startsIn: const Duration(hours: 2)),
      );
      await tester.tap(find.byIcon(Icons.info_outline));
      await tester.pumpAndSettle();

      expect(
        find.text('Final check. You can message each other once you\'ve both confirmed.'),
        findsOneWidget,
      );
    });

    testWidgets('the warning goes once the deadline passes, and a failed refresh is tried again',
        (tester) async {
      final api = apiFor(
        'AWAITING_PRESENCE_CONFIRMATION',
        startsIn: const Duration(hours: 3, seconds: 30),
      );
      await pumpDate(tester, api);
      expect(find.textContaining('you lose your deposit'), findsOneWidget);

      api.responses[dateRequest] = const NetworkException('offline');
      await passTime(tester, const Duration(minutes: 1));
      expect(find.textContaining('you lose your deposit'), findsNothing);
      expect(find.text(DatesCopy.presenceAfterDeadline('Sam')), findsOneWidget);

      api.responses[dateRequest] = dateJson('CANCELLED');
      await passTime(tester, const Duration(minutes: 1));
      expect(find.text(DatesCopy.cancelledHeading), findsOneWidget);
    });

    testWidgets('is still possible when the status can\'t be read', (tester) async {
      final api = apiFor('AWAITING_PRESENCE_CONFIRMATION')
        ..responses[_presenceRequest] = const NetworkException('offline')
        ..responses[_confirmRequest] = presenceJson(me: true, partner: false);
      await pumpDate(tester, api);

      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(count(api, _confirmRequest), 1);
      expect(button, findsNothing);
    });

    testWidgets('offline says so, and can be tried again', (tester) async {
      final api = apiFor('AWAITING_PRESENCE_CONFIRMATION')
        ..responses[_confirmRequest] = const NetworkException('offline');
      await pumpDate(tester, api);

      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.text(DatesCopy.errorConnection), findsOneWidget);
      expect(tester.widget<AppButton>(button).loading, isFalse);
    });

    testWidgets('first, then the partner misses the deadline: the open screen shows it',
        (tester) async {
      final api = apiFor(
        'AWAITING_PRESENCE_CONFIRMATION',
        me: true,
        startsIn: const Duration(hours: 3, seconds: 30),
      );
      await pumpDate(tester, api);
      final reads = count(api, dateRequest);
      api.responses[dateRequest] = dateJson('CANCELLED');

      await tester.pump(const Duration(seconds: 20));
      expect(count(api, dateRequest), reads);
      await passTime(tester, const Duration(minutes: 1));

      expect(find.text(DatesCopy.cancelledHeading), findsOneWidget);
    });

    testWidgets('too late shows where the date is now', (tester) async {
      final api = apiFor('AWAITING_PRESENCE_CONFIRMATION')
        ..responses[_confirmRequest] = const ConflictException('Date is in CANCELLED state.');
      await pumpDate(tester, api);
      api.responses[dateRequest] = dateJson('CANCELLED');

      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.text(DatesCopy.cancelledHeading), findsOneWidget);
      expect(button, findsNothing);
      expect(find.textContaining('CANCELLED state'), findsNothing);
    });
  });

  group('the booking', () {
    testWidgets('shows the address, reference and when confirming opens', (tester) async {
      await pumpDate(tester, apiFor('BOOKED'));

      expect(find.text('1 West St'), findsOneWidget);
      expect(find.text('Booking ref IVY-42'), findsOneWidget);
      expect(find.text(DatesCopy.bookingDirections), findsOneWidget);
      expect(find.text(DatesCopy.bookingAddToCalendar), findsOneWidget);
      expect(find.text(DatesCopy.bookedPill), findsOneWidget);
      final opens = DateFormats.formatDateTime(start.subtract(const Duration(hours: 24)));
      expect(find.text('You can confirm you\'re coming from $opens.'), findsOneWidget);
      expect(button, findsNothing);
      // Once, not in the header as well.
      expect(find.text('£££'), findsOneWidget);
    });

    testWidgets('left open, gets the button when confirming opens, even after a failed refresh',
        (tester) async {
      final api = apiFor('BOOKED', startsIn: const Duration(hours: 24, seconds: 30));
      await pumpDate(tester, api);
      api.responses[dateRequest] = const NetworkException('offline');
      await passTime(tester, const Duration(minutes: 1));
      expect(button, findsNothing);
      expect(find.text(DatesCopy.bookedPill), findsOneWidget);

      api.responses[dateRequest] = dateJson('AWAITING_PRESENCE_CONFIRMATION');
      await passTime(tester, const Duration(minutes: 1));

      expect(button, findsOneWidget);
    });

    testWidgets('stays on screen while confirming and once both have', (tester) async {
      for (final state in ['AWAITING_PRESENCE_CONFIRMATION', 'READY']) {
        await tester.pumpWidget(const SizedBox());
        await pumpDate(tester, apiFor(state));

        expect(find.text('1 West St'), findsOneWidget, reason: state);
        expect(find.text('Booking ref IVY-42'), findsOneWidget, reason: state);
      }
    });

    testWidgets('offers no directions before the table is booked', (tester) async {
      await pumpDate(tester, apiFor('VENUE_ASSIGNED'));

      expect(find.text(DatesCopy.bookingConfirmingCaption), findsOneWidget);
      expect(find.text(DatesCopy.bookingDirections), findsNothing);
      expect(find.text('Booking ref IVY-42'), findsNothing);
    });

    testWidgets('isn\'t shown before there\'s a venue, or after the date', (tester) async {
      for (final state in ['AWAITING_DEPOSIT', 'CANCELLED']) {
        await tester.pumpWidget(const SizedBox());
        await pumpDate(tester, apiFor(state));

        expect(find.byType(BookingCard), findsNothing, reason: state);
      }
    });

    for (final (platform, host) in [
      (TargetPlatform.iOS, 'maps.apple.com'),
      (TargetPlatform.android, 'www.google.com'),
    ]) {
      testWidgets('opens directions in $host on ${platform.name}', (tester) async {
        const channel = MethodChannel('plugins.flutter.io/url_launcher');
        final messenger = tester.binding.defaultBinaryMessenger;
        final launched = <Uri>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          // As Android 11+ answers for https with no <queries> entry.
          if (call.method != 'launch') return false;
          launched.add(Uri.parse((call.arguments as Map)['url'] as String));
          return true;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        await pumpDate(tester, apiFor('BOOKED'));

        await tester.tap(find.text(DatesCopy.bookingDirections));
        await tester.pumpAndSettle();

        expect(launched.single.host, host);
        expect(launched.single.queryParameters.values, contains('The Ivy 1 West St'));
      }, variant: TargetPlatformVariant.only(platform));
    }
  });
}
