import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/network/api_endpoints.dart';
import 'package:eros_app/core/time/server_clock_provider.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/providers/dates_repository_provider.dart';

/// How long after a date the Dates tab asks about it.
const afterDatePromptWindow = Duration(days: 7);

/// The viewer's latest finished date, while the Dates tab should ask how it went: in the last
/// [afterDatePromptWindow], not reviewed, and not one they reported. Null otherwise.
///
/// A finished date is only in History, so without this nobody would find what comes after it.
final afterDatePromptProvider = FutureProvider.autoDispose<DateSummary?>((ref) async {
  final repository = ref.watch(datesRepositoryProvider);
  final since = ref.watch(serverClockProvider).now().subtract(afterDatePromptWindow);
  final finished = [
    for (final date in await repository.fetchDates(filter: DateListFilter.past))
      if (date.state == DateState.completed && (date.scheduledStart?.isAfter(since) ?? false)) date,
  ]..sort((a, b) => b.scheduledStart!.compareTo(a.scheduledStart!));
  if (finished.isEmpty) return null;

  final latest = finished.first;
  final dateId = latest.dateId.toString();
  if (!(await repository.getReview(dateId)).canReview) return null;
  final detail = await repository.getDateById(dateId);
  return detail == null || detail.youReported ? null : latest;
});

/// The dates whose prompt was closed. Only until the app restarts: it stops by itself within a week.
final afterDatePromptClosedProvider = StateProvider<Set<int>>((ref) => const {});
