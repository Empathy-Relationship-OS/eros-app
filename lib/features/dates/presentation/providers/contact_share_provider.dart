import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/features/dates/data/models/contact_share.dart';
import 'package:eros_app/features/dates/presentation/providers/dates_repository_provider.dart';

/// The numbers shared after a finished date. If they can't be read, the date leaves sharing out.
final contactShareProvider = FutureProvider.autoDispose.family<ContactShare, String>(
  (ref, dateId) => ref.watch(datesRepositoryProvider).getContactShare(dateId),
);
