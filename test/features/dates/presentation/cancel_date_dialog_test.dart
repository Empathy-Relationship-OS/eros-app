import 'package:eros_app/core/time/server_clock.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/widgets/cancel_date_dialog.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../safety/fake_safety_api.dart';
import 'verification_wall_harness.dart';

/// What the cancel pop-up says a cancel costs. The backend's rule: before both have paid, everything
/// is refunded. After, whoever cancels loses their deposit and the other gets their own back.
void main() {
  Future<void> pumpDialog(WidgetTester tester, String state, Duration startsIn) async {
    final json = {
      ...dateDetailJson(
        state: state,
        scheduledStart: ServerClock.instance.now().add(startsIn).toIso8601String(),
      ),
      'tokenCost': '1.00',
    };
    tallScreen(tester);
    await tester.pumpWidget(ProviderScope(
      overrides: wallOverrides(wallApi(date: json)),
      child: MaterialApp(
        home: Scaffold(
          body: CancelDateDialog(
            dateId: '7',
            dateDetail: DateDetail.fromJson(json),
            partnerName: 'Sam',
            currentUid: 'user1',
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  const loses =
      'You\'ve both paid, so if you cancel now you lose your deposit (1 token). Sam gets theirs back.';

  testWidgets('before both have paid, nothing is lost', (tester) async {
    await pumpDialog(tester, 'AWAITING_DEPOSIT', const Duration(days: 3));

    expect(find.text(DatesCopy.cancelPreCommitmentTitle), findsOneWidget);
    expect(find.text(DatesCopy.cancelPreCommitmentBody('Sam')), findsOneWidget);
  });

  testWidgets('after both have paid, you lose yours and the other gets their own back',
      (tester) async {
    await pumpDialog(tester, 'BOOKED', const Duration(days: 3));

    expect(find.text(DatesCopy.cancelPostCommitmentTitle), findsOneWidget);
    expect(find.text(loses), findsOneWidget);
    expect(find.textContaining('goes to'), findsNothing);
  });

  testWidgets('within a day it also says it\'s a late cancellation', (tester) async {
    await pumpDialog(tester, 'BOOKED', const Duration(hours: 5));

    expect(find.text('$loses\n\n${DatesCopy.cancelLateExtra}'), findsOneWidget);
  });
}
