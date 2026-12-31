import 'package:eros_app/features/matching/domain/models/match_action_result.dart';

/// What to say when a like or pass isn't saved.
class MatchActionCopy {
  MatchActionCopy._();

  /// [name] is null when it isn't known. [reconsidering] is true on Last 24 Hours, where the user
  /// is changing an earlier pass.
  static String failed(MatchActionFailure failure, {String? name, bool reconsidering = false}) {
    final choice = name == null ? 'Your choice' : 'Your choice on $name';
    return switch (failure) {
      MatchActionFailure.noConnection =>
        "$choice wasn't saved. Check your connection and try again.",
      MatchActionFailure.other => "$choice wasn't saved. Try again in a moment.",
      MatchActionFailure.alreadyChosen =>
        reconsidering ? "$choice can't be changed any more." : '$choice was already saved.',
      MatchActionFailure.gone => "${name ?? 'This person'} isn't available any more.",
    };
  }
}
