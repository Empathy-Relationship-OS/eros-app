import 'dart:async';

import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/core/theme/app_theme.dart';
import 'package:eros_app/features/wallet/data/repositories/wallet_repository.dart';
import 'package:eros_app/features/wallet/domain/models/wallet_models.dart';
import 'package:eros_app/features/wallet/presentation/providers/wallet_provider.dart';
import 'package:eros_app/features/wallet/presentation/screens/wallet_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final addTokens = find.text('Add more tokens');

  Future<void> pumpWallet(
    WidgetTester tester,
    _FakeWalletRepository repository, {
    Size size = const Size(400, 800),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [walletRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(theme: AppTheme.lightTheme, home: const WalletScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> expectStaysPut(WidgetTester tester) async {
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pump(const Duration(seconds: 1));
    final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    expect(position.maxScrollExtent, 0);
    expect(position.pixels, 0);
    expect(addTokens.hitTestable(), findsOneWidget);
  }

  testWidgets('with no transactions, the balance and button can\'t be scrolled away',
      (tester) async {
    await pumpWallet(tester, _FakeWalletRepository());

    expect(find.text('No transactions yet'), findsOneWidget);
    await expectStaysPut(tester);
  });

  testWidgets('nor when the history fails to load', (tester) async {
    await pumpWallet(
      tester,
      _FakeWalletRepository(history: () async => throw const ServerException('down')),
    );

    expect(find.text('Retry'), findsOneWidget);
    await expectStaysPut(tester);
  });

  testWidgets('nor while it loads', (tester) async {
    final never = Completer<TransactionHistory>();
    await pumpWallet(tester, _FakeWalletRepository(history: () => never.future));

    expect(find.byType(CircularProgressIndicator), findsWidgets);
    await expectStaysPut(tester);
  });

  testWidgets('pulling down an empty wallet still refreshes it', (tester) async {
    final repository = _FakeWalletRepository();
    await pumpWallet(tester, repository);
    expect(repository.historyFetches, 1);

    await tester.fling(find.byType(CustomScrollView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(repository.historyFetches, 2);
  });

  testWidgets('on a small screen with large text, everything can still be reached',
      (tester) async {
    await pumpWallet(
      tester,
      _FakeWalletRepository(history: () async => throw const ServerException('down')),
      size: const Size(320, 480),
      textScale: 2,
    );

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Retry').hitTestable(), findsOneWidget);
  });
}

/// A wallet with 3 tokens, and no transactions unless [history] says otherwise.
class _FakeWalletRepository implements WalletRepository {
  _FakeWalletRepository({this.history});

  final Future<TransactionHistory> Function()? history;
  int historyFetches = 0;

  @override
  Future<WalletBalance> getBalance() async => WalletBalance(
        balance: 3,
        pendingBalance: 0,
        lifetimeSpent: 0,
        lifetimePurchased: 3,
        currency: 'GBP',
      );

  @override
  Future<TransactionHistory> getTransactions({
    required int limit,
    required int offset,
    String? type,
    List<TransactionStatus>? statuses,
  }) async {
    historyFetches++;
    return history?.call() ??
        TransactionHistory(transactions: const [], total: 0, hasMore: false);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
