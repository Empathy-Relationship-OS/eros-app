import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/features/dates/data/models/date_review.dart';
import 'package:eros_app/features/dates/presentation/providers/dates_repository_provider.dart';

/// The viewer's review of a finished date. If it can't be read, the date screen leaves the review out.
final dateReviewProvider = FutureProvider.autoDispose.family<DateReview, String>(
  (ref, dateId) => ref.watch(datesRepositoryProvider).getReview(dateId),
);
