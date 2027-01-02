import 'dart:async';

import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/features/dates/data/models/date_review.dart';
import 'package:eros_app/features/dates/presentation/screens/date_detail_screen.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/safety/presentation/widgets/safety_copy.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../safety/fake_safety_api.dart';
import 'verification_wall_harness.dart';

const _google = 'https://g.page/r/abc/review';
const _reviewPath = '/dates/7/review';
const _launcherChannel = MethodChannel('plugins.flutter.io/url_launcher');

Map<String, dynamic> _review({bool canReview = false, String? outcome, String? google}) =>
    {'canReview': canReview, 'outcome': outcome, 'googleReviewUrl': google};

/// The review after a date, over the real repository and a fake server.
void main() {
  late FakeSafetyApi api;
  late List<String> opened;

  /// A finished date at The Ivy with Sam, whose review the server answers with [review].
  Future<void> pumpFinished(
    WidgetTester tester, {
    Object? review,
    bool youReported = false,
    String? venueName = 'The Ivy',
  }) async {
    opened = [];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_launcherChannel, (call) async {
      if (call.method == 'launch') opened.add((call.arguments as Map)['url'] as String);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_launcherChannel, null));

    api = wallApi(date: {
      ...dateDetailJson(
        state: 'COMPLETED',
        cancellable: false,
        youReported: youReported,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      ),
      'venueName': venueName,
    })
      ..responses['GET /dates/7/contact'] = const NotFoundException('no route')
      ..responses['GET $_reviewPath'] = review ?? _review(canReview: true)
      ..responses['POST $_reviewPath/google-opened'] = <String, dynamic>{};
    await pumpWall(tester, api, const DateDetailScreen(dateId: '7'));
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pump();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  /// Opens the sheet and answers the first question.
  Future<void> answer(WidgetTester tester, DateOutcome outcome) async {
    await tapText(tester, DatesCopy.reviewStart);
    await tapText(tester, DatesCopy.reviewOutcome(outcome, 'Sam'));
  }

  Future<void> stars(WidgetTester tester, String label, int count) async {
    await tester.tap(find.byTooltip('$label, $count out of 5'));
    await tester.pumpAndSettle();
  }

  Future<void> rateVenue(WidgetTester tester) async {
    await stars(tester, DatesCopy.reviewOverall, 5);
    await stars(tester, DatesCopy.reviewAtmosphere, 4);
    await stars(tester, DatesCopy.reviewValue, 3);
    await tapText(tester, DatesCopy.reviewYes);
  }

  testWidgets('asks how the date was, and never says you met', (tester) async {
    await pumpFinished(tester);

    expect(find.text(DatesCopy.reviewTitle), findsOneWidget);
    expect(find.text(DatesCopy.reviewStart), findsOneWidget);
    expect(find.textContaining('You met'), findsNothing);
  });

  testWidgets('sends the whole review, then offers the venue\'s Google page', (tester) async {
    await pumpFinished(tester);
    await answer(tester, DateOutcome.met);
    await rateVenue(tester);
    await tester.enterText(find.byType(TextField), '  Lovely corner table ');
    final saved = _review(outcome: 'MET', google: _google);
    api.responses['POST $_reviewPath'] = saved;
    api.responses['GET $_reviewPath'] = saved;
    await tapText(tester, DatesCopy.reviewSend);

    expect(api.sent('POST', _reviewPath).single, {
      'outcome': 'MET',
      'venue': {
        'overallRating': 5,
        'atmosphereRating': 4,
        'valueRating': 3,
        'wouldGoAgain': true,
        'note': 'Lovely corner table',
      },
    });

    await tapText(tester, DatesCopy.reviewOnGoogle);
    expect(opened, [_google]);
    expect(api.sent('POST', '$_reviewPath/google-opened'), hasLength(1));

    // It's still there on the date afterwards, in place of the review.
    await tapText(tester, DatesCopy.reviewDone);
    expect(find.text(DatesCopy.reviewOnGoogle), findsOneWidget);
    expect(find.text(DatesCopy.reviewStart), findsNothing);
  });

  testWidgets('the Google page opens even if the tap can\'t be counted', (tester) async {
    await pumpFinished(tester, review: _review(outcome: 'MET', google: _google));
    api.responses['POST $_reviewPath/google-opened'] = const NetworkException('offline');
    await tapText(tester, DatesCopy.reviewOnGoogle);
    expect(opened, [_google]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rating the venue can be skipped, but not half done', (tester) async {
    await pumpFinished(tester);
    await answer(tester, DateOutcome.met);
    await stars(tester, DatesCopy.reviewOverall, 2);
    await tapText(tester, DatesCopy.reviewSend);
    expect(find.text(DatesCopy.reviewVenueIncomplete), findsOneWidget);
    expect(api.sent('POST', _reviewPath), isEmpty);

    api.responses['POST $_reviewPath'] = _review(outcome: 'MET', google: _google);
    await tapText(tester, DatesCopy.reviewSkipVenue);
    expect(api.sent('POST', _reviewPath).single, {'outcome': 'MET'});
    expect(find.text(DatesCopy.reviewOnGoogle), findsOneWidget);
  });

  testWidgets('someone who was stood up is asked nothing about the venue, and told where to write',
      (tester) async {
    await pumpFinished(tester);
    await answer(tester, DateOutcome.partnerNoShow);
    expect(find.text(DatesCopy.reviewVenueQuestion('The Ivy')), findsNothing);

    final saved = _review(outcome: 'PARTNER_NO_SHOW');
    api.responses['POST $_reviewPath'] = saved;
    api.responses['GET $_reviewPath'] = saved;
    await tapText(tester, DatesCopy.reviewSend);
    expect(api.sent('POST', _reviewPath).single, {'outcome': 'PARTNER_NO_SHOW'});
    expect(find.textContaining('about your deposit, email'), findsWidgets);
    expect(find.text(DatesCopy.reviewOnGoogle), findsNothing);

    await tapText(tester, DatesCopy.reviewDone);
    expect(find.textContaining('about your deposit, email'), findsOneWidget);
    expect(find.text(SafetyCopy.report), findsOneWidget);
  });

  testWidgets('sending with nothing chosen asks for an answer', (tester) async {
    await pumpFinished(tester);
    await tapText(tester, DatesCopy.reviewStart);
    await tapText(tester, DatesCopy.reviewSend);
    expect(find.text(DatesCopy.reviewChooseOutcome), findsOneWidget);
    expect(api.sent('POST', _reviewPath), isEmpty);
  });

  testWidgets('a failed send keeps everything typed', (tester) async {
    await pumpFinished(tester);
    await answer(tester, DateOutcome.met);
    await rateVenue(tester);
    await tester.enterText(find.byType(TextField), 'Lovely');
    api.responses['POST $_reviewPath'] = const NetworkException('offline');
    await tapText(tester, DatesCopy.reviewSend);
    expect(find.text(DatesCopy.reviewFailed), findsOneWidget);
    expect(find.text('Lovely'), findsOneWidget);

    api.responses['POST $_reviewPath'] = _review(outcome: 'MET');
    await tapText(tester, DatesCopy.reviewSend);
    expect(find.text('Thanks for your review'), findsWidgets);
    expect((api.sent('POST', _reviewPath).last as Map)['venue'], containsPair('overallRating', 5));
  });

  testWidgets('a review already sent from another phone closes the sheet and shows it', (tester) async {
    await pumpFinished(tester);
    await answer(tester, DateOutcome.didNotGo);
    api.responses['POST $_reviewPath'] = const ConflictException('You\'ve already reviewed this date');
    api.responses['GET $_reviewPath'] = _review(outcome: 'MET', google: _google);
    await tapText(tester, DatesCopy.reviewSend);
    expect(find.text(DatesCopy.reviewClosed), findsOneWidget);
    expect(find.text(DatesCopy.reviewOnGoogle), findsOneWidget);
  });

  testWidgets('closing the sheet while it sends still shows the saved review on the date', (tester) async {
    await pumpFinished(tester);
    await answer(tester, DateOutcome.met);
    final saved = _review(outcome: 'MET', google: _google);
    api.gate = Completer<void>();
    api.responses['POST $_reviewPath'] = saved;
    await tester.ensureVisible(find.text(DatesCopy.reviewSkipVenue));
    await tester.tap(find.text(DatesCopy.reviewSkipVenue));
    await tester.pump();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump(const Duration(seconds: 1));

    api.responses['GET $_reviewPath'] = saved;
    api.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text(DatesCopy.reviewOnGoogle), findsOneWidget);
    expect(find.text(DatesCopy.reviewStart), findsNothing);
  });

  testWidgets('a note is measured as it is sent, blank lines included', (tester) async {
    await pumpFinished(tester);
    await answer(tester, DateOutcome.met);
    await rateVenue(tester);
    // 257 code points with the blank line, 256 without it.
    await tester.enterText(find.byType(TextField), '${'👨‍👩‍👧‍👦' * 36}\na\n\nb');
    await tapText(tester, DatesCopy.reviewSend);
    expect(api.sent('POST', _reviewPath), isEmpty);
  });

  testWidgets('no review is offered after reporting the date', (tester) async {
    await pumpFinished(tester, youReported: true);
    expect(find.text(DatesCopy.terminalBackButton), findsOneWidget);
    expect(find.text(DatesCopy.afterDateTitle), findsNothing);
    expect(find.text(DatesCopy.reviewStart), findsNothing);
    expect(api.sent('GET', _reviewPath), isEmpty);
  });

  testWidgets('a server without reviews shows a finished date as before', (tester) async {
    await pumpFinished(tester, review: const NotFoundException('no route'));
    expect(find.text(DatesCopy.afterDateTitle), findsNothing);
    expect(find.text(DatesCopy.terminalBackButton), findsOneWidget);
    expect(find.text(DatesCopy.reviewStart), findsNothing);
  });

  testWidgets('a date with no venue name leaves the venue questions out', (tester) async {
    await pumpFinished(tester, venueName: null);
    await answer(tester, DateOutcome.met);
    expect(find.text(DatesCopy.reviewOverall), findsNothing);
    expect(find.text(DatesCopy.reviewSkipVenue), findsNothing);
  });

  testWidgets('the sheet fits a small phone with large text', (tester) async {
    await pumpFinished(tester);
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await answer(tester, DateOutcome.met);
    await tester.ensureVisible(find.text(DatesCopy.reviewSkipVenue));
    expect(tester.takeException(), isNull);
  });
}
