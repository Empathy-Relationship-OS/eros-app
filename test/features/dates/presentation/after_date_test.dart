import 'dart:convert';
import 'dart:io';

import 'package:eros_app/core/navigation/app_navigator.dart';
import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/features/date_preferences/presentation/providers/date_preferences_prompt_providers.dart';
import 'package:eros_app/features/dates/data/models/date_review.dart';
import 'package:eros_app/features/dates/presentation/screens/date_detail_screen.dart';
import 'package:eros_app/features/dates/presentation/screens/date_history_screen.dart';
import 'package:eros_app/features/dates/presentation/screens/dates_screen.dart';
import 'package:eros_app/features/dates/presentation/widgets/after_date_prompt_card.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/profile/data/repositories/profile_repository.dart';
import 'package:eros_app/features/profile/domain/models/my_profile.dart';
import 'package:eros_app/features/profile/presentation/screens/edit/edit_phone_number_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../safety/fake_safety_api.dart';
import 'verification_wall_harness.dart';

const _mine = '+442079460101';
const _theirs = '+442079460102';
const _contactPath = '/dates/7/contact';
const _google = 'https://g.page/r/abc/review';

/// The viewer's own profile, with [phoneNumber].
class _FakeProfiles implements ProfileRepository {
  String? phoneNumber;

