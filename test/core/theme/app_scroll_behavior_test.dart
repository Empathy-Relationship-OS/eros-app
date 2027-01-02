import 'package:eros_app/core/theme/app_scroll_behavior.dart';
import 'package:eros_app/core/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// A page a little taller than the screen, like the token purchase screen.
  Widget page({ScrollBehavior? behavior, Future<void> Function()? onRefresh}) {
    const content = SingleChildScrollView(
      physics: AlwaysScrollableScrollPhysics(),
      child: SizedBox(height: 650, width: 400, child: Text('top')),
    );
    return MaterialApp(
      theme: AppTheme.lightTheme,
      scrollBehavior: behavior,
      home: Scaffold(
        body: onRefresh == null ? content : RefreshIndicator(onRefresh: onRefresh, child: content),
      ),
    );
  }

  final stretch = find.byType(StretchingOverscrollIndicator);

  testWidgets('without it, an Android page stretches', (tester) async {
    await tester.pumpWidget(page());

    expect(stretch, findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('no page has a stretch or glow effect', (tester) async {
    await tester.pumpWidget(page(behavior: const AppScrollBehavior()));

    expect(stretch, findsNothing);
    expect(find.byType(GlowingOverscrollIndicator), findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}));

  testWidgets('a page scrolls to its end, and only iPhone goes past it', (tester) async {
    await tester.pumpWidget(page(behavior: const AppScrollBehavior()));
    final position = tester.state<ScrollableState>(find.byType(Scrollable)).position;

    final finger = await tester.startGesture(const Offset(200, 500));
    await finger.moveBy(const Offset(0, -30));
    await finger.moveBy(const Offset(0, -300));
    await tester.pump();

    expect(position.maxScrollExtent, 50);
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      expect(position.pixels, greaterThan(50));
    } else {
      expect(position.pixels, 50);
    }

    await finger.up();
    await tester.pumpAndSettle();
    expect(position.pixels, 50);
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}));

  testWidgets('pulling down still refreshes', (tester) async {
    var refreshed = 0;
    await tester.pumpWidget(
      page(behavior: const AppScrollBehavior(), onRefresh: () async => refreshed++),
    );

    await tester.fling(find.text('top'), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();

    expect(refreshed, 1);
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}));
}
