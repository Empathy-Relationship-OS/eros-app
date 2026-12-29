/// Stripe configuration for different environments
class StripeConfig {
  /// Get the appropriate Stripe publishable key based on environment
  static String get publishableKey {
    const env = String.fromEnvironment('ENV', defaultValue: 'local');

    switch (env) {
      case 'production':
        const key = String.fromEnvironment('STRIPE_PUBLISHABLE_KEY_PROD');
        if (key.isEmpty) {
          throw AssertionError(
            'STRIPE_PUBLISHABLE_KEY_PROD must be provided for production builds. '
            'Run: flutter run --dart-define=ENV=production --dart-define=STRIPE_PUBLISHABLE_KEY_PROD=pk_live_...',
          );
        }
        return key;
      case 'beta':
        const key = String.fromEnvironment('STRIPE_PUBLISHABLE_KEY_BETA');
        if (key.isEmpty) {
          throw AssertionError(
            'STRIPE_PUBLISHABLE_KEY_BETA must be provided for beta builds. '
            'Run: flutter run --dart-define=ENV=beta --dart-define=STRIPE_PUBLISHABLE_KEY_BETA=pk_test_...',
          );
        }
        return key;
      case 'develop':
      case 'local':
      default:
        // Test key for development only
        return 'pk_test_51T9EaKFLd1WxoaURw3vL1lbq32KcFGcErm1lkvRV2yHQPFhNggyO5wHQR1cyA7o1a7kS4TJNc4DTMjHzvNMFzcgK00BT066K9r';
    }
  }

  /// The Apple Pay merchant ID, registered in our Apple Developer account (README, "Apple Pay and
  /// Google Pay"). It must match `ios/Runner/Runner.entitlements`, so it's the same in every build.
  static const String applePayMerchantId = 'merchant.com.meetmymuse';

  /// The link that brings an iPhone user back from their bank. It must match `CFBundleURLSchemes` in
  /// `ios/Runner/Info.plist`.
  static const String iosReturnScheme = 'com.eros.erosapp';

  /// Google Pay's test mode, for every build that uses a Stripe test key. It charges nothing, and
  /// unlike live mode it works before Google has approved the app.
  static bool get googlePayTestMode => publishableKey.startsWith('pk_test_');

  /// Merchant display name (shown to users in Apple Pay / Google Pay)
  ///
  /// This is the user-facing name, separate from the technical merchant identifiers.
  static const String merchantDisplayName = 'Muse';

  /// Country of our Stripe account (ISO 3166-1 alpha-2), not of the user
  static const String merchantCountryCode = 'GB';
}
