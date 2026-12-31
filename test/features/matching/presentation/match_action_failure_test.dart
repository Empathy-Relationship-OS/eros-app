import 'package:eros_app/core/network/api_client.dart';
import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/core/notifications/push_host.dart';
import 'package:eros_app/features/matching/data/repositories/match_repository.dart';
import 'package:eros_app/features/matching/domain/models/match_action_result.dart';
import 'package:eros_app/features/matching/domain/models/match_models.dart';
import 'package:eros_app/features/matching/presentation/providers/match_provider.dart';
import 'package:eros_app/features/matching/presentation/screens/last_24_hours_screen.dart';
import 'package:eros_app/features/matching/presentation/screens/public_profile_view_screen.dart';
import 'package:eros_app/features/matching/presentation/widgets/match_action_copy.dart';
import 'package:eros_app/features/matching/presentation/widgets/match_card_components.dart';
import 'package:eros_app/features/matching/presentation/widgets/match_carousel_v2.dart';
import 'package:eros_app/features/profile/data/repositories/profile_repository.dart';
import 'package:eros_app/features/profile/domain/models/public_profile.dart';
import 'package:eros_app/features/profile/presentation/providers/profile_creation_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

UserMatchProfile _person(int matchId, String name) => UserMatchProfile(
      matchId: matchId,
      userId: 'user-$matchId',
      name: name,
      age: 30,
      servedAt: DateTime.utc(2026, 12, 31),
    );

class _FakeMatchRepository implements MatchRepository {
  Object? error;
  final actions = <(int, bool)>[];
  List<UserMatchProfile> people = [_person(1, 'Sam'), _person(2, 'Alex')];

  @override
  Future<DailyBatchResponse?> fetchDailyBatch() async =>
      DailyBatchResponse(profiles: people, batchNumber: 1, remainingBatches: 0);

  @override
  Future<List<UserMatchProfile>> fetchLast24HourPasses() async => people;

