import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/core/notifications/push_host.dart';
import 'package:eros_app/core/notifications/push_service.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/matching/data/repositories/match_repository.dart';
import 'package:eros_app/features/matching/domain/models/match_models.dart';
import 'package:eros_app/features/matching/presentation/providers/match_provider.dart';
import 'package:eros_app/features/matching/presentation/screens/last_24_hours_screen.dart';
import 'package:eros_app/features/matching/presentation/screens/public_profile_view_screen.dart';
import 'package:eros_app/features/matching/presentation/widgets/match_card_components.dart';
import 'package:eros_app/features/matching/presentation/widgets/match_carousel_v2.dart';
import 'package:eros_app/features/profile/data/repositories/profile_repository.dart';
import 'package:eros_app/features/profile/domain/models/public_profile.dart';
import 'package:eros_app/features/profile/presentation/providers/profile_creation_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/notifications/fake_messaging.dart';

UserMatchProfile _person(int matchId, String name) => UserMatchProfile(
      matchId: matchId,
      userId: 'user-$matchId',
      name: name,
      age: 30,
      servedAt: DateTime.utc(2026, 12, 30),
    );

class _FakeMatchRepository implements MatchRepository {
  MutualMatchInfo? mutual;
  ApiException? error;

  @override
  Future<DailyBatchResponse?> fetchDailyBatch() async => DailyBatchResponse(
        profiles: [_person(1, 'Sam'), _person(2, 'Alex')],
        batchNumber: 1,
        remainingBatches: 2,
      );

  @override
  Future<List<UserMatchProfile>> fetchLast24HourPasses() async => [_person(1, 'Sam')];

  @override
  Future<MutualMatchInfo?> takeMatchAction(int matchId, bool liked) async {
    if (error != null) throw error!;
    return mutual;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeProfileRepository implements ProfileRepository {
  @override
  Future<PublicProfileDTO> getPublicProfile(String userId) async =>
      PublicProfileDTO.fromJson(_profileJson(userId));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _profileJson(String userId) => {
      'userId': userId,
      'name': 'Alice',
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
        'relationshipGoals': {'intention': null, 'kidsPreference': null, 'relationshipType': null},
        'sharedInterests': <String>[],
        'qas': <Map<String, dynamic>>[],
      },
    };

void main() {
  late _FakeMatchRepository matches;
  late FakeMessagingClient messaging;
  late SharedPreferences prefs;
  final question = find.text(DatesCopy.pushPromptLikedBody('Sam'));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    matches = _FakeMatchRepository();
    messaging = FakeMessagingClient();
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        signedInUidProvider.overrideWithValue('me'),
        sharedPreferencesProvider.overrideWithValue(prefs),
        matchRepositoryProvider.overrideWithValue(matches),
        profileRepositoryProvider.overrideWithValue(_FakeProfileRepository()),
        pushServiceProvider.overrideWith(
          (ref) => PushService(messaging: messaging, apiClient: () => FakeDevicesApi(), platform: 'IOS'),
        ),
      ],
      child: MaterialApp(home: Scaffold(body: home)),
    ));
    await tester.pumpAndSettle();
  }

  /// The day's people, as the matches screen shows them.
  Future<void> pumpBatch(WidgetTester tester) async {
    await pump(tester, const _Batch());
    await tester.tap(find.text('load'));
    await tester.pumpAndSettle();
  }

  void act(WidgetTester tester, {required bool like}) {
    final buttons = tester.widget<MatchActionButtons>(find.byType(MatchActionButtons).first);
    (like ? buttons.onLike : buttons.onPass)();
  }

  testWidgets('the first like asks, naming them, and the next one does not', (tester) async {
    await pumpBatch(tester);

    act(tester, like: true);
    await tester.pumpAndSettle();
    expect(question, findsOneWidget);
    await tester.tap(find.text(DatesCopy.pushPromptTurnOn));
    await tester.pumpAndSettle();
    expect(messaging.requestPermissionCalls, 1);

    act(tester, like: true);
    await tester.pumpAndSettle();
    expect(find.text(DatesCopy.pushPromptLikedBody('Alex')), findsNothing);
  });

  testWidgets('a pass does not ask', (tester) async {
    await pumpBatch(tester);

    act(tester, like: false);
    await tester.pumpAndSettle();

    expect(question, findsNothing);
  });

  testWidgets('a like that is not saved does not ask', (tester) async {
    matches.error = const NetworkException('No connection');
    await pumpBatch(tester);

    act(tester, like: true);
    await tester.pumpAndSettle();

    expect(question, findsNothing);
  });

  testWidgets('a match shows the match, not the question', (tester) async {
    matches.mutual = MutualMatchInfo(
      matchId: 1,
      user1Id: 'me',
      user2Id: 'user-1',
      matchedAt: DateTime.utc(2026, 12, 30),
      dateId: 7,
    );
    await pumpBatch(tester);

    act(tester, like: true);
    await tester.pumpAndSettle();

    expect(find.byType(MutualMatchDialog), findsOneWidget);
    expect(question, findsNothing);
  });

  testWidgets('a like from Last 24 Hours asks', (tester) async {
    await pump(tester, const Last24HoursScreen());

    tester.widget<SingleActionButton>(find.byType(SingleActionButton).first).onPressed();
    await tester.pumpAndSettle();

    expect(question, findsOneWidget);
  });

  testWidgets('a like from their profile closes it, then asks', (tester) async {
    await pumpBatch(tester);
    tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(
          builder: (_) => const PublicProfileViewScreen(userId: 'user-1', matchId: 1),
        ));
    await tester.pumpAndSettle();

    tester
        .widget<MatchActionButtons>(find.descendant(
          of: find.byType(PublicProfileViewScreen),
          matching: find.byType(MatchActionButtons),
        ))
        .onLike();
    await tester.pumpAndSettle();

    expect(find.byType(PublicProfileViewScreen), findsNothing);
    expect(question, findsOneWidget);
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
