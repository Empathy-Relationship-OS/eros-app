import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:logger/logger.dart';
import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/features/wallet/data/repositories/wallet_repository.dart';
import 'package:eros_app/features/wallet/domain/models/wallet_models.dart';
import 'package:eros_app/features/wallet/presentation/providers/wallet_provider.dart';
import 'package:eros_app/features/wallet/services/stripe_service.dart';
import 'package:eros_app/features/wallet/services/idempotency_manager.dart';

// ====================
// SERVICE PROVIDERS
// ====================

/// Provider for StripeService
final stripeServiceProvider = Provider<StripeService>((ref) {
  return StripeService();
});

/// Provider for IdempotencyManager
final idempotencyManagerProvider = Provider<IdempotencyManager>((ref) {
  return IdempotencyManager();
});

// ====================
// STATE MODELS
// ====================

/// Purchase flow state
enum PurchaseFlowStep {
  selectPackage,
  enterPayment,
  processing,
  completed,
  failed,
}

/// State for token purchase flow
class PurchaseState {
  final PurchaseFlowStep step;
  final TokenPackageType? selectedPackage;
  final bool acceptedTerms;
  final bool isProcessing;
  final String? errorMessage;
  final PurchaseResponse? purchaseResponse;
  final String? idempotencyKey;

  /// Whether this phone can pay with Apple Pay or Google Pay
  final bool platformPayAvailable;

  /// Whether a completed purchase's tokens were seen in the balance. If not, they're on their way.
  final bool tokensArrived;

  const PurchaseState({
    this.step = PurchaseFlowStep.selectPackage,
    this.selectedPackage,
    this.acceptedTerms = false,
    this.isProcessing = false,
    this.errorMessage,
    this.purchaseResponse,
    this.idempotencyKey,
    this.platformPayAvailable = false,
    this.tokensArrived = false,
  });

  bool get hasError => errorMessage != null;
  bool get canProceed => selectedPackage != null && acceptedTerms;

  PurchaseState copyWith({
    PurchaseFlowStep? step,
    TokenPackageType? selectedPackage,
    bool? acceptedTerms,
    bool? isProcessing,
    String? errorMessage,
    PurchaseResponse? purchaseResponse,
    String? idempotencyKey,
    bool? platformPayAvailable,
    bool? tokensArrived,
    bool clearError = false,
    bool clearPackage = false,
  }) {
    return PurchaseState(
      step: step ?? this.step,
      selectedPackage: clearPackage ? null : (selectedPackage ?? this.selectedPackage),
      acceptedTerms: acceptedTerms ?? this.acceptedTerms,
      isProcessing: isProcessing ?? this.isProcessing,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      purchaseResponse: purchaseResponse ?? this.purchaseResponse,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
      platformPayAvailable: platformPayAvailable ?? this.platformPayAvailable,
      tokensArrived: tokensArrived ?? this.tokensArrived,
    );
  }
}

// ====================
// STATE NOTIFIER
// ====================

/// Notifier for token purchase flow
class PurchaseNotifier extends StateNotifier<PurchaseState> {
  final WalletRepository _walletRepository;
  final StripeService _stripeService;
  final IdempotencyManager _idempotencyManager;
  final Ref _ref;
  final Logger _logger = Logger();

  /// How often a paid purchase is checked for in the balance while the user waits. Five times slower
  /// after that.
  @visibleForTesting
  static Duration creditCheckInterval = const Duration(seconds: 1);

  /// The longest the user waits for that after paying. One check alone can take 30 seconds on a bad
  /// connection.
  @visibleForTesting
  static Duration creditWait = const Duration(seconds: 8);

  /// How long the checks go on for in the background
  @visibleForTesting
  static Duration creditCheckFor = const Duration(minutes: 1);

  PurchaseNotifier(
    this._walletRepository,
    this._stripeService,
    this._idempotencyManager,
    this._ref,
  ) : super(const PurchaseState());

  /// Select a token package
  void selectPackage(TokenPackageType package) {
    _logger.d('📦 Selected package: ${package.displayName}');
    state = state.copyWith(selectedPackage: package, clearError: true);
  }

  /// Toggle terms acceptance
  void setAcceptedTerms(bool accepted) {
    state = state.copyWith(acceptedTerms: accepted);
  }

