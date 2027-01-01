import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/core/theme/app_radius.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/widgets/date_status_pill.dart';
import 'package:eros_app/features/dates/presentation/widgets/date_facts.dart';
import 'package:eros_app/features/verification/presentation/widgets/verification_copy.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';

/// Card widget for displaying a date in list view
///
/// Per UI-3: Shows partner photo, name, facts (time/venue/activity), and status pill
/// Whole card taps through to detail screen
/// Action pills can optionally navigate directly to action-specific screens
class DateCard extends StatelessWidget {
  final DateSummary date;
  final String currentUserId;
  final VoidCallback onTap;
  final VoidCallback? onActionTap;

  const DateCard({
    super.key,
    required this.date,
    required this.currentUserId,
    required this.onTap,
    this.onActionTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Partner header with optional chat bubble
              _buildPartnerHeader(context),

              const SizedBox(height: 12),

              // Date facts (time, venue, activity)
              DateFacts(
                startTime: date.scheduledStart,
                venueName: date.venueName,
                venueAddress: date.venueAddress,
                activityName: date.activityName,
                dateId: date.dateId.toString(),
              ),

              const SizedBox(height: 12),

              // Status pill: whose turn it is
              _buildStatusPill(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPartnerHeader(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        // Partner photo
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.button),
            color: AppColors.primaryTint,
          ),
          clipBehavior: Clip.antiAlias,
          child: date.partnerThumbnailUrl != null
              ? CachedNetworkImage(
                  imageUrl: date.partnerThumbnailUrl!,
                  fit: BoxFit.cover,
                  placeholder: (context, url) => const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  errorWidget: (context, url, error) =>
                      _buildInitialAvatar(context, date.partnerName),
                )
              : _buildInitialAvatar(context, date.partnerName),
        ),

        const SizedBox(width: 12),

        // Partner name
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(date.partnerName, style: textTheme.headlineSmall),
              const SizedBox(height: 2),
              Text(_getStateBadgeText(), style: textTheme.bodySmall),
            ],
          ),
        ),

        // Chat bubble icon (if messaging exists in app)
        // Per UI-3: Only show if app has messaging
        // TODO: Add chat bubble if messaging feature exists
      ],
    );
  }

  Widget _buildInitialAvatar(BuildContext context, String name) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';

    return ColoredBox(
      color: AppColors.primaryTint,
      child: Center(
        child: Text(
          initial,
          style: Theme.of(context).textTheme.displaySmall?.copyWith(
                color: AppColors.primaryDeep,
              ),
        ),
      ),
    );
  }

  Widget _buildStatusPill() {
    final (pillText, tone) = _getStatePill();

    // Wrap in InkWell if it's the viewer's turn and onActionTap is provided
    if (_isViewersTurn() && onActionTap != null) {
      return InkWell(
        onTap: onActionTap,
        borderRadius: BorderRadius.circular(AppRadius.input),
        child: DateStatusPill(
          text: pillText,
          tone: tone,
          isClickable: true,
        ),
      );
    }

    return DateStatusPill(
      text: pillText,
      tone: tone,
    );
  }

  /// Returns true if the current state asks something of each person
  bool _isActionableState() {
    return date.state == DateState.awaitingAvailability ||
        date.state == DateState.awaitingDeposit ||
        date.state == DateState.awaitingVenueRanking ||
        date.state == DateState.awaitingPresenceConfirmation;
  }

  /// Returns true if the viewer still has this step to do
  bool _isViewersTurn() => _isActionableState() && !date.waitingForPartner;

  String _getStateBadgeText() {
    switch (date.state) {
      case DateState.awaitingAvailability:
        return 'Planning date';
      case DateState.awaitingDeposit:
        return 'Awaiting commitment';
      case DateState.awaitingVenueRanking:
        return 'Choosing venue';
      case DateState.venueAssigned:
      case DateState.venueConfirmationPending:
        return 'Booking in progress';
      case DateState.booked:
        return 'Booked';
      case DateState.awaitingPresenceConfirmation:
        return 'Confirm attendance';
      case DateState.ready:
        return 'Confirmed';
      case DateState.completed:
        return 'Completed';
      case DateState.cancelled:
        return 'Cancelled';
      case DateState.expired:
        return 'No longer active';
    }
  }

  (String, String) _getStatePill() {
    // Done their part: the same words as the detail screen.
    if (_isActionableState() && date.waitingForPartner) {
      return DatesCopy.statusPill(
        state: date.state,
        partnerName: date.partnerName,
        tokenCost: '', // only in the wording for someone who hasn't paid
        youSubmitted: true,
        youPaid: true,
        youRanked: true,
        youConfirmed: true,
      );
    }

    // The viewer must verify before this step's action (RFC-008 §5.3). Never about the partner.
    if (date.verificationRequired && _isViewersTurn()) {
      return (VerificationCopy.verifyToContinue, 'action');
    }

    // The viewer's turn, or nobody's. The detail screen adds the amount to pay.
    switch (date.state) {
      case DateState.awaitingAvailability:
        return ('Pick your times', 'action');

      case DateState.awaitingDeposit:
        return ('Commit with deposit', 'action');

      case DateState.awaitingVenueRanking:
        return ('Rank venues', 'action');

      case DateState.venueAssigned:
      case DateState.venueConfirmationPending:
        return ('Booking your spot', 'waiting');

      case DateState.booked:
        return (DatesCopy.bookedPill, 'neutral');

      case DateState.awaitingPresenceConfirmation:
        return ('Confirm you\'re coming', 'action');

      case DateState.ready:
        return ('You\'re both confirmed', 'success');

      case DateState.completed:
        return ('Completed', 'neutral');

      case DateState.cancelled:
        return ('Cancelled', 'muted');

      case DateState.expired:
        return ('No longer active', 'muted');
    }
  }
}
