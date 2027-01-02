import 'package:eros_app/core/constants/support_contact.dart';
import 'package:eros_app/features/dates/data/models/date_review.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';

/// Centralized copy for all date-related UI strings
///
/// Per §2 of dates-ui-tickets.md:
/// - Brand voice: warm, direct, unhurried
/// - Short sentences
/// - NO exclamation marks except on completed/ready screens
/// - NO em dashes anywhere in UI copy
/// - Partner referred to by {partnerName}, never "your match" or "them"
class DatesCopy {
  DatesCopy._();

  // ====================
  // EMPTY STATE (UI-2)
  // ====================

  static const String emptyStateHeading = 'What happens after you match?';

  static const List<String> emptyStateSteps = [
    'Pick the times you\'re both free',
    'You both commit with a small token deposit',
    'Rank three venues, we book the spot',
    'Confirm you\'re coming the day before',
    'Meet up and enjoy your date',
  ];

  static const String emptyStateButtonText = 'How Muse works';

  // ====================
  // STATUS PILLS (UI-3, UI-4)
  // ====================

  /// Get pill text for a given DateState
  /// Returns tuple: (pillText, tone)
  /// Tones: 'action', 'waiting', 'neutral', 'success', 'muted'
  static (String, String) statusPill({
    required DateState state,
    required String partnerName,
    required String tokenCost,
    required bool youSubmitted,
    required bool youPaid,
    required bool youRanked,
    required bool youConfirmed,
  }) {
    switch (state) {
      case DateState.awaitingAvailability:
        if (!youSubmitted) {
          return ('Pick your times', 'action');
        } else {
          return ('Waiting for $partnerName\'s times', 'waiting');
        }

      case DateState.awaitingDeposit:
        if (!youPaid) {
          return ('Commit with $tokenCost', 'action');
        } else {
          return ('Waiting for $partnerName to commit', 'waiting');
        }

      case DateState.awaitingVenueRanking:
        if (!youRanked) {
          return ('Rank your venues', 'action');
        } else {
          return ('Waiting for $partnerName\'s picks', 'waiting');
        }

      case DateState.venueAssigned:
      case DateState.venueConfirmationPending:
        return ('Booking your spot', 'waiting');

      case DateState.booked:
        return (bookedPill, 'neutral');

      case DateState.awaitingPresenceConfirmation:
        if (!youConfirmed) {
          return ('Confirm you\'re coming', 'action');
        } else {
          return ('Waiting for final confirmation', 'waiting');
        }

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

  /// A booked date still needs confirming, or both lose their deposit: never "all set".
  static const String bookedPill = 'You\'re booked. Confirm the day before';

  // ====================
  // STATUS PILL EXPLANATIONS (UI-4)
  // ====================

  /// [pastPresenceDeadline] is for a date still being confirmed after the deadline to: see
  /// [presenceAfterDeadline].
  static String statusPillExplanation(DateState state, {bool pastPresenceDeadline = false}) {
    switch (state) {
      case DateState.awaitingAvailability:
        return 'Both of you pick times you\'re free over the next three weeks. We find the earliest one that works for you both. If nothing overlaps you each get one more go. $availabilityDeadlineRule';

      case DateState.awaitingDeposit:
        return 'A small token deposit from each of you keeps the date real. If either of you cancels after both have paid, the person cancelling loses their deposit and the other gets theirs back. Miss the deadline and everything is refunded.';

      case DateState.awaitingVenueRanking:
        return 'We\'ve shortlisted venues near you both. Rank them and we\'ll book whichever you agree on most.';

      case DateState.venueAssigned:
      case DateState.venueConfirmationPending:
        return 'Our team is confirming your table. Nothing to do yet.';

      case DateState.booked:
        return 'Your table is booked. $presenceRule';

      case DateState.awaitingPresenceConfirmation:
        return 'Final check. ${pastPresenceDeadline ? presenceAfterDeadlineExplanation : presenceRule}';

      case DateState.ready:
        return 'All set. Enjoy it.';

      case DateState.completed:
      case DateState.cancelled:
      case DateState.expired:
        return '';
    }
  }

  // ====================
  // CTA PANEL (UI-4)
  // ====================

  static String ctaButtonText(DateState state, {required bool youPaid}) {
    switch (state) {
      case DateState.awaitingAvailability:
        return 'Pick your times';
      case DateState.awaitingDeposit:
        return youPaid ? '' : 'Commit'; // tokenCost appended in widget
      case DateState.awaitingVenueRanking:
        return 'Rank venues';
      case DateState.awaitingPresenceConfirmation:
        return 'I\'m coming';
      default:
        return '';
    }
  }

  static String ctaCaption({
    required DateState state,
    required String partnerName,
    required int availabilityRound,
    required bool youPaid,
    required bool youRanked,
    required bool youConfirmed,
  }) {
    switch (state) {
      case DateState.awaitingAvailability:
        if (availabilityRound == 2) {
          return 'No overlap last time. Round 2 of 2.';
        }
        return '';

      case DateState.awaitingDeposit:
        if (youPaid) {
          return 'You\'ve committed. Waiting for $partnerName.';
        }
        return ''; // Deadline countdown shown in widget

      case DateState.awaitingVenueRanking:
        if (youRanked) {
          return 'Waiting for $partnerName\'s picks';
        }
        return ''; // Deadline countdown shown in widget

      case DateState.awaitingPresenceConfirmation:
        if (youConfirmed) {
          return 'Waiting for $partnerName to confirm';
        }
        return 'Confirm you\'ll be there';

      case DateState.ready:
        return 'You\'re both confirmed. See you there.';

      default:
        return '';
    }
  }

  // ====================
  // AVAILABILITY PICKER (UI-5)
  // ====================

  /// The server's rule (`AVAILABILITY_WINDOW_HOURS`): change both together.
  static const String availabilityDeadlineRule =
      'You have four days from when you match. If either of you doesn\'t pick in time, the date '
      'ends and nobody has paid anything.';

  static const String availabilityDeadlineCaption =
      'If either of you hasn\'t picked by then, the date ends.';

  static String availabilitySent(String partnerName) =>
      'Your times are sent. Waiting for $partnerName.';

  static const String availabilityTitle = 'When are you free?';

  static String availabilitySubtitle(int round) =>
      'Round $round of 2. Pick at least 3 times.';

  /// "Dinner, about 2 hours". A length that isn't whole hours stays in minutes:
  /// "Coffee, about 90 minutes".
  static String availabilityDateSummary(String activityName, int durationMinutes) {
    if (durationMinutes % 60 != 0) return '$activityName, about $durationMinutes minutes';
    final hours = durationMinutes ~/ 60;
    return '$activityName, about $hours ${hours == 1 ? 'hour' : 'hours'}';
  }

  static String availabilityDayClosed(String activityName) =>
      'No $activityName places open this day';

  static const String availabilityDiscardConfirm = 'Discard changes?';

  static String availabilityCounter(int count, int required) =>
      '$count of $required free times picked';

  static String availabilityMarkedCount(int marked) =>
      '$marked marked (max 200)';

  static const String availabilitySendButton = 'Send my times';

  static String availabilityPartnerLegend(String partnerName) =>
      '$partnerName has already picked. Their free times are marked.';

  static String availabilityPartnerBusyHint(String partnerName) =>
      '$partnerName is busy then';

  static const String availabilityNoOverlapTitle = 'No overlap yet. Round 2 of 2.';

  static const String availabilityNoOverlapBody =
      'Neither of you picked the same time. Have one more go, and try marking more slots as free.';

  static String availabilityTimeFoundHeading(String timeRange) =>
      'You\'ve found a time: $timeRange';

  // ====================
  // DEPOSIT SHEET (UI-6)
  // ====================

  static const String depositHeading = 'Commit to your date';

  static const String depositRefundCaption =
      'Refunded in full if the date falls through before you both commit.';

  static String depositBalanceLabel(String balance) => 'Your balance: $balance';

  static const String depositTopUpButton = 'Top up tokens';

  static String depositPartnerStatus(String partnerName, bool paid) =>
      '$partnerName: ${paid ? 'committed' : 'pending'}';

  static const String depositDeadlineCaption =
      'If either of you hasn\'t committed by then, the date expires and any deposit is refunded.';

  /// The viewer has already paid for a date that overlaps this one. Only ever shown to them.
  static const String depositOverlapTitle = 'This overlaps a date you\'ve already paid for';

  static const String depositOverlapBody =
      'You haven\'t been charged. To go on this date, cancel the other one first. If you\'re keeping '
      'the other one, cancel this date.';

  static const String depositOverlapClose = 'Close';

  static const String depositSuccessBothPaid = 'You\'re both in';

  static String depositSuccessWaiting(String partnerName) =>
      'Committed. Waiting for $partnerName.';

  // ====================
  // VENUE RANKING (UI-7)
  // ====================

  static const String venueRankingTitle = 'Rank your venues';

  static const String venueRankingSubtitle =
      'Drag to order. We\'ll book the one you both like most.';

  static const String venueRankingSingleCaption =
      'Only one venue is available right now. Confirm to continue.';

  static const String venueRankingConfirmSingle = 'Confirm venue';

  static String venueRankingReadOnly(String partnerName) =>
      'Your ranking is in. Waiting for $partnerName.';

  static const String venueRankingSendButton = 'Send my ranking';

  static String venueAssignedHeading(String venueName) => 'It\'s $venueName';

  static const String venueAssignedButton = 'Back to your date';

  static String venueRankingSent(String partnerName) =>
      'Ranking sent. Waiting for $partnerName.';

  static const String venueStillSorting =
      'We\'re still sorting venues for this date. Try again shortly.';

  // ====================
  // VENUE PRICE AND MENU (DP-F8)
  // ====================

  static const String venueSeeMenu = 'See menu';

  static const String venueLinkFailed = 'Could not open link';

  // ====================
  // BOOKING CARD (UI-8)
  // ====================

  static const String bookingDirections = 'Directions';

  static const String bookingAddToCalendar = 'Add to calendar';

  static const String bookingNothingToDo = 'Nothing to do yet.';

  static String bookingReference(String reference) => 'Booking ref $reference';

  static const String bookingMapsFailed = 'Could not open maps';

  static const String bookingConfirmingCaption =
      'We\'re confirming your table. You\'ll see the booking here once it\'s done.';

  static String bookingCalendarTitle(String partnerName, String venueName) =>
      'Date with $partnerName at $venueName';

  // ====================
  // PRESENCE CONFIRMATION (UI-8)
  // ====================

  /// What happens without a confirmation. The server's rule (RFC-002 §9): whoever hasn't confirmed
  /// 3 hours before the start isn't refunded.
  static const String presenceRule =
      'You both confirm you\'re coming from 24 hours before, and at least 3 hours before it starts. '
      'If either of you doesn\'t, the date is cancelled and whoever didn\'t confirm loses their deposit.';

  static String presenceOpens(String time) => 'You can confirm you\'re coming from $time.';

  static String presenceDeadline(String time) =>
      'Confirm by $time. If you don\'t, the date is cancelled and you lose your deposit.';

  /// Instead of [presenceRule] and [presenceDeadline] once the deadline has passed. The server ends
  /// an unconfirmed date then, unless its table was only booked after the deadline: that date goes
  /// ahead and costs nobody a deposit. It says nothing about deposits, because the app may not have
  /// heard yet that the date has ended.
  static String presenceAfterDeadline(String partnerName) =>
      'Let $partnerName know you\'re coming.';

  /// [presenceAfterDeadline], in the status explanation, which people can also open once they've
  /// confirmed.
  static const String presenceAfterDeadlineExplanation =
      'You can message each other once you\'ve both confirmed.';

  static String presencePartnerConfirmed(String partnerName) => '$partnerName has confirmed.';

  static const String presenceButtonText = 'I\'m coming';

  static String presenceConfirmedWaiting(String partnerName) =>
      'Confirmed. Waiting for $partnerName.';

  static const String presenceBothConfirmed = 'You\'re both confirmed';

  // ====================
  // PUSH PERMISSION PROMPT (RFC-006 §6.4)
  // ====================

  static String pushPromptLikedBody(String partnerName) =>
      'Turn on notifications and we\'ll tell you if $partnerName likes you back.';

  static String pushPromptTimesSentBody(String partnerName) =>
      'Your times are sent. Turn on notifications and we\'ll tell you when your date with '
      '$partnerName needs you.';

  static String pushPromptBody(String partnerName) =>
      'Turn on notifications so you don\'t miss $partnerName\'s messages.';

  /// Shown straight after the deposit is paid, so it also says that it was.
  static String pushPromptReminderBody(String partnerName) =>
      'Your deposit is in. Turn on notifications and we\'ll remind you to confirm your date with '
      '$partnerName, so you don\'t lose it.';

  static const String pushPromptTurnOn = 'Turn on notifications';

  static const String pushPromptLater = 'Not now';

  // ====================
  // CANCEL FLOW (UI-9)
  // ====================

  static const String cancelPreCommitmentTitle = 'Cancel this date?';

  static String cancelPreCommitmentBody(String partnerName) =>
      'Anything you\'ve paid comes straight back to you. $partnerName will be told the date is off.';

  static const String cancelPostCommitmentTitle =
      'Cancel and lose your deposit?';

  /// The canceller's deposit is kept, not passed on: the partner only gets their own back.
  static String cancelPostCommitmentBody(String partnerName, String tokenCost) =>
      'You\'ve both paid, so if you cancel now you lose your deposit ($tokenCost). $partnerName '
      'gets theirs back.';

  static const String cancelLateExtra = 'This is a late cancellation.';

  static const String cancelReasonPlaceholder = 'Add a note (optional)';

  static const String cancelKeepButton = 'Keep the date';

  static const String cancelConfirmButton = 'Cancel date';

  static String cancelRefund(String amount) => '$amount tokens refunded to your wallet.';

  static const String cancelSomethingChanged = 'Something changed. Updated.';

  // ====================
  // TERMINAL PANELS (UI-10)
  // ====================

  /// A date finishes when its time is over, whoever came, so this never says they met.
  static const String completedHeading = 'Your date has finished';

  static const String cancelledHeading = 'This date was cancelled';

  static const String cancelledBody =
      'If you had a deposit in play, check your wallet for any refund.';

  static const String expiredHeading = 'This date didn\'t work out';

  static const String expiredBody =
      'This can happen when times don\'t overlap, a deadline passes, or no venue was available. Don\'t worry, any deposit has been fully refunded.';

  static const String terminalBackButton = 'Back to dates';

  // ====================
  // AFTER A DATE
  // ====================

  static String afterDatePromptTitle(String partnerName) => 'How was your date with $partnerName?';

  /// [waiting] is how many more dates are in the stack behind this one.
  static String afterDatePromptBody({required int waiting}) =>
      waiting == 0 ? 'Share your number, or leave a review.' : 'Share your number or review it. $waiting more to go.';

  static const String afterDatePromptClose = 'Close';

  static const String afterDateTitle = 'After your date';

  static const String shareTitle = 'Share your number';

  static String shareBody(String partnerName) =>
      'If it went well, give $partnerName your number. It\'s up to you, and only $partnerName will see it.';

  static String shareBackBody(String partnerName) =>
      '$partnerName can\'t see yours unless you share it too. It\'s up to you.';

  static const String shareStart = 'Share my number';
  static String shareTheirs(String partnerName) => '$partnerName\'s number';
  static const String shareCopy = 'Copy number';
  static const String shareCopied = 'Number copied';
  static String shareSaveBy(String day) => 'Save it. It\'s only shown here until $day.';
  static String shareMine(String partnerName) => '$partnerName can see your number:';
  static const String shareStop = 'Stop sharing';
  static const String shareStopFailed = 'We couldn\'t stop sharing your number. Please try again.';

  static String shareConfirmTitle(String partnerName) => 'Share your number with $partnerName?';
  static const String shareConfirmCheck = 'Is this right?';

  static String shareConfirmBody(String partnerName) =>
      '$partnerName will see it straight away. You can stop sharing later, but $partnerName may have saved it by then.';

  static const String shareConfirm = 'Yes, share it';
  static const String shareChangeNumber = 'Change number';
  static const String shareNotNow = 'Not now';
  static const String shareFailed = 'We couldn\'t share your number. Please try again.';

  static const String reviewTitle = 'Review your date';

  static String reviewGoogleTitle(String? venueName) => 'Review ${venueName ?? 'the venue'} on Google';

  static const String reviewGoogleBody =
      'Leave an honest review. It\'s public, under your Google name.';

  static const String reviewHeading = 'How was your date?';

  static const String reviewPrompt = 'Tell us if you met, and how the venue was.';

  static const String reviewStart = 'Leave a review';

  static String reviewPrivate(String partnerName) => '$partnerName won\'t see your answers.';

  static const String reviewOutcomeQuestion = 'Did you both make it?';

  static String reviewOutcome(DateOutcome outcome, String partnerName) => switch (outcome) {
        DateOutcome.met => 'Yes, we met',
        DateOutcome.partnerNoShow => '$partnerName didn\'t come',
        DateOutcome.didNotGo => 'I didn\'t go',
      };

  static String reviewVenueQuestion(String venueName) => 'How was $venueName?';

  static const String reviewOverall = 'Overall';
  static const String reviewAtmosphere = 'Atmosphere';
  static const String reviewValue = 'Value';
  static const String reviewGoAgain = 'Would you go again?';
  static const String reviewYes = 'Yes';
  static const String reviewNo = 'No';
  static const String reviewNoteHint = 'Anything else about the venue? (optional)';

  static const String reviewNotePrivacy =
      'Our team reads this. We may share it with the venue, without your name.';

  static const String reviewSend = 'Send';
  static const String reviewSkipVenue = 'Skip rating the venue';
  static const String reviewDone = 'Done';
  static const String reviewOnGoogle = 'Review on Google';

  static const String reviewChooseOutcome = 'Choose what happened first.';
  static const String reviewVenueIncomplete = 'Rate everything about the venue, or skip it.';
  static const String reviewFailed = 'We couldn\'t send your review. Please try again.';
  static const String reviewClosed = 'This date can\'t be reviewed any more.';

  /// What a saved review is answered with, in the sheet and afterwards on the date.
  ///
  /// The Google line asks for an honest review, and is the same whatever they rated the venue. The
  /// no-show line promises nothing about the deposit: the team looks into each one.
  static ({String heading, String? body}) reviewThanks(DateReview review, {required String? venueName}) =>
      switch (review.outcome) {
        DateOutcome.partnerNoShow => (
            heading: 'We\'re sorry that happened',
            body: 'Our team will look into it. For anything about your deposit, email '
                '${SupportContact.email}.',
          ),
        DateOutcome.met when review.googleReviewUrl != null => (
            heading: 'Thanks for your review',
            body: 'You can also leave ${venueName ?? 'the venue'} an honest review on Google. '
                'It\'s public, under your Google name.',
          ),
        DateOutcome.met => (heading: 'Thanks for your review', body: null),
        DateOutcome.didNotGo || null => (heading: 'Thanks for telling us', body: null),
      };

  // ====================
  // MATCH HANDOFF (UI-11)
  // ====================

  static String matchHandoffBanner(String partnerName) =>
      'Your date with $partnerName is ready to plan';

  static const String matchHandoffButton = 'Plan the date';

  static String matchHandoffTopBanner(String partnerName) =>
      'You matched with $partnerName. First, pick your times.';

  // ====================
  // HISTORY (UI-3)
  // ====================

  static const String historyTitle = 'History';

  static const String historyTabPast = 'Past';

  static const String historyTabCancelled = 'Cancelled';

  static const String historyEmptyPast = 'No past dates yet';

  static const String historyEmptyCancelled = 'Nothing here. That\'s a good sign.';

  // ====================
  // GENERAL
  // ====================

  static const String howMuseWorksButton = 'How Muse works';

  static const String reportProblem = 'Report a problem';

  static const String cancelDate = 'Cancel date';

  static const String errorRetry = 'Something went wrong. Please try again.';

  static const String errorConnection = 'Unable to connect. Please check your internet connection.';

  static const String errorDateNotAvailable = 'This date is no longer available.';
}
