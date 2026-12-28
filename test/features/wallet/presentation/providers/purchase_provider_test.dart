import 'package:eros_app/features/wallet/data/repositories/wallet_repository.dart';
import 'package:eros_app/features/wallet/domain/models/wallet_models.dart';
import 'package:eros_app/features/wallet/presentation/providers/purchase_provider.dart';
import 'package:eros_app/features/wallet/presentation/providers/wallet_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

    expect(stripeCalls, ['initialise']);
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
}

/// Nothing is bought here, so the wallet is never called.
class _UnusedWalletRepository implements WalletRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}
