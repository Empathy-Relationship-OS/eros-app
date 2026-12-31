import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/features/matching/domain/models/match_models.dart';

/// Why a like or pass wasn't saved.
enum MatchActionFailure {
  /// The request didn't get through, or its answer didn't get back.
  noConnection,

  /// 409: there's already a choice on this person that can't be changed. Often an earlier try that
  /// was saved but whose answer was lost.
  alreadyChosen,

  /// 404: they've left, or can't be matched with the user any more. The server doesn't say which,
  /// and neither does the app.
  gone,

  /// Anything else, such as a server error.
  other;

  static MatchActionFailure from(Object error) => switch (error) {
        NetworkException() => noConnection,
        ConflictException() => alreadyChosen,
        NotFoundException() => gone,
        _ => other,
      };

  /// Whether the person stays on the screen so the user can try again.
  bool get canRetry => this == noConnection || this == other;
}

/// What became of a like or pass: saved (and maybe a match), or the reason it wasn't.
class MatchActionResult {
  final MutualMatchInfo? mutualMatch;
  final MatchActionFailure? failure;

  const MatchActionResult.saved([this.mutualMatch]) : failure = null;

  const MatchActionResult.failed(MatchActionFailure this.failure) : mutualMatch = null;

  bool get isSaved => failure == null;
}
