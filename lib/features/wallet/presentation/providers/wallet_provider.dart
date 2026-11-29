import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';
import 'package:eros_app/core/network/api_client_provider.dart';
import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/features/wallet/data/repositories/wallet_repository.dart';
import 'package:eros_app/features/wallet/domain/models/wallet_models.dart';

// ====================
// REPOSITORY PROVIDERS
// ====================

/// Provider for WalletRepository
final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return WalletRepository(apiClient);
});

// ====================
// STATE MODELS
// ====================

/// State for wallet balance and statistics
class WalletBalanceState {
  final WalletBalance? balance;
  final bool isLoading;
  final String? errorMessage;

  const WalletBalanceState({
    this.balance,
    this.isLoading = false,
    this.errorMessage,
  });

  bool get hasBalance => balance != null;
  bool get hasError => errorMessage != null;

  WalletBalanceState copyWith({
    WalletBalance? balance,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return WalletBalanceState(
      balance: balance ?? this.balance,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// State for transaction history with pagination
class TransactionHistoryState {
  final List<Transaction> transactions;
  final int total;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final String? errorMessage;
  final int currentOffset;

  const TransactionHistoryState({
    this.transactions = const [],
    this.total = 0,
    this.hasMore = true,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.errorMessage,
    this.currentOffset = 0,
  });

  bool get hasTransactions => transactions.isNotEmpty;
  bool get hasError => errorMessage != null;

  TransactionHistoryState copyWith({
    List<Transaction>? transactions,
    int? total,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    String? errorMessage,
    int? currentOffset,
    bool clearError = false,
  }) {
    return TransactionHistoryState(
      transactions: transactions ?? this.transactions,
      total: total ?? this.total,
      hasMore: hasMore ?? this.hasMore,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      currentOffset: currentOffset ?? this.currentOffset,
    );
  }
}

// ====================
// STATE NOTIFIERS
// ====================

/// Notifier for wallet balance
class WalletBalanceNotifier extends StateNotifier<WalletBalanceState> {
  final WalletRepository _repository;
  final Logger _logger = Logger();

  /// The fetch under way, which a second caller waits on instead of starting another.
  Future<void>? _fetching;

  WalletBalanceNotifier(this._repository)
      : super(const WalletBalanceState());

  /// Fetch wallet balance
  Future<void> fetchBalance() {
    // A block body: an arrow would hand whenComplete the cleared future to wait on.
    return _fetching ??= _fetchBalance().whenComplete(() {
      _fetching = null;
    });
  }

  Future<void> _fetchBalance() async {
    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final balance = await _repository.getBalance();
      state = state.copyWith(
        balance: balance,
        isLoading: false,
      );
    } on ApiException catch (e) {
      _logger.e('Failed to fetch balance: ${e.message}');
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.message,
      );
    } catch (e) {
      _logger.e('Unexpected error fetching balance: $e');
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'An unexpected error occurred',
      );
    }
  }

  /// Refresh balance (force reload)
  ///
  /// Always ends with a fetch that started after the call. A fetch already under way may have
  /// started before whatever changed the balance (a purchase, a refund), so it is waited out
  /// first.
  Future<void> refresh() async {
    await _fetching;
    await fetchBalance();
  }

  /// Update balance with a new balance value (e.g., after deposit)
  void updateBalance(String newBalanceString) {
    if (state.balance == null) {
      // Cannot update if no balance loaded yet
      return;
    }
    final newBalanceValue = double.tryParse(newBalanceString) ?? state.balance!.balance;
    final updatedBalance = WalletBalance(
      balance: newBalanceValue,
      pendingBalance: state.balance!.pendingBalance,
      lifetimeSpent: state.balance!.lifetimeSpent,
      lifetimePurchased: state.balance!.lifetimePurchased,
      currency: state.balance!.currency,
    );
    state = state.copyWith(balance: updatedBalance);
  }

  /// Clear error message
  void clearError() {
    state = state.copyWith(clearError: true);
  }
}

/// Notifier for transaction history with pagination
class TransactionHistoryNotifier
    extends StateNotifier<TransactionHistoryState> {
  final WalletRepository _repository;
  final Logger _logger = Logger();

  static const int _pageSize = 20;

  // Persist active filters for pagination consistency
  String? _activeFilterType;
  List<TransactionStatus>? _activeFilterStatuses;

  /// The first-page fetch under way, which a second caller waits on instead of starting another.
  Future<void>? _fetching;

  TransactionHistoryNotifier(this._repository)
      : super(const TransactionHistoryState());

  /// Fetch initial page of transactions
  ///
  /// By default, filters to COMPLETED and REFUNDED transactions only
  /// (excludes PENDING, FAILED, CANCELLED, REFUND_FAILED). A call while a fetch is under way
  /// waits for that one, filters included, as before.
  Future<void> fetchTransactions({
    String? filterType,
    List<TransactionStatus>? filterStatuses,
  }) {
    // A block body: an arrow would hand whenComplete the cleared future to wait on.
    return _fetching ??= _fetchTransactions(
      filterType: filterType,
      filterStatuses: filterStatuses,
    ).whenComplete(() {
      _fetching = null;
    });
  }

  Future<void> _fetchTransactions({
    String? filterType,
    List<TransactionStatus>? filterStatuses,
  }) async {
    state = const TransactionHistoryState(isLoading: true);

    try {
      // Update active filters if explicitly provided
      if (filterType != null) {
        _activeFilterType = filterType;
      }
      if (filterStatuses != null) {
        _activeFilterStatuses = filterStatuses;
      }

      // Set defaults for first call if still null
      _activeFilterStatuses ??= [
        TransactionStatus.completed,
        TransactionStatus.refunded,
      ];

      final history = await _repository.getTransactions(
        limit: _pageSize,
        offset: 0,
        type: _activeFilterType,
        statuses: _activeFilterStatuses!,
      );

      state = TransactionHistoryState(
        transactions: history.transactions,
        total: history.total,
        hasMore: history.hasMore,
        isLoading: false,
        currentOffset: _pageSize,
      );
    } on ApiException catch (e) {
      _logger.e('Failed to fetch transactions: ${e.message}');
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.message,
      );
    } catch (e) {
      _logger.e('Unexpected error fetching transactions: $e');
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'An unexpected error occurred',
      );
    }
  }

  /// Load more transactions (pagination)
  ///
  /// Uses persisted filter criteria from the last fetchTransactions call.
  /// Can optionally override filters by providing explicit parameters.
  Future<void> loadMore({
    String? filterType,
    List<TransactionStatus>? filterStatuses,
  }) async {
    if (!state.hasMore || state.isLoadingMore) return;

    state = state.copyWith(isLoadingMore: true, clearError: true);

    try {
      // Update active filters if explicitly provided, otherwise use stored values
      if (filterType != null) {
        _activeFilterType = filterType;
      }

      if (filterStatuses != null) {
        _activeFilterStatuses = filterStatuses;
      }

      // Use persisted active filters (should always be set by fetchTransactions)
      final history = await _repository.getTransactions(
        limit: _pageSize,
        offset: state.currentOffset,
        type: _activeFilterType,
        statuses: _activeFilterStatuses ?? [
          TransactionStatus.completed,
          TransactionStatus.refunded,
        ],
      );

      state = state.copyWith(
        transactions: [...state.transactions, ...history.transactions],
        total: history.total,
        hasMore: history.hasMore,
        isLoadingMore: false,
        currentOffset: state.currentOffset + _pageSize,
      );
    } on ApiException catch (e) {
      _logger.e('Failed to load more transactions: ${e.message}');
      state = state.copyWith(
        isLoadingMore: false,
        errorMessage: e.message,
      );
    } catch (e) {
      _logger.e('Unexpected error loading more transactions: $e');
      state = state.copyWith(
        isLoadingMore: false,
        errorMessage: 'An unexpected error occurred',
      );
    }
  }

  /// Refresh transactions (force reload)
  ///
  /// Always ends with a fetch that started after the call: one already under way may have
  /// started before the change being shown, so it is waited out first.
  Future<void> refresh({
    String? filterType,
    List<TransactionStatus>? filterStatuses,
  }) async {
    await _fetching;
    await fetchTransactions(
      filterType: filterType,
      filterStatuses: filterStatuses,
    );
  }

  /// Clear error message
  void clearError() {
    state = state.copyWith(clearError: true);
  }
}

// ====================
// PROVIDER INSTANCES
// ====================

/// Provider for wallet balance state
final walletBalanceProvider =
    StateNotifierProvider<WalletBalanceNotifier, WalletBalanceState>((ref) {
  final repository = ref.watch(walletRepositoryProvider);
  return WalletBalanceNotifier(repository);
});

/// The wallet's currency code ("GBP", "USD"), or null until the balance has loaded. Prices show
/// in it: a US wallet is in dollars (backend go-live #363). Null shows pounds.
final walletCurrencyProvider = Provider<String?>((ref) {
  return ref.watch(walletBalanceProvider.select((state) => state.balance?.currency));
});

/// Provider for transaction history state
final transactionHistoryProvider = StateNotifierProvider<
    TransactionHistoryNotifier, TransactionHistoryState>((ref) {
  final repository = ref.watch(walletRepositoryProvider);
  return TransactionHistoryNotifier(repository);
});
