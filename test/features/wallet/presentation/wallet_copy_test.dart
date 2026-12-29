import 'package:eros_app/features/wallet/domain/models/wallet_models.dart';
import 'package:eros_app/features/wallet/presentation/screens/wallet_info_screen.dart';
import 'package:eros_app/features/wallet/presentation/widgets/wallet_copy.dart';
import 'package:eros_app/features/wallet/presentation/providers/wallet_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('package savings', () {
    test('a single token saves nothing, and each bigger package saves more', () {
      expect(TokenPackageType.starter.savingPercent, 0);
      expect(TokenPackageType.popular.savingPercent, 5);
      expect(TokenPackageType.premium.savingPercent, 7);
      expect(TokenPackageType.mega.savingPercent, 36);
    });

    test('the best saving is the biggest package saving', () {
      expect(TokenPackageType.bestSavingPercent, TokenPackageType.mega.savingPercent);
      expect(WalletCopy.packSaving, contains('36%'));
    });
  });

  group('prices in the wallet currency', () {
    test('a pack costs the same number of dollars as pounds', () {
      expect(TokenPackageType.popular.formattedPriceIn('GBP'), '£20.00');
      expect(TokenPackageType.popular.formattedPriceIn('USD'), '\$20.00');
      expect(TokenPackageType.premium.formattedPriceIn('usd'), '\$32.50');
      expect(TokenPackageType.starter.formattedPriceIn(null), '£7.00');
    });

    test('the single-token line uses the wallet currency', () {
      expect(WalletCopy.singleTokenPrice('USD'), endsWith('A single token costs \$7.00.'));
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
      expect(find.text(WalletCopy.packSaving), findsOneWidget);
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