  @override
  Future<MutualMatchInfo?> takeMatchAction(int matchId, bool liked) async {
    actions.add((matchId, liked));
    if (error != null) throw error!;
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeProfileRepository implements ProfileRepository {
  @override
  Future<PublicProfileDTO> getPublicProfile(String userId) async => PublicProfileDTO.fromJson({
        'userId': userId,
        'name': 'Sam',
        'age': 30,
        'height': 168,
        'city': 'London',
        'language': 'English',
        'education': 'University',
        'occupation': 'Engineer',
        'badges': <String>[],
        'profile': {
          'coverPhoto': null,
          'photos': <String>[],
          'bio': 'Likes long walks.',
          'hobbies': ['Hiking'],
          'traits': ['Curious'],
          'habits': {'alcoholConsumption': null, 'smokingStatus': null, 'diet': null},
          'relationshipGoals': {
            'intention': null,
            'kidsPreference': null,
            'relationshipType': null,
          },
          'sharedInterests': <String>[],
          'qas': <Map<String, dynamic>>[],
        },
      });

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Answers `PATCH /match/action/{id}` with [body].
class _FakeApiClient implements ApiClient {
  final Object? body;

  _FakeApiClient(this.body);

  @override
  dynamic noSuchMethod(Invocation invocation) => invocation.memberName == #patch
      ? Future<Map<String, dynamic>?>.value(body as Map<String, dynamic>?)
      : super.noSuchMethod(invocation);
}

const _offline = NetworkException('No connection');
const _alreadyLiked = ConflictException('You have already liked this profile.');
const _notFound = NotFoundException('Match with ID 1 not found');

void main() {
  late _FakeMatchRepository matches;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    matches = _FakeMatchRepository();
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        signedInUidProvider.overrideWithValue(null),
        sharedPreferencesProvider.overrideWithValue(prefs),
        matchRepositoryProvider.overrideWithValue(matches),
        profileRepositoryProvider.overrideWithValue(_FakeProfileRepository()),
      ],
      child: MaterialApp(home: Scaffold(body: home)),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> pumpBatch(WidgetTester tester) async {
    await pump(tester, const _Batch());
    await tester.tap(find.text('load'));
    await tester.pumpAndSettle();
  }

  Future<void> openProfile(WidgetTester tester, {bool fromLast24Hours = false}) async {
    tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(
          builder: (_) => PublicProfileViewScreen(
            userId: 'user-1',
            matchId: 1,
            isFromLast24Hours: fromLast24Hours,
          ),
        ));
    await tester.pumpAndSettle();
  }

  Future<void> tapOnCard(WidgetTester tester, {required bool like}) async {
    final buttons = tester.widget<MatchActionButtons>(find.byType(MatchActionButtons).first);
    (like ? buttons.onLike : buttons.onPass)();
    await tester.pumpAndSettle();
  }

  /// The card for [name], whatever else its heading says.
  Finder card(String name) => find.byWidgetPredicate(
      (w) => w is ProfileInfoSection && w.profile.name == name);

  String copy(MatchActionFailure failure, {bool reconsidering = false}) =>
      MatchActionCopy.failed(failure, name: 'Sam', reconsidering: reconsidering);

  test('each error becomes the right reason', () {
    expect(MatchActionFailure.from(_offline), MatchActionFailure.noConnection);
    expect(MatchActionFailure.from(_alreadyLiked), MatchActionFailure.alreadyChosen);
    expect(MatchActionFailure.from(_notFound), MatchActionFailure.gone);
    expect(MatchActionFailure.from(const ServerException('Oops')), MatchActionFailure.other);
    expect(MatchActionFailure.from(StateError('bad reply')), MatchActionFailure.other);
  });

  group('the day\'s people', () {
    for (final (error, failure) in [
      (_offline, MatchActionFailure.noConnection),
      (const ServerException('Oops'), MatchActionFailure.other),
    ]) {
      for (final like in [true, false]) {
        testWidgets('${like ? 'a like' : 'a pass'} that fails (${failure.name}) says so on the card',
            (tester) async {
          matches.error = error;
          await pumpBatch(tester);

          await tapOnCard(tester, like: like);

          expect(find.text(copy(failure)), findsOneWidget);
          expect(find.byType(SnackBar), findsNothing);
          expect(card('Sam'), findsOneWidget);
        });
      }
    }

    testWidgets('trying again clears the message and saves', (tester) async {
      matches.error = _offline;
      await pumpBatch(tester);
      await tapOnCard(tester, like: true);

      matches.error = null;
      await tapOnCard(tester, like: true);

      expect(find.text(copy(MatchActionFailure.noConnection)), findsNothing);
      expect(matches.actions, [(1, true), (1, true)]);
      expect(card('Sam'), findsNothing);
      expect(card('Alex'), findsOneWidget);
    });

    for (final (error, failure) in [
      (_alreadyLiked, MatchActionFailure.alreadyChosen),
      (_notFound, MatchActionFailure.gone),
    ]) {
      testWidgets('when trying again can\'t help (${failure.name}), they go and it says why',
          (tester) async {
        matches.error = error;
        await pumpBatch(tester);

        await tapOnCard(tester, like: true);

        expect(card('Sam'), findsNothing);
        expect(find.widgetWithText(SnackBar, copy(failure)), findsOneWidget);
      });
    }

    testWidgets('a failed like is not left behind as a loading error', (tester) async {
      matches.people = [_person(1, 'Sam')];
      matches.error = _alreadyLiked;
      await pumpBatch(tester);
      final container = ProviderScope.containerOf(tester.element(find.byType(_Batch)));

      await tapOnCard(tester, like: true);

      expect(container.read(matchBatchProvider).profiles, isEmpty);
      expect(container.read(matchBatchProvider).errorMessage, isNull);
    });
  });

  group('Last 24 Hours', () {
    Future<void> like(WidgetTester tester) async {
      tester.widget<SingleActionButton>(find.byType(SingleActionButton).first).onPressed();
      await tester.pumpAndSettle();
    }

    testWidgets('a like that fails says so on the card', (tester) async {
      matches.error = _offline;
      await pump(tester, const Last24HoursScreen());

      await like(tester);

      expect(find.text(copy(MatchActionFailure.noConnection)), findsOneWidget);
      expect(card('Sam'), findsOneWidget);
    });

    testWidgets('too late to change a pass: they go, and it is not called a loading error',
        (tester) async {
      matches.people = [_person(1, 'Sam')];
      matches.error = const ConflictException('The 24-hour reconsideration window has expired.');
      await pump(tester, const Last24HoursScreen());

      await like(tester);

      expect(find.text(copy(MatchActionFailure.alreadyChosen, reconsidering: true)), findsOneWidget);
      expect(find.text('Failed to Load'), findsNothing);
      expect(find.text('No Recent Passes'), findsOneWidget);
    });
  });

  group('their profile', () {
    Finder onProfile(Type type) =>
        find.descendant(of: find.byType(PublicProfileViewScreen), matching: find.byType(type));

    testWidgets('stays open when a like fails, and says so', (tester) async {
      matches.error = _offline;
      await pumpBatch(tester);
      await openProfile(tester);

      tester.widget<MatchActionButtons>(onProfile(MatchActionButtons)).onLike();
      await tester.pumpAndSettle();

      expect(find.byType(PublicProfileViewScreen), findsOneWidget);
      expect(find.text(copy(MatchActionFailure.noConnection)), findsOneWidget);
    });

    testWidgets('closes when trying again can\'t help, and says why', (tester) async {
      matches.error = _notFound;
      await pumpBatch(tester);
      await openProfile(tester);

      tester.widget<MatchActionButtons>(onProfile(MatchActionButtons)).onLike();
      await tester.pumpAndSettle();

      expect(find.byType(PublicProfileViewScreen), findsNothing);
      expect(find.widgetWithText(SnackBar, copy(MatchActionFailure.gone)), findsOneWidget);
    });

    testWidgets('opened from Last 24 Hours, says when a like fails', (tester) async {
      matches.error = _offline;
      await pump(tester, const Last24HoursScreen());
      await openProfile(tester, fromLast24Hours: true);

      tester.widget<SingleActionButton>(onProfile(SingleActionButton)).onPressed();
      await tester.pumpAndSettle();

      expect(find.byType(PublicProfileViewScreen), findsOneWidget);
      expect(find.text(copy(MatchActionFailure.noConnection)), findsOneWidget);
    });
  });

  group('reading the answer', () {
    const info = {
      'matchId': 1,
      'user1Id': 'me',
      'user2Id': 'user-1',
      'matchedAt': '2026-12-31T10:00:00Z',
    };

    test('a match with a date', () async {
      final match = await MatchRepository(_FakeApiClient({'mutualMatchInfo': info, 'dateId': 7}))
          .takeMatchAction(1, true);
      expect((match?.matchId, match?.dateId), (1, 7));
    });

    test('a match without a date isn\'t taken for a failure', () async {
      final match = await MatchRepository(_FakeApiClient(info)).takeMatchAction(1, true);
      expect((match?.matchId, match?.dateId), (1, null));
    });

    test('a like with no match yet', () async {
      expect(await MatchRepository(_FakeApiClient(null)).takeMatchAction(1, true), isNull);
    });
  });
}

class _Batch extends ConsumerWidget {
  const _Batch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(matchBatchProvider);
    final notifier = ref.read(matchBatchProvider.notifier);
    return Column(children: [
      TextButton(onPressed: notifier.fetchDailyBatch, child: const Text('load')),
      if (state.hasProfiles)
        Expanded(child: MatchCarouselV2(profiles: state.profiles, notifier: notifier)),
    ]);
  }
}
