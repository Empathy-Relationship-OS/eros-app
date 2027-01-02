import 'dart:async';

import 'package:eros_app/features/wallet/data/repositories/wallet_repository.dart';
import 'package:eros_app/features/wallet/domain/models/wallet_models.dart';
import 'package:eros_app/features/wallet/presentation/providers/purchase_provider.dart';
import 'package:eros_app/features/wallet/presentation/providers/wallet_provider.dart';
import 'package:eros_app/features/wallet/services/stripe_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The payment screen shows Stripe's card field, which crashes the Android app unless Stripe is
/// ready first. These run the real StripeService against a stand-in for the native SDK.
void main() {
  const channel = MethodChannel('flutter.stripe/payments', JSONMethodCodec());

  late List<String> stripeCalls;
  late bool stripeFails;
  late ProviderContainer container;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});

    stripeCalls = [];
    stripeFails = false;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      stripeCalls.add(call.method);
      if (stripeFails) throw PlatformException(code: 'error', message: 'flutter_stripe failed');
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    container = ProviderContainer(
      overrides: [walletRepositoryProvider.overrideWithValue(_UnusedWalletRepository())],
    );
    addTearDown(container.dispose);
    // Keeps the auto-disposed provider alive for the test
    container.listen(purchaseProvider, (_, _) {});
    container.read(purchaseProvider.notifier).selectPackage(TokenPackageType.values.first);
  });

  test('Stripe is ready before the purchase reaches the payment screen', () async {
    await container.read(purchaseProvider.notifier).initializePurchase();

    expect(stripeCalls, ['initialise', 'isPlatformPaySupported']);
    final state = container.read(purchaseProvider);
    expect(state.step, PurchaseFlowStep.enterPayment);
    expect(state.idempotencyKey, isNotNull);
    expect(state.errorMessage, isNull);
  });

  test('if Stripe cannot start, the user gets a message and can try again', () async {
    stripeFails = true;
    await container.read(purchaseProvider.notifier).initializePurchase();

    expect(container.read(purchaseProvider).step, isNot(PurchaseFlowStep.enterPayment));
    expect(container.read(purchaseProvider).errorMessage, 'Failed to initialize payment');

    stripeFails = false;
    await container.read(purchaseProvider.notifier).initializePurchase();

    expect(container.read(purchaseProvider).step, PurchaseFlowStep.enterPayment);
    expect(container.read(purchaseProvider).errorMessage, isNull);
  });

  group('paying with Apple Pay or Google Pay', () {
    late _FakeStripe stripe;
    late _RecordingWalletRepository wallet;

    Future<PurchaseNotifier> atPayment({String currency = 'gbp'}) async {
      stripe = _FakeStripe();
      wallet = _RecordingWalletRepository();
      container = ProviderContainer(
        overrides: [
          walletRepositoryProvider.overrideWithValue(wallet),
          stripeServiceProvider.overrideWithValue(stripe),
          walletCurrencyProvider.overrideWithValue(currency),
        ],
      );
      addTearDown(container.dispose);
      container.listen(purchaseProvider, (_, _) {});
      final notifier = container.read(purchaseProvider.notifier)
        ..selectPackage(TokenPackageType.popular)
        ..setAcceptedTerms(true);
      await notifier.initializePurchase();
      return notifier;
    }

    test('the payment screen knows whether the phone has it', () async {
      final notifier = await atPayment();

      expect(notifier.state.platformPayAvailable, isTrue);
    });

    test('the sheet asks for the pack price, and what it approved pays', () async {
      final notifier = await atPayment(currency: 'usd');

      await notifier.executePurchase(usePlatformPay: true);

      expect(stripe.sheet, (2850, 'USD'));
      expect(wallet.paymentMethodIds, ['pm_wallet']);
      expect(stripe.confirmedWith, ['pm_wallet']);
      expect(notifier.state.step, PurchaseFlowStep.completed);
    });

    test('closing the sheet buys nothing and shows no error', () async {
      final notifier = await atPayment();
      stripe.sheetError = FailureCode.Canceled;

      await notifier.executePurchase(usePlatformPay: true);

      expect(wallet.paymentMethodIds, isEmpty);
      expect(notifier.state.step, PurchaseFlowStep.enterPayment);
      expect(notifier.state.isProcessing, isFalse);
      expect(notifier.state.errorMessage, isNull);
    });

    test('if the sheet fails, the user is told and nothing is bought', () async {
      final notifier = await atPayment();
      stripe.sheetError = FailureCode.Failed;

      await notifier.executePurchase(usePlatformPay: true);

      expect(wallet.paymentMethodIds, isEmpty);
      expect(notifier.state.step, PurchaseFlowStep.failed);
      expect(notifier.state.errorMessage, isNotNull);
    });

    group('after paying', () {
      setUp(() {
        PurchaseNotifier.creditCheckInterval = Duration.zero;
        addTearDown(() {
          PurchaseNotifier.creditCheckInterval = const Duration(seconds: 1);
          PurchaseNotifier.creditWait = const Duration(seconds: 8);
          PurchaseNotifier.creditCheckFor = const Duration(minutes: 1);
        });
      });

      Future<PurchaseNotifier> atPaymentWithBalance() async {
        final notifier = await atPayment();
        await container.read(walletBalanceProvider.notifier).fetchBalance();
        return notifier;
      }

      double balance() => container.read(walletBalanceProvider).balance!.balance;

      test('waits for the new tokens before saying they were added', () async {
        final notifier = await atPaymentWithBalance();
        wallet.creditedAfterChecks = 3;

        await notifier.executePurchase(usePlatformPay: true);

        expect(balance(), 103);
        expect(notifier.state.step, PurchaseFlowStep.completed);
        expect(notifier.state.tokensArrived, isTrue);
      });

      test('tokens that never show up end the checks, and the purchase still worked', () async {
        PurchaseNotifier.creditCheckFor = const Duration(milliseconds: 20);
        final notifier = await atPaymentWithBalance();
        wallet.creditedAfterChecks = 1000000;

        await notifier.executePurchase(usePlatformPay: true);
        final checks = wallet.balanceChecks;
        await pumpEventQueue();

        expect(wallet.balanceChecks, checks);
        expect(notifier.state.step, PurchaseFlowStep.completed);
        expect(notifier.state.tokensArrived, isFalse);
      });

      test('with no balance from before paying, it does not claim they were added', () async {
        final notifier = await atPayment();

        await notifier.executePurchase(usePlatformPay: true);

        expect(notifier.state.step, PurchaseFlowStep.completed);
        expect(notifier.state.tokensArrived, isFalse);
      });

      test('a stalled connection does not hold it up, and the wallet catches up later', () async {
        PurchaseNotifier.creditWait = const Duration(milliseconds: 20);
        final notifier = await atPaymentWithBalance();
        final connection = wallet.stalled = Completer<void>();
        wallet.creditedAfterChecks = 2;

        await notifier.executePurchase(usePlatformPay: true);

        expect(notifier.state.step, PurchaseFlowStep.completed);
        expect(notifier.state.isProcessing, isFalse);
        expect(notifier.state.tokensArrived, isFalse);
        expect(balance(), 100);

        // The user leaves the payment screen, then the connection comes back
        container.invalidate(purchaseProvider);
        connection.complete();
        await pumpEventQueue();

        expect(balance(), 103);
      });
    });

    test('a card is still paid from the card field', () async {
      final notifier = await atPayment();

      await notifier.executePurchase();

      expect(stripe.sheet, isNull);
      expect(wallet.paymentMethodIds, ['pm_card']);
      expect(stripe.confirmedWith, [null]);
    });
  });
}