  /// Initialize purchase flow
  Future<void> initializePurchase() async {
    if (state.selectedPackage == null) {
      _logger.e('🚨 Cannot initialize purchase - no package selected');
      state = state.copyWith(
        errorMessage: 'Please select a package first',
      );
      return;
    }

    try {
      // The payment screen's card field needs Stripe ready before it's shown
      await _stripeService.initialize();
      final platformPayAvailable = await _stripeService.isPlatformPayAvailable();

      // Get or create idempotency key scoped to this package
      final key = await _idempotencyManager.getCurrentPurchaseKey(state.selectedPackage!);
      state = state.copyWith(
        idempotencyKey: key,
        platformPayAvailable: platformPayAvailable,
        step: PurchaseFlowStep.enterPayment,
        clearError: true,
      );
    } catch (e) {
      _logger.e('Failed to initialize purchase', error: e);
      state = state.copyWith(
        idempotencyKey: null,
        errorMessage: 'Failed to initialize payment',
      );
    }
  }

  /// Execute the purchase flow
  ///
  /// This handles the complete payment flow:
  /// 1. Create payment method with Stripe: from the card field, or with [usePlatformPay] from the
  ///    Apple Pay or Google Pay sheet
  /// 2. Call backend to create payment intent
  /// 3. Confirm payment with Stripe
  /// 4. Refresh wallet balance
  Future<void> executePurchase({bool usePlatformPay = false}) async {
    if (!state.canProceed) {
      _logger.w('⚠️  Cannot proceed - package not selected or terms not accepted');
      return;
    }

    if (state.idempotencyKey == null) {
      _logger.e('🚨 No idempotency key - must call initializePurchase() first');
      state = state.copyWith(
        errorMessage: 'Payment session expired. Please try again.',
      );
      return;
    }

    final purchasedBefore = _ref.read(walletBalanceProvider).balance?.lifetimePurchased;
    state = state.copyWith(
      isProcessing: true,
      step: PurchaseFlowStep.processing,
      clearError: true,
    );

    try {
      // Step 1: Create payment method
      _logger.d('💳 Creating payment method...');
      final String paymentMethodId;
      if (usePlatformPay) {
        final approvedId = await _approveWithPlatformPay();
        if (approvedId == null) {
          // They closed the sheet, so nothing failed: back to choosing how to pay
          state = state.copyWith(isProcessing: false, step: PurchaseFlowStep.enterPayment);
          return;
        }
        paymentMethodId = approvedId;
      } else {
        paymentMethodId = await _stripeService.createPaymentMethod();
      }

      // Step 2: Call backend to create payment intent
      _logger.d('🌐 Creating payment intent on backend...');
      final purchase = await _walletRepository.purchaseTokens(
        packageType: state.selectedPackage!,
        paymentMethodId: paymentMethodId,
        idempotencyKey: state.idempotencyKey!,
        acceptedTerms: state.acceptedTerms,
      );

      state = state.copyWith(purchaseResponse: purchase);

      // Step 3: Confirm payment with Stripe
      _logger.d('🔐 Confirming payment with Stripe...');
      final paymentStatus = await _stripeService.confirmPayment(
        purchase.clientSecret,
        platformPayMethodId: usePlatformPay ? paymentMethodId : null,
      );

      // Step 4: Handle result
      if (paymentStatus == PaymentIntentsStatus.Succeeded) {
        _logger.d('✅ Payment succeeded!');

        // Clear idempotency key only on success
        await _idempotencyManager.clearCurrentPurchaseKey(state.selectedPackage!);

        // If the tokens are late, say so and let the wallet catch up in the background
        final tokensArrived = await _refreshWalletUntilCredited(purchasedBefore)
            .timeout(creditWait, onTimeout: () => false);

        state = state.copyWith(
          isProcessing: false,
          tokensArrived: tokensArrived,
          step: PurchaseFlowStep.completed,
        );
      } else if (paymentStatus == PaymentIntentsStatus.Processing) {
        _logger.d('⏳ Payment is processing (async payment method)');

        // Keep processing state - DO NOT clear idempotency key
        // The payment is still being processed and may succeed or fail later
        // User should check back or we should implement polling/webhooks
        state = state.copyWith(
          isProcessing: true,
          step: PurchaseFlowStep.processing,
          errorMessage: 'Payment is being processed. Please check back shortly.',
        );
      } else {
        _logger.w('⚠️  Payment not succeeded: $paymentStatus');
        state = state.copyWith(
          isProcessing: false,
          step: PurchaseFlowStep.failed,
          errorMessage: 'Payment was not completed. Please try again.',
        );
      }
    } on StripeException catch (e) {
      _logger.e('🚨 Stripe error: ${e.error.message}');
      state = state.copyWith(
        isProcessing: false,
        step: PurchaseFlowStep.failed,
        errorMessage: _stripeService.getErrorMessage(e),
      );
    } on ValidationException catch (e) {
      _logger.e('🚨 Validation error: ${e.message}');
      state = state.copyWith(
        isProcessing: false,
        step: PurchaseFlowStep.failed,
        errorMessage: e.message,
      );
    } on NetworkException catch (e) {
      _logger.e('🚨 Network error: ${e.message}');
      state = state.copyWith(
        isProcessing: false,
        step: PurchaseFlowStep.failed,
        errorMessage: 'Connection error. Please check your internet and try again.',
      );
    } on ApiException catch (e) {
      _logger.e('🚨 API error: ${e.message}');
      state = state.copyWith(
        isProcessing: false,
        step: PurchaseFlowStep.failed,
        errorMessage: e.message,
      );
    } catch (e, stackTrace) {
      _logger.e('🚨 Unexpected error during purchase', error: e, stackTrace: stackTrace);
      state = state.copyWith(
        isProcessing: false,
        step: PurchaseFlowStep.failed,
        errorMessage: 'An unexpected error occurred. Please try again.',
      );
    }
  }

