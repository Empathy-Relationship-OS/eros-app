import 'package:add_2_calendar/add_2_calendar.dart' as calendar;
import 'package:flutter/material.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/core/theme/app_radius.dart';
import 'package:eros_app/core/widgets/app_button.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/widgets/date_formats.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/dates/presentation/widgets/venue_links.dart';
import 'package:eros_app/features/dates/presentation/widgets/venue_price_and_menu.dart';

/// UI-8: where and when, on the date screen from the moment a venue is assigned until the date
/// ends.
///
/// Until the team has booked the table ([DateState.venueAssigned],
/// [DateState.venueConfirmationPending]) it says so, and leaves out the booking reference,
/// directions and calendar, because the venue may still change. Confirming attendance is in
/// `PresencePanel`.
class BookingCard extends StatelessWidget {
  final DateDetail dateDetail;

  const BookingCard({super.key, required this.dateDetail});

  /// The states the card belongs to.
  static bool showsFor(DateState state) => switch (state) {
        DateState.venueAssigned ||
        DateState.venueConfirmationPending ||
        DateState.booked ||
        DateState.awaitingPresenceConfirmation ||
        DateState.ready =>
          true,
        _ => false,
      };

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final secondary = textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary);
    final beingBooked = dateDetail.state == DateState.venueAssigned ||
        dateDetail.state == DateState.venueConfirmationPending;
    final start = dateDetail.scheduledStart;
    final end = dateDetail.endTime;
    final address = dateDetail.venueAddress;
    final reference = dateDetail.bookingReference;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(dateDetail.venueName ?? 'Venue TBD', style: textTheme.titleLarge),
          VenuePriceAndMenu(
            priceRange: dateDetail.venuePriceRange,
            menuUrl: dateDetail.venueMenuUrl,
          ),
          if (address != null) ...[
            const SizedBox(height: 4),
            Text(address, style: secondary),
          ],
          if (start != null && end != null) ...[
            const SizedBox(height: 4),
            Text(DateFormats.formatDateTimeRange(start, end), style: secondary),
          ],
          if (beingBooked) ...[
            const SizedBox(height: 12),
            Text(DatesCopy.bookingConfirmingCaption, style: secondary),
          ] else ...[
            if (reference != null) ...[
              const SizedBox(height: 12),
              Text(DatesCopy.bookingReference(reference), style: textTheme.titleSmall),
            ],
            const SizedBox(height: 16),
            if (address != null) ...[
              AppButton(
                label: DatesCopy.bookingDirections,
                icon: Icons.directions,
                kind: AppButtonKind.secondary,
                onPressed: () => openVenueInMaps(context, name: dateDetail.venueName, address: address),
              ),
              const SizedBox(height: 8),
            ],
            if (start != null && end != null)
              AppButton(
                label: DatesCopy.bookingAddToCalendar,
                icon: Icons.event,
                kind: AppButtonKind.secondary,
                onPressed: () => _addToCalendar(start, end),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _addToCalendar(DateTime start, DateTime end) async {
    await calendar.Add2Calendar.addEvent2Cal(
      calendar.Event(
        title: DatesCopy.bookingCalendarTitle(
          dateDetail.partnerName,
          dateDetail.venueName ?? 'Date',
        ),
        description: 'Date with ${dateDetail.partnerName}',
        location: dateDetail.venueAddress,
        startDate: start,
        endDate: end,
      ),
    );
  }
}