  @override
  Future<MyProfile> getCurrentUser() async => MyProfile.fromJson({
        ...jsonDecode(File('test/fixtures/users/get_users_me.json').readAsStringSync()) as Map<String, dynamic>,
        'phoneNumber': phoneNumber,
      });

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _contact({bool canShare = true, String? mine, String? theirs}) => {
      'canShare': canShare,
      'mine': mine == null ? null : {'phoneNumber': mine},
      'theirs': theirs == null ? null : {'phoneNumber': theirs},
      'availableUntil': '2027-02-01T12:00:00Z',
    };

Map<String, dynamic> _review({bool canReview = false, String? outcome, String? google}) =>
    {'canReview': canReview, 'outcome': outcome, 'googleReviewUrl': google};

/// "After your date": share your number, review the date, then Google, over the real repository and a
/// fake server.
void main() {
  late FakeSafetyApi api;
  late _FakeProfiles profiles;

  List<Override> overrides() =>
      [...wallOverrides(api), profileRepositoryProvider.overrideWithValue(profiles)];

  Map<String, dynamic> finished({bool youReported = false}) => {
        ...dateDetailJson(
          state: 'COMPLETED',
          cancellable: false,
          youReported: youReported,
          updatedAt: DateTime.now().toUtc().toIso8601String(),
        ),
        'venueName': 'The Ivy',
      };

  Future<void> pumpFinished(
    WidgetTester tester, {
    Object? contact,
    Object? review,
    String? number = _mine,
  }) async {
    profiles = _FakeProfiles()..phoneNumber = number;
    api = wallApi(date: finished())
      ..responses['GET $_contactPath'] = contact ?? _contact()
      ..responses['GET /dates/7/review'] = review ?? _review(canReview: true);
    tallScreen(tester);
    await tester.pumpWidget(ProviderScope(
      overrides: overrides(),
      child: const MaterialApp(home: DateDetailScreen(dateId: '7')),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pump();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, String text) => tester.getTopLeft(find.text(text)).dy;

  testWidgets('sharing comes first, then the review, then Google', (tester) async {
    await pumpFinished(tester, review: _review(outcome: 'MET', google: _google));
    final tops = [
      DatesCopy.afterDateTitle,
      DatesCopy.shareTitle,
      DatesCopy.reviewTitle,
      DatesCopy.reviewGoogleTitle('The Ivy'),
    ].map((title) => top(tester, title)).toList();
    expect(tops, [...tops]..sort());
  });

  testWidgets('Google isn\'t mentioned until they\'ve said they met', (tester) async {
    await pumpFinished(tester);
    expect(find.text(DatesCopy.shareStart), findsOneWidget);
    expect(find.text(DatesCopy.reviewStart), findsOneWidget);
    expect(find.textContaining('Google'), findsNothing);
  });

  testWidgets('shares exactly the number they were shown, after they say it\'s right', (tester) async {
    await pumpFinished(tester);
    await tapText(tester, DatesCopy.shareStart);
    expect(find.text(DatesCopy.shareConfirmTitle('Sam')), findsOneWidget);
    expect(find.textContaining('7946'), findsOneWidget);
    expect(api.sent('POST', _contactPath), isEmpty, reason: 'nothing is shared until they confirm');

    final shared = _contact(mine: _mine);
    api.responses['POST $_contactPath'] = shared;
    api.responses['GET $_contactPath'] = shared;
    await tapText(tester, DatesCopy.shareConfirm);
    expect(api.sent('POST', _contactPath).single, {'phoneNumber': _mine});
    expect(find.text(DatesCopy.shareMine('Sam')), findsOneWidget);
    expect(find.text(DatesCopy.shareStart), findsNothing);
  });

  testWidgets('"Not now" shares nothing', (tester) async {
    await pumpFinished(tester);
    await tapText(tester, DatesCopy.shareStart);
    await tapText(tester, DatesCopy.shareNotNow);
    expect(api.sent('POST', _contactPath), isEmpty);
    expect(find.text(DatesCopy.shareStart), findsOneWidget);
  });

  testWidgets('someone with no number is asked to add one first, and can back out', (tester) async {
    await pumpFinished(tester, number: null);
    await tapText(tester, DatesCopy.shareStart);
    expect(find.byType(EditPhoneNumberScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(DatesCopy.shareConfirmTitle('Sam')), findsNothing);
    expect(api.sent('POST', _contactPath), isEmpty);
  });

  testWidgets('a refused or failed share says so and can be tried again', (tester) async {
    for (final error in [const ConflictException('no'), const NetworkException('offline')]) {
      await pumpFinished(tester);
      await tapText(tester, DatesCopy.shareStart);
      api.responses['POST $_contactPath'] = error;
      await tapText(tester, DatesCopy.shareConfirm);
      expect(find.text(DatesCopy.shareFailed), findsOneWidget);
      await tapText(tester, DatesCopy.shareConfirm);
      expect(api.sent('POST', _contactPath), hasLength(2));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('stops sharing', (tester) async {
    await pumpFinished(tester, contact: _contact(mine: _mine));
    api.responses['DELETE $_contactPath'] = _contact();
    api.responses['GET $_contactPath'] = _contact();
    await tapText(tester, DatesCopy.shareStop);
    expect(api.sent('DELETE', _contactPath), hasLength(1));
    expect(find.text(DatesCopy.shareStart), findsOneWidget);
  });

  testWidgets('their number can be copied, and mine is still mine to share', (tester) async {
    Object? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'];
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await pumpFinished(tester, contact: _contact(theirs: _theirs));
    expect(find.text(DatesCopy.shareTheirs('Sam')), findsOneWidget);
    expect(find.text(DatesCopy.shareBackBody('Sam')), findsOneWidget);
    expect(find.text(DatesCopy.shareStart), findsOneWidget);
    await tester.tap(find.byTooltip(DatesCopy.shareCopy));
    await tester.pumpAndSettle();
    expect(copied, _theirs);
  });

  testWidgets('sharing isn\'t offered once they say they didn\'t meet, but a number sent still shows',
      (tester) async {
    for (final outcome in ['PARTNER_NO_SHOW', 'DID_NOT_GO']) {
      await pumpFinished(tester, review: _review(outcome: outcome));
      expect(find.text(DatesCopy.shareTitle), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await pumpFinished(tester, review: _review(outcome: outcome), contact: _contact(theirs: _theirs));
      expect(find.text(DatesCopy.shareTheirs('Sam')), findsOneWidget);
      expect(find.text(DatesCopy.shareStart), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the section goes when there\'s nothing left in it', (tester) async {
    await pumpFinished(tester, contact: _contact(canShare: false), review: _review());
    expect(find.text(DatesCopy.afterDateTitle), findsNothing);
  });

  testWidgets('everything can be reached on a small phone with large text', (tester) async {
    await pumpFinished(
      tester,
      contact: _contact(theirs: _theirs),
      review: _review(outcome: 'MET', google: _google),
    );
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(DatesCopy.reviewOnGoogle));
    await tester.pumpAndSettle();
    expect(find.text(DatesCopy.reviewOnGoogle).hitTestable(), findsOneWidget);
    await tapText(tester, DatesCopy.shareStart);
    await tester.ensureVisible(find.text(DatesCopy.shareNotNow));
    expect(tester.takeException(), isNull);
  });

  group('several dates waiting', () {
    Map<String, dynamic> row(
      int id,
      String name, {
      String state = 'COMPLETED',
      Duration ago = const Duration(days: 1),
      bool? canReview = true,
    }) =>
        {
          'dateId': id,
          'matchId': 1000 + id,
          'partnerId': 'user$id',
          'partnerName': name,
          'partnerThumbnailUrl': null,
          'state': state,
          'createdAt': '2026-10-20T10:00:00Z',
          'scheduledStart': DateTime.now().toUtc().subtract(ago).toIso8601String(),
          'venueName': 'The Ivy',
          'activityName': 'Dinner',
          'verificationRequired': false,
          'canReview': ?canReview,
        };

    final sam = row(7, 'Sam', ago: const Duration(days: 1));
    final alex = row(8, 'Alex', ago: const Duration(days: 3));
    final jo = row(9, 'Jo', ago: const Duration(days: 5));

    Future<void> pump(WidgetTester tester, List<Map<String, dynamic>> past, {Widget home = const DatesScreen()}) async {
      profiles = _FakeProfiles();
      api = wallApi(date: finished())
        ..responses['GET /dates?filter=active'] = <Object>[]
        ..responses['GET /dates?filter=cancelled'] = <Object>[]
        ..responses['GET /dates?filter=past'] = past
        ..responses['GET $_contactPath'] = _contact()
        ..responses['GET /dates/7/review'] = _review(canReview: true);
      tallScreen(tester);
      await tester.pumpWidget(ProviderScope(
        overrides: [...overrides(), showDatePreferencesCardProvider.overrideWithValue(false)],
        child: MaterialApp(
          navigatorObservers: [appPageRouteObserver],
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            builder: (_) => DateDetailScreen(dateId: settings.arguments! as String),
          ),
          home: home,
        ),
      ));
      await tester.pumpAndSettle();
    }

    Finder prompt(String name) => find.text(DatesCopy.afterDatePromptTitle(name));

    testWidgets('they stack: the latest is on top, and closing it brings up the next', (tester) async {
      await pump(tester, [jo, sam, alex]);
      final height = tester.getSize(find.byType(AfterDatePromptCard)).height;
      for (final (name, waiting) in [('Sam', 2), ('Alex', 1), ('Jo', 0)]) {
        expect(prompt(name), findsOneWidget);
        expect(find.textContaining('How was your date with'), findsOneWidget, reason: 'one at a time');
        expect(find.text(DatesCopy.afterDatePromptBody(waiting: waiting)), findsOneWidget);
        await tester.tap(find.byTooltip(DatesCopy.afterDatePromptClose));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('How was your date with'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await pump(tester, [sam]);
      expect(height - tester.getSize(find.byType(AfterDatePromptCard)).height, lessThan(20));
    });

    testWidgets('reviewing the top one brings up the next', (tester) async {
      await pump(tester, [sam, alex]);
      await tester.tap(prompt('Sam'));
      await tester.pumpAndSettle();
      await tapText(tester, DatesCopy.reviewStart);
      await tapText(tester, DatesCopy.reviewOutcome(DateOutcome.didNotGo, 'Sam'));
      final saved = _review(outcome: 'DID_NOT_GO');
      api.responses['POST /dates/7/review'] = saved;
      api.responses['GET /dates/7/review'] = saved;
      api.responses['GET /dates?filter=past'] = [row(7, 'Sam', canReview: false), alex];
      await tapText(tester, DatesCopy.reviewSend);
      await tapText(tester, DatesCopy.reviewDone);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(prompt('Sam'), findsNothing);
      expect(prompt('Alex'), findsOneWidget);
    });

    testWidgets('only asks about the last week, and only what can be reviewed', (tester) async {
      await pump(tester, [
        row(1, 'Old', ago: const Duration(days: 8)),
        row(2, 'Reviewed', canReview: false),
        row(3, 'Older server', canReview: null),
      ]);
      expect(find.textContaining('How was your date with'), findsNothing);
    });

    testWidgets('History has the latest first, like the stack', (tester) async {
      await pump(tester, [jo, alex, sam], home: const DateHistoryScreen());
      expect(top(tester, 'Sam'), lessThan(top(tester, 'Alex')));
      expect(top(tester, 'Alex'), lessThan(top(tester, 'Jo')));
    });

    testWidgets('History marks each one until it\'s reviewed, after the week too', (tester) async {
      await pump(
        tester,
        [row(7, 'Sam', ago: const Duration(days: 20)), row(8, 'Alex', canReview: false)],
        home: const DateHistoryScreen(),
      );
      expect(find.text(DatesCopy.reviewStart), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);

      await tester.tap(find.text('Sam'));
      await tester.pumpAndSettle();
      await tapText(tester, DatesCopy.reviewStart);
      await tapText(tester, DatesCopy.reviewOutcome(DateOutcome.didNotGo, 'Sam'));
      final saved = _review(outcome: 'DID_NOT_GO');
      api.responses['POST /dates/7/review'] = saved;
      api.responses['GET /dates/7/review'] = saved;
      api.responses['GET /dates?filter=past'] = [row(7, 'Sam', canReview: false), row(8, 'Alex', canReview: false)];
      await tapText(tester, DatesCopy.reviewSend);
      await tapText(tester, DatesCopy.reviewDone);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('Completed'), findsNWidgets(2));
    });
  });
}