  /// Refreshes the balance until the new tokens are in it, then the history, so the wallet doesn't
  /// look unchanged right after paying. The backend adds them when Stripe tells it about the payment,
  /// a moment after Stripe tells us.
  ///
  /// Returns whether they arrived. Gives up after [creditCheckFor]: they still come, but the wallet
  /// only shows them the next time it's refreshed.
  Future<bool> _refreshWalletUntilCredited(double? purchasedBefore) async {
    final elapsed = Stopwatch()..start();
    while (true) {
      await _ref.read(walletBalanceProvider.notifier).refresh();
      final purchased = _ref.read(walletBalanceProvider).balance?.lifetimePurchased;
      // Without a balance from before paying there is nothing to compare with
      final credited =
          purchasedBefore != null && purchased != null && purchased > purchasedBefore;
      if (credited || purchasedBefore == null || elapsed.elapsed >= creditCheckFor) {
        // Not waited for: the tokens are what the user is waiting to hear about
        unawaited(_ref.read(transactionHistoryProvider.notifier).refresh());
        return credited;
      }
      await Future<void>.delayed(
        elapsed.elapsed < creditWait ? creditCheckInterval : creditCheckInterval * 5,
      );
    }
  }

  /// The payment method approved in the Apple Pay or Google Pay sheet, or null if the user closed it.
  Future<String?> _approveWithPlatformPay() async {
    // The payment screen only offers this once the wallet's currency is known
    final currency = _ref.read(walletCurrencyProvider)!.toUpperCase();
    try {
      return await _stripeService.createPlatformPayPaymentMethod(
        amountInMinorUnits: state.selectedPackage!.priceInMinorUnits(currency),
        currency: currency,
      );
    } on StripeException catch (e) {
      if (e.error.code == FailureCode.Canceled) return null;
      rethrow;
    }
  }

  /// Retry a failed purchase
  ///
  /// Reuses the same idempotency key to prevent duplicate charges.
  Future<void> retry() async {
    if (state.idempotencyKey == null) {
      // If no key exists, need to restart the flow
      await initializePurchase();
    } else {
      // Reuse existing key
      state = state.copyWith(
        step: PurchaseFlowStep.enterPayment,
        clearError: true,
      );
    }
  }

  /// Reset the purchase flow
  ///
  /// Call this when user cancels or wants to start over.
  Future<void> reset() async {
    // Clear idempotency key for the current package (if any)
    if (state.selectedPackage != null) {
      await _idempotencyManager.clearCurrentPurchaseKey(state.selectedPackage!);
    }

    state = const PurchaseState();
  }

  /// Clear error message
  void clearError() {
    state = state.copyWith(clearError: true);
  }
}

// ====================
// PROVIDER INSTANCES
// ====================

/// Provider for purchase flow state
final purchaseProvider =
    StateNotifierProvider.autoDispose<PurchaseNotifier, PurchaseState>((ref) {
  final walletRepository = ref.watch(walletRepositoryProvider);
  final stripeService = ref.watch(stripeServiceProvider);
  final idempotencyManager = ref.watch(idempotencyManagerProvider);

  return PurchaseNotifier(
    walletRepository,
    stripeService,
    idempotencyManager,
    ref,
  );
});
