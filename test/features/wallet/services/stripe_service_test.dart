import 'package:eros_app/features/wallet/services/stripe_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:flutter_test/flutter_test.dart';

const _clientSecret = 'pi_1_secret_2';

/// Runs StripeService against a stand-in for the native SDK.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter.stripe/payments', JSONMethodCodec());

  late List<MethodCall> calls;
  late String intentStatus;

  Map<String, dynamic> intent(String status) => {
        'paymentIntent': {
          'id': 'pi_1',
          'amount': 700,
          'created': '0',
          'currency': 'gbp',
          'status': status,
          'clientSecret': _clientSecret,
          'livemode': false,
          'captureMethod': 'Automatic',
          'confirmationMethod': 'Automatic',
        },
      };

  setUp(() {
    calls = [];
    Stripe.publishableKey = 'pk_test_1';
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'retrievePaymentIntent' => intent(intentStatus),
        'confirmPayment' => intent('Succeeded'),
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  });

  Iterable<MethodCall> confirmations() => calls.where((call) => call.method == 'confirmPayment');

  test('a new payment is confirmed with the card in the card field', () async {
    intentStatus = 'RequiresConfirmation';

    expect(await StripeService().confirmPayment(_clientSecret), PaymentIntentsStatus.Succeeded);
    expect(confirmations(), hasLength(1));
  });

  test('after a declined card, a retry pays the same payment with the new card', () async {
    intentStatus = 'RequiresPaymentMethod';

    expect(await StripeService().confirmPayment(_clientSecret), PaymentIntentsStatus.Succeeded);
    final confirmed = confirmations().single.arguments as Map;
    expect(confirmed['paymentIntentClientSecret'], _clientSecret);
    expect((confirmed['params'] as Map)['paymentMethodType'], 'Card');
  });

  test('a payment that already went through is not confirmed again', () async {
    intentStatus = 'Succeeded';

    expect(await StripeService().confirmPayment(_clientSecret), PaymentIntentsStatus.Succeeded);
    expect(confirmations(), isEmpty);
  });
}