/// Approves or refuses the Apple Pay or Google Pay sheet, and records how the payment is confirmed.
class _FakeStripe extends StripeService {
  FailureCode? sheetError;
  (int, String)? sheet;
  final confirmedWith = <String?>[];

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> isPlatformPayAvailable() async => true;

  @override
  Future<String> createPaymentMethod() async => 'pm_card';

  @override
  Future<String> createPlatformPayPaymentMethod({
    required int amountInMinorUnits,
    required String currency,
  }) async {
    if (sheetError case final code?) {
      throw StripeException(error: LocalizedErrorMessage(code: code, message: 'sheet'));
    }
    sheet = (amountInMinorUnits, currency);
    return 'pm_wallet';
  }

  @override
  Future<PaymentIntentsStatus> confirmPayment(
    String clientSecret, {
    String? platformPayMethodId,
  }) async {
    confirmedWith.add(platformPayMethodId);
    return PaymentIntentsStatus.Succeeded;
  }
}

/// Records which payment method each purchase used.
class _RecordingWalletRepository extends _UnusedWalletRepository {
  final paymentMethodIds = <String>[];

  /// How many balance checks after paying it takes for the 3 tokens to show up
  int creditedAfterChecks = 1;
  int balanceChecks = 0;

  /// While set and not completed, balance checks get no answer
  Completer<void>? stalled;
  int _checksSincePaying = 0;

  @override
  Future<WalletBalance> getBalance() async {
    balanceChecks++;
    await stalled?.future;
    final credited = paymentMethodIds.isNotEmpty && ++_checksSincePaying >= creditedAfterChecks;
    return WalletBalance(
      balance: credited ? 103 : 100,
      pendingBalance: 0,
      lifetimeSpent: 0,
      lifetimePurchased: credited ? 3 : 0,
      currency: 'GBP',
    );
  }

  @override
  Future<PurchaseResponse> purchaseTokens({
    required TokenPackageType packageType,
    required String paymentMethodId,
    required String idempotencyKey,
    required bool acceptedTerms,
  }) async {
    paymentMethodIds.add(paymentMethodId);
    return PurchaseResponse(
      clientSecret: 'pi_1_secret_2',
      paymentIntentId: 'pi_1',
      amount: packageType.priceInMinorUnits('GBP').toDouble(),
      currency: 'gbp',
      tokenAmount: packageType.tokens.toDouble(),
      status: 'requires_confirmation',
    );
  }
}

/// Nothing is bought here, so the wallet is never called.
class _UnusedWalletRepository implements WalletRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}
