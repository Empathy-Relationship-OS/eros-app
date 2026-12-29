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

  test('after an unfinished bank approval, the payment uses what the user chose now', () async {
    intentStatus = 'RequiresAction';

    await StripeService().confirmPayment(_clientSecret, platformPayMethodId: 'pm_wallet');

    final params = (confirmations().single.arguments as Map)['params'] as Map;
    expect((params['paymentMethodData'] as Map)['paymentMethodId'], 'pm_wallet');
    expect(calls.map((call) => call.method), isNot(contains('handleNextAction')));
  });

  test('a payment that already went through is not confirmed again', () async {
    intentStatus = 'Succeeded';

    expect(await StripeService().confirmPayment(_clientSecret), PaymentIntentsStatus.Succeeded);
    expect(confirmations(), isEmpty);
  });

  group('Apple Pay and Google Pay', () {
    Map<String, dynamic> paymentMethod() => {
          'paymentMethod': {
            'id': 'pm_wallet',
            'livemode': false,
            'paymentMethodType': 'Card',
            'billingDetails': <String, dynamic>{},
            'Card': <String, dynamic>{},
            'Sofort': <String, dynamic>{},
            'Ideal': <String, dynamic>{},
            'Fpx': <String, dynamic>{},
            'SepaDebit': <String, dynamic>{},
            'BacsDebit': <String, dynamic>{},
            'AuBecsDebit': <String, dynamic>{},
            'Upi': <String, dynamic>{},
            'USBankAccount': <String, dynamic>{},
          },
        };

    void answer(String method, Object? Function() reply) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          _ when call.method == method => reply(),
          'retrievePaymentIntent' => intent(intentStatus),
          'confirmPayment' => intent('Succeeded'),
          _ => null,
        };
      });
    }

    test('the sheet gets the price and currency, in test mode with a test key', () async {
      answer('createPlatformPayPaymentMethod', paymentMethod);

      final id = await StripeService()
          .createPlatformPayPaymentMethod(amountInMinorUnits: 3250, currency: 'USD');

      expect(id, 'pm_wallet');
      final call = calls.singleWhere((c) => c.method == 'createPlatformPayPaymentMethod');
      final sheet = ((call.arguments as Map)['params'] as Map)['googlePay'] as Map;
      expect(sheet['amount'], 3250);
      expect(sheet['currencyCode'], 'USD');
      expect(sheet['merchantCountryCode'], 'GB');
      expect(sheet['testEnv'], isTrue);
    });

    test('the payment is confirmed with what the sheet approved, not the card field', () async {
      intentStatus = 'RequiresConfirmation';

      await StripeService().confirmPayment(_clientSecret, platformPayMethodId: 'pm_wallet');

      final params = (confirmations().single.arguments as Map)['params'] as Map;
      expect((params['paymentMethodData'] as Map)['paymentMethodId'], 'pm_wallet');
    });

    test('a phone that supports it says so', () async {
      answer('isPlatformPaySupported', () => true);

      expect(await StripeService().isPlatformPayAvailable(), isTrue);
    });

    test('if the check fails, the card field is still offered', () async {
      answer('isPlatformPaySupported', () => throw PlatformException(code: 'error'));

      expect(await StripeService().isPlatformPayAvailable(), isFalse);
    });
  });
}
