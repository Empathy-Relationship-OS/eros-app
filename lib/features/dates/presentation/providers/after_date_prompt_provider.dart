import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/time/server_clock_provider.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/providers/dates_list_provider.dart';

/// How long after a date the Dates tab asks about it. History marks it for as long as it can be
/// reviewed, which is longer.
const afterDatePromptWindow = Duration(days: 7);

/// The finished dates the Dates tab asks about, newest first: in the last [afterDatePromptWindow],
/// waiting for the viewer's review, and not closed.
///
/// Reads the same list as History, so the two always agree.
final afterDatePromptsProvider = Provider<List<DateSummary>>((ref) {
  final since = ref.watch(serverClockProvider).now().subtract(afterDatePromptWindow);
  final closed = ref.watch(afterDatePromptClosedProvider);
  return [
    for (final date in ref.watch(pastDatesProvider).dates)
      if (date.canReview && (date.scheduledStart?.isAfter(since) ?? false) && !closed.contains(date.dateId)) date,
  ]..sort((a, b) => b.scheduledStart!.compareTo(a.scheduledStart!));
});

/// The dates whose card was closed. Only until the app restarts: each stops by itself within a week.
final afterDatePromptClosedProvider = StateProvider<Set<int>>((ref) => const {});
