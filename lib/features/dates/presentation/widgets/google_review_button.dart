import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/widgets/app_button.dart';
import 'package:eros_app/features/dates/presentation/providers/dates_repository_provider.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/dates/presentation/widgets/venue_links.dart';

/// Opens the venue's own Google review page, and counts the tap for the venue.
///
/// Nothing is offered in return, and it never depends on how they rated the venue: Google bans both.
class GoogleReviewButton extends ConsumerWidget {
  final String dateId;
  final String url;

  const GoogleReviewButton({super.key, required this.dateId, required this.url});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppButton(
        label: DatesCopy.reviewOnGoogle,
        trailingIcon: Icons.open_in_new,
        onPressed: () {
          // Only a count, so the page opens without waiting for it, whether or not it's saved.
          unawaited(ref.read(datesRepositoryProvider).googleReviewOpened(dateId));
          openVenueLink(context, url);
        },
      );
}
