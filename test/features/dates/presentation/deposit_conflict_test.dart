import 'dart:async';

import 'package:eros_app/core/auth/auth_service.dart';
import 'package:eros_app/core/network/api_client_provider.dart';
import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/core/notifications/push_host.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/screens/deposit_sheet.dart';
import 'package:eros_app/features/dates/presentation/widgets/cancel_date_dialog.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/safety/presentation/screens/report_result_screen.dart';
import 'package:eros_app/features/safety/presentation/widgets/safety_copy.dart';
import 'package:eros_app/features/wallet/presentation/screens/purchase_tokens_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../safety/fake_safety_api.dart' as safety;
import '../../verification/fake_verification_http.dart'
    show StubHttp, StubResponse, apiClientOver, apiError, reply;
import 'verification_wall_harness.dart';

/// What the deposit sheet does with each 409 from `POST /dates/{id}/deposit`.
///
/// The answers are the backend's own bodies under a real `ApiClient`, so these cover reading the
/// code out of the body as well as what the sheet shows for it.
void main() {
  const depositPath = '/dates/7/deposit';
  const cancelPath = '/dates/7/cancel';
  const reportPath = '/dates/7/report';
  const balanceRequest = 'GET /wallet/balance';
  const backendOverlapMessage = 'This date would overlap with another date you have booked';

  final overlap = reply(409, apiError('DATE_OVERLAP', backendOverlapMessage));
  final insufficientBalance =
      reply(409, apiError('insufficient_balance', 'Insufficient balance for this operation.'));
  final unknown = reply(409, apiError('conflict', 'Date is in EXPIRED state.'));

  final dateJson = wallDateJson('AWAITING_DEPOSIT', verificationRequired: false);
  final commit = find.text('Commit 5.00');
  final cancelThisDate = find.text('Cancel this date');

  late StubHttp http;

  setUp(() {
    http = StubHttp();
    wallApi(date: dateJson)
        .responses
        .forEach((request, body) => http.responses[request] = reply(200, body));
  });

  StubResponse wallet(num balance) => reply(200, {
        'balance': balance,
        'pendingBalance': 0,
        'lifetimeSpent': 0,
        'lifetimePurchased': 20,
        'currency': 'TOKEN',
      });

  /// Opens the sheet over a screen, as the date screen does.
  Future<void> open(WidgetTester tester) async {
    tallScreen(tester);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(safety.FakeAuthService()),
        apiClientProvider.overrideWithValue(apiClientOver(http)),
        signedInUidProvider.overrideWithValue('user1'),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => DepositSheet(
                  dateDetail: DateDetail.fromJson(dateJson),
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
  }

  /// Opens the sheet and commits, with the backend answering [response].
  Future<void> commitAnd(WidgetTester tester, StubResponse response) async {
    http.responses['POST $depositPath'] = response;
    await open(tester);
    await tester.tap(commit);
    await tester.pumpAndSettle();
    expect(http.sent('POST', depositPath), hasLength(1));
  }

  group('the 409 codes', () {
    Future<Object?> failureOf(StubResponse response) {
      http.responses['POST $depositPath'] = response;
      return apiClientOver(http)
          .post<Map<String, dynamic>>(depositPath)
          .then<Object?>((_) => null, onError: (Object e) => e);
    }

    test('DATE_OVERLAP becomes DateOverlapFailure, still a ConflictException', () async {
      final failure = await failureOf(overlap);

      expect(failure, isA<DateOverlapFailure>());
      expect(failure, isA<ConflictException>());
      expect((failure as DateOverlapFailure).message, backendOverlapMessage);
    });

    test('insufficient_balance becomes InsufficientBalanceFailure, still a ConflictException',
        () async {
      final failure = await failureOf(insufficientBalance);

      expect(failure, isA<InsufficientBalanceFailure>());
      expect(failure, isA<ConflictException>());
    });

    test('any other 409 stays a plain ConflictException, whatever its message says', () async {
      for (final body in [
        apiError('conflict', 'DATE_OVERLAP'),
        {'message': 'insufficient_balance'},
        null,
      ]) {
        final failure = await failureOf(reply(409, body));

        expect(failure.runtimeType, ConflictException, reason: '$body');
      }
    });
  });

  group('DATE_OVERLAP', () {
    testWidgets('says why, and offers cancelling instead of paying again', (tester) async {
      await commitAnd(tester, overlap);

      expect(find.byType(DepositSheet), findsOneWidget);
      expect(find.text(DatesCopy.depositOverlapTitle), findsOneWidget);
      expect(find.text(DatesCopy.depositOverlapBody), findsOneWidget);
      expect(cancelThisDate, findsOneWidget);
      expect(commit, findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('cancelling from there cancels this date and closes the sheet', (tester) async {
      http.responses['POST $cancelPath'] = reply(200, {
        'dateId': 7,
        'tier': 'PRE_COMMITMENT',
        'refunds': <String, Object>{},
        'cancellationSource': 'USER',
        'cancelledAt': '2026-11-18T12:00:00Z',
      });
      await commitAnd(tester, overlap);

      await tester.tap(cancelThisDate);
      await tester.pumpAndSettle();
      expect(find.byType(CancelDateDialog), findsOneWidget);
      await tester.tap(find.text(DatesCopy.cancelConfirmButton));
      await tester.pumpAndSettle();

      expect(http.sent('POST', cancelPath), hasLength(1));
      expect(find.byType(DepositSheet), findsNothing);
    });

    testWidgets('keeping the date goes back to the message', (tester) async {
      await commitAnd(tester, overlap);

      await tester.tap(cancelThisDate);
      await tester.pumpAndSettle();
      await tester.tap(find.text(DatesCopy.cancelKeepButton));
      await tester.pumpAndSettle();

      expect(find.text(DatesCopy.depositOverlapTitle), findsOneWidget);
    });

    testWidgets('once the other date is cancelled, opening the sheet again can pay', (tester) async {
      await commitAnd(tester, overlap);

      await tester.tap(find.text(DatesCopy.depositOverlapClose));
      await tester.pumpAndSettle();
      expect(find.byType(DepositSheet), findsNothing);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(commit, findsOneWidget);
    });
  });

  /// The sheet only knows the date as it was when it opened, so it has to go once the date ends,
  /// however that happened.
  group('once the date has ended, the sheet is gone', () {
    /// The sheet, even under another screen.
    final sheet = find.byType(DepositSheet, skipOffstage: false);

    /// Opens the sheet and confirms the cancel dialog, on safety grounds if [safety].
    Future<void> cancel(WidgetTester tester, {bool safety = false}) async {
      await open(tester);
      await tester.tap(cancelThisDate);
      await tester.pumpAndSettle();
      if (safety) {
        await tester.tap(find.text(SafetyCopy.cancelNotSafe));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(DatesCopy.cancelConfirmButton));
      await tester.pumpAndSettle();
    }

    testWidgets('after a safety cancel, leaving the report result on screen', (tester) async {
      await cancel(tester, safety: true);

      expect(http.sent('POST', reportPath), hasLength(1));
      expect(find.byType(ReportResultScreen), findsOneWidget);
      expect(sheet, findsNothing);

      await tester.tap(find.text(SafetyCopy.done));
      await tester.pumpAndSettle();
      expect(find.byType(ReportResultScreen), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('when a cancel is refused because it had already ended', (tester) async {
      http.responses['POST $cancelPath'] =
          reply(409, apiError('conflict', 'Date 7 is already cancelled'));
      await cancel(tester);

      expect(sheet, findsNothing);
      expect(find.text(DatesCopy.cancelSomethingChanged), findsOneWidget);
    });

    testWidgets('when a safety cancel is refused because it had already ended', (tester) async {
      http.responses['POST $reportPath'] = reply(409, apiError('conflict'));
      await cancel(tester, safety: true);

      expect(sheet, findsNothing);
      expect(find.text(SafetyCopy.alreadyEndedOnCancel), findsOneWidget);
    });

    testWidgets('but it stays when the cancel fails for another reason', (tester) async {
      http.responses['POST $cancelPath'] = reply(400, apiError('bad_request', 'Try later'));
      await cancel(tester);

      expect(http.sent('POST', cancelPath), hasLength(1));
      expect(find.byType(CancelDateDialog), findsNothing);
      expect(sheet, findsOneWidget);
    });

    testWidgets('and it stays when the person keeps the date', (tester) async {
      await open(tester);
      await tester.tap(cancelThisDate);
      await tester.pumpAndSettle();
      await tester.tap(find.text(DatesCopy.cancelKeepButton));
      await tester.pumpAndSettle();

      expect(sheet, findsOneWidget);
    });
  });

  group('insufficient_balance', () {
    testWidgets('switches to topping up and shows the real balance', (tester) async {
      http.responses['POST $depositPath'] = insufficientBalance;
      await open(tester);
      expect(find.text(DatesCopy.depositBalanceLabel('20.0')), findsOneWidget);

      // Spent elsewhere since the sheet opened.
      http.responses['GET /wallet/balance'] = wallet(2);
      await tester.tap(commit);
      await tester.pumpAndSettle();

      expect(find.byType(DepositSheet), findsOneWidget);
      expect(find.text(DatesCopy.depositTopUpButton), findsOneWidget);
      expect(commit, findsNothing);
      expect(find.text(DatesCopy.depositBalanceLabel('2.0')), findsOneWidget);
      expect(find.byIcon(Icons.warning_rounded), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    /// Opens the sheet again with 20 on it and the next balance read still under way.
    ///
    /// Completing the result answers that read with the 20 it was sent for.
    Future<Completer<void>> openWithReadUnderWay(WidgetTester tester) async {
      await open(tester);
      Navigator.of(tester.element(find.byType(DepositSheet))).pop();
      await tester.pumpAndSettle();

      final slowRead = Completer<void>();
      http.held[balanceRequest] = [(release: slowRead.future, response: wallet(20))];
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text(DatesCopy.depositBalanceLabel('20.0')), findsOneWidget);
      return slowRead;
    }

    testWidgets('shows the balance after the refusal, not one already being read', (tester) async {
      http.responses['POST $depositPath'] = insufficientBalance;
      final slowRead = await openWithReadUnderWay(tester);

      // Spent elsewhere after that read was sent.
      http.responses[balanceRequest] = wallet(2);
      await tester.tap(commit);
      await tester.pumpAndSettle();
      slowRead.complete();
      await tester.pumpAndSettle();

      expect(find.text(DatesCopy.depositTopUpButton), findsOneWidget);
      expect(find.text(DatesCopy.depositBalanceLabel('2.0')), findsOneWidget);
    });

    testWidgets('after topping up, the sheet can commit', (tester) async {
      http.responses['GET /wallet/balance'] = wallet(2);
      await open(tester);

      await tester.tap(find.text(DatesCopy.depositTopUpButton));
      await tester.pumpAndSettle();
      expect(find.byType(PurchaseTokensScreen), findsOneWidget);
      http.responses['GET /wallet/balance'] = wallet(22);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();

      expect(find.text(DatesCopy.depositBalanceLabel('22.0')), findsOneWidget);
      expect(commit, findsOneWidget);
    });
  });

  testWidgets('any other 409 keeps the generic text and never shows the backend message',
      (tester) async {
    await commitAnd(tester, unknown);

    expect(find.byType(DepositSheet), findsNothing);
    expect(find.text(DatesCopy.cancelSomethingChanged), findsOneWidget);
    expect(find.textContaining('EXPIRED'), findsNothing);
  });
}
