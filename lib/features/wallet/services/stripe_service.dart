import 'dart:io' show Platform;
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:logger/logger.dart';
import 'package:eros_app/core/config/stripe_config.dart';

/// Service for initializing and managing Stripe SDK
class StripeService {
  final Logger _logger = Logger();

  /// Initialize Stripe SDK
  ///
  /// Must finish before a card field is shown. Setting [Stripe.publishableKey] doesn't reach the
  /// native SDK by itself: it waits for the first payment call, and on Android a card field shown
  /// before then crashes the app.
  Future<void> initialize() async {
    try {
      _logger.d('🔧 Initializing Stripe SDK');

      // Set publishable key
      Stripe.publishableKey = StripeConfig.publishableKey;

      // Set Apple Pay merchant identifier (iOS only)
      if (Platform.isIOS) {
        Stripe.merchantIdentifier = StripeConfig.applePayMerchantId;
        // Closes the bank's approval page and comes back to the app once the user has approved
        Stripe.urlScheme = StripeConfig.iosReturnScheme;
        _logger.d('🍎 Apple Pay merchant identifier set');
      }

      await Stripe.instance.applySettings();

      _logger.d('✅ Stripe SDK initialized successfully');
    } catch (e, stackTrace) {
      _logger.e('🚨 Failed to initialize Stripe SDK', error: e, stackTrace: stackTrace);
      rethrow;
    }
  }

  /// Create a payment method from card details
  ///
  /// Returns the payment method ID which can be sent to the backend.
  Future<String> createPaymentMethod() async {
    try {
      _logger.d('💳 Creating payment method');

      final paymentMethod = await Stripe.instance.createPaymentMethod(
        params: const PaymentMethodParams.card(
          paymentMethodData: PaymentMethodData(),
        ),
      );

      _logger.d('✅ Payment method created: ${paymentMethod.id}');
      return paymentMethod.id;
    } on StripeException catch (e) {
      _logger.e('🚨 Stripe error creating payment method: ${e.error.message}');
      rethrow;
    } catch (e, stackTrace) {
      _logger.e('🚨 Unexpected error creating payment method', error: e, stackTrace: stackTrace);
      rethrow;
    }
  }

  /// Whether this phone can pay with Apple Pay (iPhone) or Google Pay (Android) right now.
  ///
  /// False on any error: the card field always works, so a problem here must not block paying.
  Future<bool> isPlatformPayAvailable() async {
    try {
      return await Stripe.instance.isPlatformPaySupported(
        googlePay: Platform.isIOS
            ? null
            : IsGooglePaySupportedParams(testEnv: StripeConfig.googlePayTestMode),
      );
    } catch (e) {
      _logger.w('Could not check for Apple Pay or Google Pay', error: e);
      return false;
    }
  }

  /// Opens the Apple Pay or Google Pay sheet and returns the payment method ID the user approved.
  ///
  /// Nothing is charged yet: the backend creates the payment and [confirmPayment] confirms it, the
  /// same as for a card. Throws a [StripeException] with [FailureCode.Canceled] if the user closes
  /// the sheet.
  Future<String> createPlatformPayPaymentMethod({
    required int amountInMinorUnits,
    required String currency,
  }) async {
    final params = Platform.isIOS
        ? PlatformPayPaymentMethodParams.applePay(
            applePayParams: ApplePayParams(
              merchantCountryCode: StripeConfig.merchantCountryCode,
              currencyCode: currency,
              cartItems: [
                // Apple shows the last item as "Pay <label>"
                ApplePayCartSummaryItem.immediate(
                  label: StripeConfig.merchantDisplayName,
                  amount: (amountInMinorUnits / 100).toStringAsFixed(2),
                ),
              ],
            ),
          )
        : PlatformPayPaymentMethodParams.googlePay(
            googlePayParams: GooglePayParams(
              testEnv: StripeConfig.googlePayTestMode,
              merchantCountryCode: StripeConfig.merchantCountryCode,
              currencyCode: currency,
              merchantName: StripeConfig.merchantDisplayName,
            ),
            googlePayPaymentMethodParams: GooglePayPaymentMethodParams(amount: amountInMinorUnits),
          );

    final result = await Stripe.instance.createPlatformPayPaymentMethod(params: params);
    return result.paymentMethod.id;
  }

