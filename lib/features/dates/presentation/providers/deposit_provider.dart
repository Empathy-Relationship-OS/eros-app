import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/data/repositories/dates_repository.dart';
import 'package:eros_app/features/dates/presentation/providers/dates_repository_provider.dart';

/// Provider for deposit payment (UI-6)
///
/// Use `.notifier` to pay deposit.
final depositProvider =
    Provider.autoDispose.family<DepositNotifier, String>((ref, dateId) {
  final repository = ref.watch(datesRepositoryProvider);
  return DepositNotifier(repository, dateId);
});

class DepositNotifier {
  final DatesRepository _repository;
  final String _dateId;

  DepositNotifier(this._repository, this._dateId);

  /// Pay deposit for the date
  ///
  /// Returns [DepositPaymentResponse] with:
  /// - newBalance: updated wallet balance
  /// - bothPaid: true if both participants have paid
  /// - transitionedToRanking: true if ready to rank venues
  ///
  /// Throws:
  /// - [InsufficientBalanceFailure] if not enough tokens
  /// - [DateOverlapFailure] if the caller has paid for another date that overlaps this one
  /// - [ConflictException] if wrong state, already paid, or deadline passed
  /// - Other [ApiException] subclasses for other errors
  Future<DepositPaymentResponse> payDeposit() async {
    return _repository.payDeposit(_dateId);
  }
}
