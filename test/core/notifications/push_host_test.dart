import 'package:eros_app/core/navigation/app_navigator.dart';
import 'package:eros_app/core/notifications/active_chat_provider.dart';
import 'package:eros_app/core/notifications/messaging_client.dart';
import 'package:eros_app/core/notifications/notification_router.dart';
import 'package:eros_app/core/notifications/push_banner.dart';
import 'package:eros_app/core/notifications/push_host.dart';
import 'package:eros_app/core/notifications/push_service.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/core/network/api_endpoints.dart';
import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/features/dates/data/repositories/dates_repository.dart';
import 'package:eros_app/features/dates/presentation/providers/date_detail_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/dates_list_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/dates_repository_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_messaging.dart';
import 'notification_test_app.dart';

/// Counts the reads of a date and of the list of dates.
class _FakeDatesRepository implements DatesRepository {
  int listReads = 0;
  final List<String> dateReads = [];

  @override
  Future<List<DateSummary>> fetchDates({DateListFilter? filter}) async {
    listReads++;
    return const [];
  }

  @override
  Future<DateDetail?> getDateById(String dateId) async {
    dateReads.add(dateId);
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _uid = StateProvider<String?>((ref) => 'alice');

void main() {
  late FakeMessagingClient messaging;
  late FakeDevicesApi api;
  late GlobalKey<NavigatorState> navigatorKey;
  late HomeRouteObserver observer;
  late ProviderContainer container;
  late _FakeDatesRepository dates;

  setUp(() {
    messaging = FakeMessagingClient();
    api = FakeDevicesApi();
    navigatorKey = GlobalKey<NavigatorState>();
    observer = HomeRouteObserver();
    dates = _FakeDatesRepository();
  });

  Future<void> pumpApp(WidgetTester tester, {String? uid = 'alice'}) async {
    container = ProviderContainer(overrides: [
      _uid.overrideWith((ref) => uid),
      signedInUidProvider.overrideWith((ref) => ref.watch(_uid)),
      messagingClientProvider.overrideWithValue(messaging),
      datesRepositoryProvider.overrideWithValue(dates),
      pushServiceProvider.overrideWith((ref) {
        final service = PushService(messaging: messaging, apiClient: () => api, platform: 'IOS');
        ref.onDispose(service.dispose);
        return service;
      }),
      notificationRouterProvider.overrideWith((ref) => NotificationRouter(
            navigatorKey: navigatorKey,
            isHomeInStack: observer.isHomeInStack,
            chatRouteEnabled: true,
          )),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: NotificationTestApp(
        navigatorKey: navigatorKey,
        observer: observer,
        builder: (context, child) => PushHost(child: child!),
      ),
    ));
    await tester.pumpAndSettle();
  }

  group('token sync', () {
    testWidgets('syncs at startup for a signed-in user', (tester) async {
      await pumpApp(tester);

      expect(api.posts.single.path, '/users/me/devices');
    });

    testWidgets('syncs on sign-in, not before', (tester) async {
      await pumpApp(tester, uid: null);
      expect(api.posts, isEmpty);

      container.read(_uid.notifier).state = 'alice';
      await tester.pumpAndSettle();

      expect(api.posts.single.data, {'token': 'fcm-token-1', 'platform': 'IOS'});
    });

    testWidgets('tries again on resume after a failed sync', (tester) async {
      api.error = NetworkException('offline');
      await pumpApp(tester);
      api.error = null;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(api.posts, hasLength(2));
    });

    testWidgets('syncs on token refresh', (tester) async {
      await pumpApp(tester);
      messaging.tokenRefresh.add('fcm-token-2');
      await tester.pumpAndSettle();

      expect(api.posts.last.data, {'token': 'fcm-token-2', 'platform': 'IOS'});
    });
  });

  group('tap routing', () {
    testWidgets('killed: the launching push opens its screen', (tester) async {
      messaging.initialMessage = push('chat_opened', dateId: '5');
      await pumpApp(tester);

      expect(find.text('/date-chat 5'), findsOneWidget);
    });

    testWidgets('background: a tapped push opens its screen', (tester) async {
      await pumpApp(tester);

      messaging.opened.add(push('date_cancelled', dateId: '8'));
      await tester.pumpAndSettle();

      expect(find.text('/dates/detail 8'), findsOneWidget);
    });

    testWidgets('background: an unknown type does nothing', (tester) async {
      await pumpApp(tester);

      messaging.opened.add(push('something_new'));
      await tester.pumpAndSettle();

      expect(find.text('/match'), findsOneWidget);
    });
  });

  group('foreground banner', () {
    testWidgets('shows the title and body, and a tap opens the screen', (tester) async {
      await pumpApp(tester);

      messaging.foreground.add(push('chat_message', title: 'Muse', body: 'New message from Alex'));
      await tester.pumpAndSettle();
      expect(find.text('New message from Alex'), findsOneWidget);
      // Nothing navigates until it is tapped.
      expect(find.text('/match'), findsOneWidget);

      await tester.tap(find.byType(PushBanner));
      await tester.pumpAndSettle();

      expect(find.text('/date-chat 42'), findsOneWidget);
      expect(find.byType(PushBanner), findsNothing);
    });

    testWidgets('is skipped while that chat is on screen', (tester) async {
      await pumpApp(tester);
      container.read(activeChatDateIdProvider.notifier).state = '42';

      messaging.foreground.add(push('chat_message', dateId: '42'));
      await tester.pumpAndSettle();

      expect(find.byType(PushBanner), findsNothing);
    });

    testWidgets('still shows for a different date\'s chat', (tester) async {
      await pumpApp(tester);
      container.read(activeChatDateIdProvider.notifier).state = '42';

      messaging.foreground.add(push('chat_message', dateId: '43'));
      await tester.pumpAndSettle();

      expect(find.byType(PushBanner), findsOneWidget);
    });

    testWidgets('a newer push replaces the one on show', (tester) async {
      await pumpApp(tester);

      messaging.foreground.add(push('chat_opened', body: 'Your chat with Alex is open'));
      await tester.pumpAndSettle();
      messaging.foreground.add(push('chat_message', body: 'New message from Alex'));
      await tester.pumpAndSettle();

      expect(find.byType(PushBanner), findsOneWidget);
      expect(find.text('New message from Alex'), findsOneWidget);
      expect(find.text('Your chat with Alex is open'), findsNothing);
    });

    testWidgets('hides itself after a few seconds', (tester) async {
      await pumpApp(tester);

      messaging.foreground.add(push('chat_message'));
      await tester.pumpAndSettle();
      expect(find.byType(PushBanner), findsOneWidget);

      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.byType(PushBanner), findsNothing);
    });

    testWidgets('is not shown when signed out', (tester) async {
      await pumpApp(tester, uid: null);

      messaging.foreground.add(push('chat_message'));
      await tester.pumpAndSettle();

      expect(find.byType(PushBanner), findsNothing);
    });
  });

  group('a push about a date', () {
    Future<void> openDate(WidgetTester tester) async {
      await pumpApp(tester);
      container.listen(dateDetailProvider('42'), (_, _) {});
      container.listen(activeDatesProvider, (_, _) {});
      await tester.pumpAndSettle();
      dates.dateReads.clear();
      dates.listReads = 0;
    }

    testWidgets('refetches that date and the list, in the foreground', (tester) async {
      await openDate(tester);

      messaging.foreground.add(push('date_update'));
      await tester.pumpAndSettle();

      expect(dates.dateReads, ['42']);
      expect(dates.listReads, 1);
      expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
    });

    testWidgets('refetches when tapped, as the date may already be open', (tester) async {
      await openDate(tester);

      messaging.opened.add(push('date_update'));
      await tester.pumpAndSettle();

      expect(dates.dateReads, ['42']);
      expect(find.text('/dates/detail 42'), findsOneWidget);
    });

    testWidgets('fetches nothing that is not on screen, and a message refetches nothing', (tester) async {
      await openDate(tester);

      messaging.foreground.add(push('date_update', dateId: '43'));
      await tester.pumpAndSettle();
      expect(dates.dateReads, isEmpty);

      messaging.foreground.add(push('chat_message'));
      await tester.pumpAndSettle();
      expect(dates.dateReads, isEmpty);
      expect(dates.listReads, 1);
      expect(find.byIcon(Icons.chat_bubble_outline), findsOneWidget);
    });
  });

  test('PushMessage reads the date id as a String', () {
    expect(const PushMessage(data: {'type': 'chat_message', 'dateId': 42}).dateId, '42');
  });
}