  /// Confirm a payment intent with client secret
  ///
  /// This completes the payment flow after the backend creates the PaymentIntent.
  /// The backend has already created the PaymentIntent with the payment method attached.
  /// We retrieve the payment intent status and handle any required actions (3D Secure, etc).
  ///
  /// Parameters:
  /// - [clientSecret]: The client secret returned from backend (format: pi_xxxxx_secret_yyyy)
  /// - [platformPayMethodId]: the payment method from Apple Pay or Google Pay. Without it, the card
  ///   in the card field pays.
  ///
  /// Returns the payment intent status.
  Future<PaymentIntentsStatus> confirmPayment(String clientSecret, {String? platformPayMethodId}) async {
    try {
      _logger.d('🔐 Retrieving and handling payment intent');

      // Validate client secret format
      if (!_isValidClientSecret(clientSecret)) {
        final redacted = _redactClientSecret(clientSecret);
        _logger.e('🚨 Invalid client secret format: $redacted');
        throw StripeException(
          error: LocalizedErrorMessage(
            code: FailureCode.Failed,
            localizedMessage: 'Invalid payment configuration',
            message: 'Backend returned invalid client secret. Expected format: pi_xxxxx_secret_yyyy, got: $redacted',
          ),
        );
      }

      // First, retrieve the payment intent to check its status
      final paymentIntent = await Stripe.instance.retrievePaymentIntent(
        clientSecret,
      );

      _logger.d('📋 Payment intent status: ${paymentIntent.status}');

      // Handle different states
      switch (paymentIntent.status) {
        case PaymentIntentsStatus.RequiresConfirmation:
        case PaymentIntentsStatus.RequiresPaymentMethod:
        case PaymentIntentsStatus.RequiresAction:
          // Confirm with what the user just chose. RequiresPaymentMethod means an earlier card was
          // declined, and RequiresAction that its bank approval was left unfinished. Both retries
          // pay the same intent with the new choice, so they can't charge twice. confirmPayment
          // shows the bank's approval page itself when it's needed.
          _logger.d('🔐 Confirming payment intent on client');
          final confirmedIntent = await Stripe.instance.confirmPayment(
            paymentIntentClientSecret: clientSecret,
            data: platformPayMethodId == null
                ? const PaymentMethodParams.card(paymentMethodData: PaymentMethodData())
                : PaymentMethodParams.cardFromMethodId(
                    paymentMethodData:
                        PaymentMethodDataCardFromMethod(paymentMethodId: platformPayMethodId),
                  ),
          );
          _logger.d('✅ Payment confirmed: ${confirmedIntent.status}');
          return confirmedIntent.status;

        case PaymentIntentsStatus.Succeeded:
          // Payment already succeeded (no action needed)
          _logger.d('✅ Payment already succeeded');
          return PaymentIntentsStatus.Succeeded;

        case PaymentIntentsStatus.Processing:
          // Payment is being processed (wait for webhook confirmation)
          _logger.d('⏳ Payment is processing');
          return PaymentIntentsStatus.Processing;

        default:
          // Other states (RequiresCapture, Canceled, Unknown)
          _logger.w('⚠️  Unexpected payment intent state: ${paymentIntent.status}');
          return paymentIntent.status;
      }
    } on StripeException catch (e) {
      _logger.e('🚨 Stripe error handling payment: ${e.error.message}');
      rethrow;
    } catch (e, stackTrace) {
      _logger.e('🚨 Unexpected error handling payment', error: e, stackTrace: stackTrace);
      rethrow;
    }
  }

  /// Get user-friendly error message from Stripe exception
  String getErrorMessage(StripeException exception) {
    final error = exception.error;

    switch (error.code) {
      case FailureCode.Canceled:
        return 'Payment was cancelled';
      case FailureCode.Failed:
        return 'Payment failed. Please try again';
      case FailureCode.Timeout:
        return 'Payment timed out. Please try again';
      default:
        return error.message ?? 'An error occurred during payment';
    }
  }

  /// Validate that the client secret has the correct format
  ///
  /// Stripe client secrets should be in format: pi_xxxxx_secret_yyyy
  /// This prevents crashes from invalid client secrets.
  bool _isValidClientSecret(String clientSecret) {
    // Client secret should contain '_secret_'
    // Format: pi_xxxxx_secret_yyyy or setup intent format
    return clientSecret.contains('_secret_') &&
        (clientSecret.startsWith('pi_') || clientSecret.startsWith('seti_'));
  }

  /// Redact client secret for safe logging
  ///
  /// Shows only the prefix (e.g., "pi_xxxx") and masks the secret portion.
  /// Example: "pi_1234567890_secret_abcdef" -> "pi_1234567890_secret_REDACTED"
  String _redactClientSecret(String clientSecret) {
    final secretIndex = clientSecret.indexOf('_secret_');
    if (secretIndex == -1) {
      // Invalid format - redact everything except first 3 chars
      return clientSecret.length > 3
          ? '${clientSecret.substring(0, 3)}<REDACTED>'
          : '<REDACTED>';
    }
    // Show prefix + "_secret_" but hide the actual secret value
    return '${clientSecret.substring(0, secretIndex + 8)}<REDACTED>';
  }
}
