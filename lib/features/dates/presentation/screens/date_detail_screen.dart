import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import 'package:eros_app/core/navigation/app_navigator.dart';
import 'package:eros_app/core/time/server_clock.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/core/theme/app_radius.dart';
import 'package:eros_app/core/widgets/app_button.dart';
import 'package:eros_app/core/auth/auth_service.dart';
import 'package:eros_app/features/chat/presentation/widgets/date_chat_entry.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/providers/date_detail_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/date_verification_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/presence_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/venue_ranking_provider.dart';
import 'package:eros_app/features/dates/presentation/widgets/date_status_pill.dart';
import 'package:eros_app/features/dates/presentation/widgets/date_stepper.dart';
import 'package:eros_app/features/dates/presentation/widgets/date_verification_wall.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/dates/presentation/widgets/deadline_countdown.dart';
import 'package:eros_app/features/dates/presentation/widgets/token_amount.dart';
import 'package:eros_app/features/dates/presentation/widgets/cancel_date_dialog.dart';
import 'package:eros_app/features/dates/presentation/widgets/terminal_panel.dart';
import 'package:eros_app/features/dates/presentation/widgets/error_state_widget.dart';
import 'package:eros_app/features/dates/presentation/widgets/venue_price_and_menu.dart';
import 'package:eros_app/features/dates/presentation/widgets/after_date_section.dart';
import 'package:eros_app/features/dates/presentation/widgets/booking_card.dart';
import 'package:eros_app/features/dates/presentation/widgets/date_formats.dart';
import 'package:eros_app/features/dates/presentation/widgets/presence_panel.dart';
import 'package:eros_app/features/dates/presentation/widgets/refresh_at.dart';
import 'package:eros_app/features/dates/presentation/screens/availability_picker_screen.dart';
import 'package:eros_app/features/dates/presentation/screens/deposit_sheet.dart';
import 'package:eros_app/features/dates/presentation/screens/venue_ranking_screen.dart';
import 'package:eros_app/features/home/presentation/screens/home_screen.dart';
import 'package:eros_app/features/matching/presentation/screens/public_profile_view_screen.dart';
import 'package:eros_app/features/safety/presentation/profile_safety_flow.dart';
import 'package:eros_app/features/safety/presentation/report_flow.dart';
import 'package:eros_app/features/safety/presentation/widgets/safety_copy.dart';

/// Date detail screen showing full date info, stepper, and CTA panel
///
/// Per UI-4: Partner header, facts, status pill, stepper, and state-based CTA
class DateDetailScreen extends ConsumerStatefulWidget {
  final String dateId;

  const DateDetailScreen({
    super.key,
    required this.dateId,
  });

  @override
  ConsumerState<DateDetailScreen> createState() => _DateDetailScreenState();
}

