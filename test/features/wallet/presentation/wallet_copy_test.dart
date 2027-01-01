import 'package:eros_app/features/wallet/domain/models/wallet_models.dart';
import 'package:eros_app/features/wallet/presentation/screens/wallet_info_screen.dart';
import 'package:eros_app/features/wallet/presentation/widgets/wallet_copy.dart';
import 'package:eros_app/features/wallet/presentation/providers/wallet_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('package savings', () {
    for (final currency in ['GBP', 'USD']) {
      test('in $currency, one token saves nothing and each bigger package saves more', () {
        expect(TokenPackageType.starter.savingPercent(currency), 0);
        expect(TokenPackageType.popular.savingPercent(currency), 5);
        expect(TokenPackageType.premium.savingPercent(currency), 7);
      });

      test('in $currency, the best saving is the biggest package saving', () {
        expect(TokenPackageType.bestSavingPercent(currency), 7);
        expect(WalletCopy.packSaving(currency), contains('7%'));
      });
    }
  });

  group('prices in the wallet currency', () {
    test('each currency has its own prices, the same as the backend charges', () {
      List<int> prices(String? currency) =>
          [for (final package in TokenPackageType.values) package.priceInMinorUnits(currency)];
      expect(prices('GBP'), [700, 2000, 3250]);
      expect(prices('USD'), [1000, 2850, 4650]);
      expect(prices('usd'), prices('USD'));
      expect(prices(null), prices('GBP'));
    });

    test('a price shows in its own currency', () {
      expect(TokenPackageType.popular.formattedPriceIn('GBP'), '£20.00');
      expect(TokenPackageType.popular.formattedPriceIn('USD'), '\$28.50');
      expect(TokenPackageType.popular.formattedPricePerTokenIn('USD'), '\$9.50');
    });

    test('the single-token line uses the wallet currency', () {
      expect(WalletCopy.singleTokenPrice('USD'), endsWith('A single token costs \$10.00.'));
      expect(WalletCopy.singleTokenPrice('GBP'), endsWith('A single token costs £7.00.'));
    });

    testWidgets('the token explainer shows a US wallet its price in dollars', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [walletCurrencyProvider.overrideWithValue('USD')],
          child: const MaterialApp(home: WalletInfoScreen()),
        ),
      );

      expect(find.text(WalletCopy.singleTokenPrice('USD')), findsOneWidget);
      expect(find.textContaining('£'), findsNothing);
    });
  });

  group('refund wording', () {
    test('every refund line gives the same number of days', () {
      expect(WalletCopy.refundRule, contains('${WalletCopy.refundDays} days'));
      expect(WalletCopy.acceptTerms, contains(WalletCopy.refundRule));
    });

    testWidgets('the token explainer shows the shared rule and the computed saving', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [walletCurrencyProvider.overrideWithValue('GBP')],
          child: const MaterialApp(home: WalletInfoScreen()),
        ),
      );

      expect(find.text(WalletCopy.refundRule), findsOneWidget);
      expect(find.text(WalletCopy.packageRefundRule), findsOneWidget);
      expect(find.text(WalletCopy.packSaving('GBP')), findsOneWidget);
      expect(find.textContaining('32%'), findsNothing);
      // The backend's cancellation rule: who loses a deposit depends on both having paid, not on
      // how long is left, and a date can't be moved.
      expect(find.text(WalletCopy.cancelBeforeBothPaid), findsOneWidget);
      expect(find.text(WalletCopy.cancelAfterBothPaid), findsOneWidget);
      expect(find.textContaining('24 hours'), findsNothing);
      expect(find.textContaining('can reschedule'), findsNothing);
      // Cancelling costs the deposit and nothing else.
      expect(find.textContaining('frozen'), findsNothing);
      expect(find.textContaining('badges'), findsNothing);
      // Nothing gives tokens for sharing, or moves them between people.
      expect(find.textContaining('free tokens'), findsNothing);
      expect(find.textContaining('friends'), findsNothing);
      expect(find.textContaining('unless you cancel the date yourself'), findsNothing);
    });
  });
}
