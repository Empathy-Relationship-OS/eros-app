import 'package:eros_app/core/navigation/app_navigator.dart';
import 'package:eros_app/features/date_preferences/presentation/providers/date_preferences_prompt_providers.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/screens/dates_screen.dart';
import 'package:eros_app/features/dates/presentation/widgets/date_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'verification_wall_harness.dart';

/// The Dates list says whose turn it is: what's left for the viewer to do, or that they're waiting
/// for the other person, and it keeps up with what they do on a date.
void main() {
  Map<String, dynamic> row(String state, {bool? waitingForPartner}) => {
        'dateId': 7,
        'matchId': 1007,
        'partnerId': 'user2',
        'partnerName': 'Sam',
        'partnerThumbnailUrl': null,
        'state': state,
        'createdAt': '2026-10-20T10:00:00Z',
        'scheduledStart': null,
        'venueName': null,
        'activityName': 'Dinner',
        'verificationRequired': false,
        'waitingForPartner': ?waitingForPartner,
      };

  const steps = [
    ('AWAITING_AVAILABILITY', 'Pick your times', 'Waiting for Sam\'s times'),
    ('AWAITING_DEPOSIT', 'Commit with deposit', 'Waiting for Sam to commit'),
    ('AWAITING_VENUE_RANKING', 'Rank venues', 'Waiting for Sam\'s picks'),
    (
      'AWAITING_PRESENCE_CONFIRMATION',
      'Confirm you\'re coming',
      'Waiting for final confirmation',
    ),
  ];

  group('card', () {
    late int opened;
    late int acted;

    Future<void> pumpCard(WidgetTester tester, Map<String, dynamic> json) {
      opened = 0;
      acted = 0;
      return tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DateCard(
            date: DateSummary.fromJson(json),
            currentUserId: 'user1',
            onTap: () => opened++,
            onActionTap: () => acted++,
          ),
        ),
      ));
    }

    for (final (state, todo, waiting) in steps) {
      testWidgets('$state: asks the viewer, and the tap goes to the step', (tester) async {
        await pumpCard(tester, row(state, waitingForPartner: false));

        expect(find.text(waiting), findsNothing);
        await tester.tap(find.text(todo));
        expect((opened, acted), (0, 1));
      });

      testWidgets('$state: once done, waits, and the tap opens the date', (tester) async {
        await pumpCard(tester, row(state, waitingForPartner: true));

        expect(find.text(todo), findsNothing);
        await tester.tap(find.text(waiting));
        expect((opened, acted), (1, 0));
      });
    }

    testWidgets('a backend that doesn\'t say whose turn it is: asks, as before', (tester) async {
      await pumpCard(tester, row('AWAITING_DEPOSIT'));
      expect(find.text('Commit with deposit'), findsOneWidget);
    });
  });

  testWidgets('the list is read again when a date or sheet over it closes', (tester) async {
    tallScreen(tester);
    final api = wallApi(date: wallDateJson('AWAITING_DEPOSIT', verificationRequired: false))
      ..responses['GET /dates?filter=active'] = [row('AWAITING_DEPOSIT', waitingForPartner: false)];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...wallOverrides(api),
        showDatePreferencesCardProvider.overrideWithValue(false),
      ],
      child: MaterialApp(
        navigatorKey: appNavigatorKey,
        navigatorObservers: [appPageRouteObserver],
        home: const DatesScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Commit with deposit'), findsOneWidget);

    // They pay on the screen over the list.
    api.responses['GET /dates?filter=active'] = [row('AWAITING_DEPOSIT', waitingForPartner: true)];
    appNavigatorKey.currentState!
        .push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('the date'))));
    await tester.pumpAndSettle();
    appNavigatorKey.currentState!.pop();
    await tester.pumpAndSettle();

    expect(find.text('Waiting for Sam to commit'), findsOneWidget);
    expect(find.text('Commit with deposit'), findsNothing);
  });
}