class _DateDetailScreenState extends ConsumerState<DateDetailScreen> with RouteAware {
  ModalRoute<dynamic>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null && route != _route) {
      if (_route != null) appPageRouteObserver.unsubscribe(this);
      _route = route;
      appPageRouteObserver.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    appPageRouteObserver.unsubscribe(this);
    super.dispose();
  }

  /// Something shown on top of this screen closed: the availability picker, the deposit sheet,
  /// the venue ranking screen the sheet opens once both have paid, a dialog. Any of them may have
  /// moved the date on, so refetch rather than show a step that's already done.
  @override
  void didPopNext() {
    ref.read(dateDetailProvider(widget.dateId).notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final detailState = ref.watch(dateDetailProvider(widget.dateId));
    final authService = ref.watch(authServiceProvider);

    return Scaffold(
      body: SafeArea(
        child: _buildBody(context, detailState, authService),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    DateDetailState state,
    AuthService authService,
  ) {
    // Loading state
    if (state.isLoading && state.dateDetail == null) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    // Error state
    if (state.hasError && state.dateDetail == null) {
      return ErrorStateWidget(
        error: Exception(state.errorMessage ?? 'Unknown error'),
        onRetry: () {
          ref.read(dateDetailProvider(widget.dateId).notifier).refresh();
        },
        onGoBack: () => Navigator.of(context).pop(),
      );
    }

    // Date detail loaded
    final dateDetail = state.dateDetail;
    if (dateDetail == null) {
      return const SizedBox.shrink();
    }

    final currentUid = authService.currentUser?.uid ?? '';
    final walled = ref.watch(dateVerificationWallProvider(widget.dateId)) &&
        _viewerHasAction(dateDetail, currentUid);

    return Stack(
      children: [
        // Main content
        CustomScrollView(
          slivers: [
            // Partner header with date facts
            SliverToBoxAdapter(
              child: _buildHeader(context, dateDetail, currentUid),
            ),

            // Status pill
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: _buildStatusPill(dateDetail, currentUid),
              ),
            ),

            // Where and when, once there's a venue
            if (BookingCard.showsFor(dateDetail.state))
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: BookingCard(dateDetail: dateDetail),
                ),
              ),

            // Sharing numbers, the review and the Google review. Not for someone who reported it.
            if (dateDetail.state == DateState.completed &&
                !dateDetail.youReported &&
                !dateDetail.yourRefundUnderReview)
              SliverToBoxAdapter(
                child: AfterDateSection(
                  dateId: widget.dateId,
                  partnerName: dateDetail.partnerName,
                  venueName: dateDetail.venueName,
                ),
              ),

            // Stepper
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: _buildStepper(dateDetail, currentUid),
              ),
            ),

            // Spacer for CTA panel
            SliverToBoxAdapter(
              child: SizedBox(
                height: (walled ? _wallPanelHeight : _panelHeight(dateDetail.state)) +
                    DateChatEntry.reservedHeight(dateDetail.chat),
              ),
            ),
          ],
        ),

        // CTA panel pinned to bottom
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _buildCTAPanel(context, dateDetail, currentUid, walled: walled),
        ),

        // Back button overlay
        Positioned(
          top: 16,
          left: 16,
          child: CircleAvatar(
            backgroundColor: AppColors.white,
            child: IconButton(
              icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ),

        // Overflow menu overlay: "Report and block" on any non-terminal date the viewer hasn't
        // reported (CH-F5), with "Cancel date" when cancellable. No menu with neither.
        if (!dateDetail.state.isTerminal &&
            (_shouldShowOverflowMenu(dateDetail) || !dateDetail.youReported))
          Positioned(
            top: 16,
            right: 16,
            child: CircleAvatar(
              backgroundColor: AppColors.white,
              child: PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: AppColors.textPrimary),
                onSelected: (value) {
                  if (value == 'cancel') {
                    _showCancelDialog(context, dateDetail, currentUid);
                  } else if (value == 'report') {
                    openReportFlow(context, ref, dateDetail: dateDetail);
                  }
                },
                itemBuilder: (context) => [
                  if (_shouldShowOverflowMenu(dateDetail))
                    const PopupMenuItem(
                      value: 'cancel',
                      child: Text('Cancel date'),
                    ),
                  if (!dateDetail.youReported)
                    const PopupMenuItem(
                      value: 'report',
                      child: Text(SafetyCopy.reportAndBlock),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, DateDetail dateDetail, String currentUid) {
    // Determine partner's userId
    final partnerId = dateDetail.user1Id == currentUid
        ? dateDetail.user2Id
        : dateDetail.user1Id;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.divider),
      ),
      child: Stack(
        children: [
          IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Large partner photo on the left (tappable)
            GestureDetector(
              onTap: () async {
                // Navigate to public profile view screen
                final exit = await Navigator.of(context).push<DatePartnerSafetyExit>(
                  MaterialPageRoute(
                    builder: (context) => PublicProfileViewScreen(
                      userId: partnerId,
                      matchId: dateDetail.matchId,
                      isFromLast24Hours: false,
                      hideActionButtons: true, // Already matched, viewing from date screen
                      date: dateDetail,
                    ),
                  ),
                );
                if (exit != null && context.mounted) {
                  _onPartnerSafetyExit(context, exit, dateDetail, currentUid);
                }
              },
              child: Container(
                width: 140,
                color: AppColors.primaryTint,
                child: dateDetail.partnerThumbnailUrl != null
                    ? CachedNetworkImage(
                        imageUrl: dateDetail.partnerThumbnailUrl!,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => const Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        errorWidget: (context, url, error) => _buildInitialAvatar(
                          context,
                          dateDetail.partnerName,
                          140,
                        ),
                      )
                    : _buildInitialAvatar(context, dateDetail.partnerName, 140),
              ),
            ),

            // Partner name and date facts on the right, clear of the menu
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 40, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Partner name
                    Text(
                      dateDetail.partnerName,
                      style: Theme.of(context).textTheme.displaySmall,
                    ),
                    const SizedBox(height: 12),

                    // Date facts inline
                    if (dateDetail.scheduledStart != null) ...[
                      _buildInlineFact(
                        context,
                        Icons.calendar_today,
                        _formatDateTime(dateDetail.scheduledStart!),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (dateDetail.venueName != null) ...[
                      _buildInlineFact(
                        context,
                        Icons.location_on,
                        dateDetail.venueName!,
                      ),
                      // Lines up with the venue name, past the fact's icon. The booking card has
                      // them while it's on the screen.
                      if (!BookingCard.showsFor(dateDetail.state))
                        Padding(
                          padding: const EdgeInsets.only(left: 22),
                          child: VenuePriceAndMenu(
                            priceRange: dateDetail.venuePriceRange,
                            menuUrl: dateDetail.venueMenuUrl,
                          ),
                        ),
                      const SizedBox(height: 8),
                    ],
                    _buildInlineFact(
                      context,
                      Icons.local_bar,
                      dateDetail.activityName,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
          ),
          // "Report" and "Block" on the partner (CF-F4). At the bottom, clear of the screen's
          // own menu over the top corner.
          if (showDatePartnerSafety(dateDetail))
            Positioned(
              bottom: 0,
              right: 0,
              child: ProfileSafetyMenu(
                reportLabel: datePartnerReportLabel(dateDetail),
                onReport: () => _partnerSafety(
                    context, dateDetail, partnerId, currentUid, ProfileSafetyAction.report),
                onBlock: () => _partnerSafety(
                    context, dateDetail, partnerId, currentUid, ProfileSafetyAction.block),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _partnerSafety(
    BuildContext context,
    DateDetail dateDetail,
    String partnerId,
    String currentUid,
    ProfileSafetyAction action,
  ) async {
    final exit = await runDatePartnerSafety(
      context,
      ref,
      date: dateDetail,
      partnerId: partnerId,
      action: action,
    );
    if (exit != null && context.mounted) {
      _onPartnerSafetyExit(context, exit, dateDetail, currentUid);
    }
  }

  /// After a report or block on the partner they're hidden, so the date screen closes (the
  /// lists are already refetched). A block refused for a date in progress opens the cancel
  /// dialog instead.
  void _onPartnerSafetyExit(
    BuildContext context,
    DatePartnerSafetyExit exit,
    DateDetail dateDetail,
    String currentUid,
  ) {
    switch (exit) {
      case DatePartnerSafetyExit.hidden:
        Navigator.of(context).maybePop();
      case DatePartnerSafetyExit.cancelDate:
        _showCancelDialog(context, dateDetail, currentUid);
    }
  }

  Widget _buildStatusPill(DateDetail dateDetail, String currentUid) {
    final (pillText, tone) = DatesCopy.statusPill(
      state: dateDetail.state,
      partnerName: dateDetail.partnerName,
      tokenCost: TokenAmount.formatTokenAmount(dateDetail.tokenCost),
      youSubmitted: dateDetail.youSubmittedTimes,
      youPaid: _hasUserPaid(dateDetail, currentUid),
      youRanked: dateDetail.myRankings.isNotEmpty,
      youConfirmed: _hasUserConfirmed(dateDetail, currentUid),
    );

    return DateStatusPill(
      text: pillText,
      tone: tone,
      onInfoTap: () => _showStatusExplanation(context, dateDetail),
    );
  }

  Widget _buildStepper(DateDetail dateDetail, String currentUid) {
    return DateStepper(
      timeline: dateDetail.timeline,
      compact: false,
    );
  }

  /// Room the wall needs above the bottom of the scroll view, so nothing hides behind it.
  static const double _wallPanelHeight = 200;

  /// Room the bottom panel needs, for the same reason. Picking times and confirming say what
  /// happens if you don't.
  static double _panelHeight(DateState state) => switch (state) {
        DateState.awaitingPresenceConfirmation => 260,
        DateState.awaitingAvailability => 200,
        DateState.completed => 160,
        _ => 120,
      };

  Widget _buildCTAPanel(
    BuildContext context,
    DateDetail dateDetail,
    String currentUid, {
    required bool walled,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: AppColors.cardBackground,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      // The chat entry sits outside the state switch, so it survives a venue change (RFC-006 §6.1)
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DateChatEntry(dateDetail: dateDetail),
          // The wall takes the current step's action only. Cancel and report stay in the
          // overflow menu, untouched (RFC-008 D-6).
          if (walled)
            DateVerificationWall(
              dateId: widget.dateId,
              deadline: _stepDeadline(dateDetail),
            )
          else
            _buildCTAContent(context, dateDetail, currentUid),
        ],
      ),
    );
  }

  Widget _buildCTAContent(BuildContext context, DateDetail dateDetail, String currentUid) {
    switch (dateDetail.state) {
      case DateState.awaitingAvailability:
        return _buildAvailabilityCTA(context, dateDetail);

      case DateState.awaitingDeposit:
        return _buildDepositCTA(context, dateDetail, currentUid);

      case DateState.awaitingVenueRanking:
        return _buildVenueRankingCTA(context, dateDetail, currentUid);

      case DateState.venueAssigned:
      case DateState.venueConfirmationPending:
        return Text(
          DatesCopy.bookingNothingToDo,
          style: _hintStyle(context),
          textAlign: TextAlign.center,
        );

      case DateState.booked:
        final opensAt = dateDetail.presenceOpensAt;
        if (opensAt == null) return const SizedBox.shrink();
        return RefreshAt(
          time: opensAt,
          onReached: () => ref.read(dateDetailProvider(widget.dateId).notifier).refresh(),
          child: Text(
            DatesCopy.presenceOpens(DateFormats.formatDateTime(opensAt)),
            style: _hintStyle(context),
            textAlign: TextAlign.center,
          ),
        );

      case DateState.awaitingPresenceConfirmation:
        return PresencePanel(dateDetail: dateDetail, currentUid: currentUid);

      case DateState.ready:
        return _buildReadyCTA(context, dateDetail);

      case DateState.completed:
      case DateState.cancelled:
      case DateState.expired:
        return TerminalPanel(
          state: dateDetail.state,
          finishedAt: dateDetail.updatedAt,
          refundUnderReview: dateDetail.yourRefundUnderReview,
          // Once reported, there's nothing more to report: the backend would answer 409.
          onReport: dateDetail.youReported
              ? null
              : () => openReportFlow(context, ref, dateDetail: dateDetail),
          onBackToDates: () {
            // Pop until we reach HomeScreen and ensure Dates tab is selected
            Navigator.of(context).popUntil((route) => route.isFirst);
            // Replace the current route with HomeScreen showing Dates tab
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (context) => const HomeScreen(initialIndex: 1),
              ),
            );
          },
        );
    }
  }

  Widget _buildAvailabilityCTA(BuildContext context, DateDetail dateDetail) {
    final submitted = dateDetail.youSubmittedTimes;
    final hints = [
      if (submitted)
        DatesCopy.availabilitySent(dateDetail.partnerName)
      else ...[
        if (dateDetail.availabilityRound == 2) 'No overlap last time. Round 2 of 2.',
        if (dateDetail.availabilityDeadline != null) DatesCopy.availabilityDeadlineCaption,
      ],
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (dateDetail.availabilityDeadline != null) ...[
          Center(
            child: DeadlineCountdown(
              deadline: dateDetail.availabilityDeadline!,
              onExpired: () {
                ref.read(dateDetailProvider(widget.dateId).notifier).refresh();
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        for (final hint in hints) ...[
          Text(
            hint,
            style: _hintStyle(context),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
        ],
        AppButton(
          label: submitted ? 'Change your times' : 'Pick your times',
          kind: submitted ? AppButtonKind.secondary : AppButtonKind.primary,
          onPressed: () => _navigateToAvailabilityPicker(context, dateDetail),
        ),
      ],
    );
  }

  void _navigateToAvailabilityPicker(BuildContext context, DateDetail dateDetail) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => AvailabilityPickerScreen(
          dateId: widget.dateId,
          round: dateDetail.availabilityRound,
        ),
      ),
    );
  }

  void _navigateToVenueRanking(BuildContext context, DateDetail dateDetail, bool hasRanked) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => VenueRankingScreen(
          dateId: widget.dateId,
          rankingDeadline: dateDetail.rankingDeadline,
          readOnly: hasRanked,
        ),
      ),
    );
  }

  Widget _buildDepositCTA(BuildContext context, DateDetail dateDetail, String currentUid) {
    final youPaid = _hasUserPaid(dateDetail, currentUid);

    if (youPaid) {
      // User has paid, show waiting message
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (dateDetail.depositDeadline != null)
            DeadlineCountdown(
              deadline: dateDetail.depositDeadline!,
              onExpired: () {
                ref.read(dateDetailProvider(widget.dateId).notifier).refresh();
              },
            ),
          const SizedBox(height: 12),
          Text(
            'You\'ve committed. Waiting for ${dateDetail.partnerName}.',
            style: _hintStyle(context),
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    // User has not paid, show deposit button
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (dateDetail.depositDeadline != null) ...[
          DeadlineCountdown(
            deadline: dateDetail.depositDeadline!,
            onExpired: () {
              ref.read(dateDetailProvider(widget.dateId).notifier).refresh();
            },
          ),
          const SizedBox(height: 12),
        ],
        AppButton(
          label: 'Commit ${TokenAmount.formatTokenAmount(dateDetail.tokenCost)}',
          onPressed: () => _showDepositSheet(context, dateDetail, currentUid),
        ),
      ],
    );
  }

  Widget _buildVenueRankingCTA(BuildContext context, DateDetail dateDetail, String currentUid) {
    final hasRanked = dateDetail.myRankings.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (dateDetail.rankingDeadline != null) ...[
          DeadlineCountdown(
            deadline: dateDetail.rankingDeadline!,
            onExpired: () {
              ref.read(dateDetailProvider(widget.dateId).notifier).refresh();
            },
          ),
          const SizedBox(height: 12),
        ],
        if (hasRanked) ...[
          Text(
            'Waiting for ${dateDetail.partnerName}\'s picks',
            style: _hintStyle(context),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
        ],
        AppButton(
          label: hasRanked ? 'View your ranking' : 'Rank venues',
          kind: hasRanked ? AppButtonKind.secondary : AppButtonKind.primary,
          onPressed: () => _navigateToVenueRanking(context, dateDetail, hasRanked),
        ),
      ],
    );
  }

  Widget _buildReadyCTA(BuildContext context, DateDetail dateDetail) {
    return Text(
      'You\'re both confirmed. See you there.',
      style: _hintStyle(context),
      textAlign: TextAlign.center,
    );
  }

  void _showStatusExplanation(BuildContext context, DateDetail dateDetail) {
    final explanation = DatesCopy.statusPillExplanation(
      dateDetail.state,
      pastPresenceDeadline: dateDetail.isPastPresenceDeadline(ServerClock.instance.now()),
    );
    if (explanation.isEmpty) return;

    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(explanation, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 24),
            AppButton(
              label: 'Got it',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }

  void _showCancelDialog(BuildContext context, DateDetail dateDetail, String currentUid) {
    showDialog(
      context: context,
      builder: (context) => CancelDateDialog(
        dateId: widget.dateId,
        dateDetail: dateDetail,
        partnerName: dateDetail.partnerName,
        currentUid: currentUid,
      ),
    );
  }

  /// Whether the viewer has something to do on the current step: the actions the
  /// verification gate blocks (RFC-008 §5.3). Waiting on the partner isn't one.
  ///
  /// Called only while the wall is up. The detail doesn't say what the viewer has done on
  /// each step, so the step's own read says it. Until that read loads, the step counts as
  /// still to do, so the wall errs towards showing.
  bool _viewerHasAction(DateDetail dateDetail, String currentUid) {
    switch (dateDetail.state) {
      case DateState.awaitingAvailability:
        // Times already sent can still be changed until the partner answers, and changing
        // them is a gated action too.
        return true;
      case DateState.awaitingDeposit:
        return !_hasUserPaid(dateDetail, currentUid);
      case DateState.awaitingVenueRanking:
        // A sent ranking can't be changed: viewing it is a read.
        final options = ref.watch(venueOptionsProvider(widget.dateId)).valueOrNull;
        return options == null || options.myRankings.isEmpty;
      case DateState.awaitingPresenceConfirmation:
        final presence = ref.watch(presenceProvider(widget.dateId)).valueOrNull;
        return presence == null || !presence.me(currentUid).confirmed;
      case DateState.venueAssigned:
      case DateState.venueConfirmationPending:
      case DateState.booked:
      case DateState.ready:
      case DateState.completed:
      case DateState.cancelled:
      case DateState.expired:
        return false;
    }
  }

  /// The current step's deadline, for the wall.
  DateTime? _stepDeadline(DateDetail dateDetail) => switch (dateDetail.state) {
        DateState.awaitingAvailability => dateDetail.availabilityDeadline,
        DateState.awaitingDeposit => dateDetail.depositDeadline,
        DateState.awaitingVenueRanking => dateDetail.rankingDeadline,
        _ => null,
      };

  bool _shouldShowOverflowMenu(DateDetail dateDetail) {
    // Don't show if not cancellable
    if (!dateDetail.cancellable) {
      return false;
    }

    // Don't show if past scheduled end
    if (dateDetail.scheduledEnd != null &&
        dateDetail.scheduledEnd!.isBefore(ServerClock.instance.now())) {
      return false;
    }

    // Don't show for terminal states
    return !dateDetail.state.isTerminal;
  }

  // Helper methods to check participant status

  bool _hasUserPaid(DateDetail dateDetail, String currentUid) {
    final participants = dateDetail.participants;
    if (participants.isEmpty) return false;

    try {
      final userParticipant = participants.firstWhere(
        (p) => p.userId == currentUid,
      );
      return userParticipant.depositStatus == ParticipantDepositStatus.paid;
    } catch (e) {
      // User not found in participants list
      return false;
    }
  }

  bool _hasUserConfirmed(DateDetail dateDetail, String currentUid) {
    if (dateDetail.state != DateState.awaitingPresenceConfirmation) return false;
    final presence = ref.watch(presenceProvider(widget.dateId)).valueOrNull;
    return presence?.me(currentUid).confirmed ?? false;
  }

  // Helper methods for header

  Widget _buildInlineFact(BuildContext context, IconData icon, String text) {
    return Row(
      children: [
        Icon(
          icon,
          size: 16,
          color: AppColors.textSecondary,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: _hintStyle(context),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  String _formatDateTime(DateTime dateTime) {
    // Format as "Wed, 10 Dec - 19:00" in local timezone
    final local = dateTime.toLocal();
    final dayFormat = DateFormat('EEE, d MMM');
    final timeFormat = DateFormat('HH:mm');
    return '${dayFormat.format(local)} - ${timeFormat.format(local)}';
  }

  /// The quiet line above or in place of a step's button.
  TextStyle? _hintStyle(BuildContext context) =>
      Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary);

  Widget _buildInitialAvatar(BuildContext context, String name, double size) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';

    return Container(
      width: size,
      height: size,
      color: AppColors.primaryTint,
      child: Center(
        child: Text(
          initial,
          style: Theme.of(context).textTheme.displayLarge?.copyWith(
                fontSize: size * 0.4,
                color: AppColors.primaryDeep,
              ),
        ),
      ),
    );
  }

  /// Show deposit sheet modal (UI-6)
  void _showDepositSheet(BuildContext context, DateDetail dateDetail, String currentUid) {
    // Format agreed time range
    String agreedTimeRange = 'Time agreed';
    if (dateDetail.scheduledStart != null) {
      final formatter = DateFormat('EEE d MMM, HH:mm');
      final start = formatter.format(dateDetail.scheduledStart!.toLocal());
      final end = DateFormat('HH:mm').format(dateDetail.endTime!.toLocal());
      agreedTimeRange = '$start - $end';
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DepositSheet(
        dateDetail: dateDetail,
        currentUid: currentUid,
        agreedTimeRange: agreedTimeRange,
      ),
    );
  }
}
