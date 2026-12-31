import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/core/theme/app_radius.dart';
import 'package:eros_app/core/theme/app_theme.dart';
import 'package:eros_app/core/widgets/app_button.dart';
import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/providers/date_verification_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/deposit_provider.dart';
import 'package:eros_app/features/dates/presentation/widgets/date_verification_wall.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/dates/presentation/widgets/token_amount.dart';
import 'package:eros_app/features/dates/presentation/widgets/deadline_countdown.dart';
import 'package:eros_app/features/dates/presentation/widgets/cancel_date_dialog.dart';
import 'package:eros_app/core/auth/auth_service.dart';
import 'package:eros_app/core/notifications/push_prompt_store.dart';
import 'package:eros_app/features/dates/presentation/widgets/push_permission_prompt.dart';
import 'package:eros_app/features/wallet/presentation/providers/wallet_provider.dart';
import 'package:eros_app/features/wallet/presentation/screens/purchase_tokens_screen.dart';
import 'package:eros_app/features/dates/presentation/screens/venue_ranking_screen.dart';

/// UI-6: Deposit sheet (modal bottom sheet)
///
/// - Shows token cost and agreed time range
/// - Checks balance, prompts top-up if insufficient
/// - Shows partner deposit status
/// - Deadline countdown
/// - Commit button with loading state
/// - On success: both paid → push venue ranking; waiting → toast
class DepositSheet extends ConsumerStatefulWidget {
  final DateDetail dateDetail;
  final String currentUid;
  final String agreedTimeRange; // e.g. "Sat 20 Sep, 19:00 - 21:00"

  const DepositSheet({
    super.key,
    required this.dateDetail,
    required this.currentUid,
    required this.agreedTimeRange,
  });

  @override
  ConsumerState<DepositSheet> createState() => _DepositSheetState();
}

class _DepositSheetState extends ConsumerState<DepositSheet> {
  bool _isSubmitting = false;
  bool _needsTopUp = false;

  /// The backend refused because the viewer has already paid for a date that overlaps this one.
  bool _overlapsAnotherDate = false;

  @override
  void initState() {
    super.initState();
    // Fetch latest wallet balance when sheet opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(walletBalanceProvider.notifier).fetchBalance();
    });
  }

  String get _dateId => widget.dateDetail.dateId.toString();

  @override
  Widget build(BuildContext context) {
    // Opened while the wall is up (a stale screen): the wall, not the commit button.
    if (ref.watch(dateVerificationWallProvider(_dateId))) return _buildVerificationWall(context);
    if (_overlapsAnotherDate) return _buildOverlap(context);

    final walletState = ref.watch(walletBalanceProvider);
    final balance = walletState.balance?.balance.toString() ?? '0.00';
    final balanceNum = walletState.balance?.balance ?? 0.0;
    final costNum = double.tryParse(widget.dateDetail.tokenCost) ?? 0.0;
    final hasSufficientBalance = balanceNum >= costNum;

    final partnerDeposit = widget.dateDetail.myDeposit(widget.currentUid) ==
            ParticipantDepositStatus.paid
        ? widget.dateDetail.partnerDeposit(widget.currentUid)
        : ParticipantDepositStatus.notApplicable;

    final textTheme = Theme.of(context).textTheme;
    final shortOfTokens = !hasSufficientBalance || _needsTopUp;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Text(DatesCopy.depositHeading, style: textTheme.headlineMedium),
              const SizedBox(height: 8),

              // Agreed time range
              _buildAgreedTime(context),
              const SizedBox(height: 24),

              // Amount block
              Center(
                child: Column(
                  children: [
                    TokenAmount(
                      tokenCost: widget.dateDetail.tokenCost,
                      style: textTheme.displayLarge?.copyWith(fontSize: 36),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      DatesCopy.depositRefundCaption,
                      textAlign: TextAlign.center,
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Balance row
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: shortOfTokens
                      ? AppColors.error.withValues(alpha: 0.1)
                      : AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppRadius.input),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      DatesCopy.depositBalanceLabel(balance),
                      style: textTheme.titleSmall?.copyWith(
                        color: shortOfTokens ? AppColors.error : AppColors.textPrimary,
                      ),
                    ),
                    if (shortOfTokens)
                      const Icon(
                        Icons.warning_rounded,
                        size: 20,
                        color: AppColors.error,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Partner row
              if (partnerDeposit != ParticipantDepositStatus.notApplicable)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        DatesCopy.depositPartnerStatus(
                          widget.dateDetail.partnerName,
                          partnerDeposit == ParticipantDepositStatus.paid,
                        ),
                        style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
                      ),
                      if (partnerDeposit == ParticipantDepositStatus.paid)
                        const Icon(
                          Icons.check_circle,
                          size: 20,
                          color: AppColors.success,
                        ),
                    ],
                  ),
                ),

              // Deadline countdown
              if (widget.dateDetail.depositDeadline != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DeadlineCountdown(
                    deadline: widget.dateDetail.depositDeadline!,
                    onExpired: () {
                      // Trigger refetch in parent
                      Navigator.of(context).pop();
                    },
                  ),
                ),
              const SizedBox(height: 4),
              Text(DatesCopy.depositDeadlineCaption, style: textTheme.bodySmall),
              const SizedBox(height: 24),

              // Primary button
              AppButton(
                label: hasSufficientBalance && !_needsTopUp
                    ? 'Commit ${widget.dateDetail.tokenCost}'
                    : DatesCopy.depositTopUpButton,
                loading: _isSubmitting,
                onPressed: hasSufficientBalance && !_needsTopUp ? _handleCommit : _handleTopUp,
              ),
              const SizedBox(height: 8),
              // Cancel button
              Center(
                child: TextButton(
                  onPressed: _isSubmitting ? null : () => _showCancelDialog(context),
                  style: AppTheme.quietLink,
                  child: const Text('Cancel this date'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// In place of the sheet's form while the viewer must verify. Cancel stays (RFC-008 D-6).
  Widget _buildVerificationWall(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      child: SafeArea(
        child: DateVerificationWallBody(
          dateId: _dateId,
          deadline: widget.dateDetail.depositDeadline,
          onCancel: () => _showCancelDialog(context),
        ),
      ),
    );
  }

  Widget _buildAgreedTime(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: BorderRadius.circular(AppRadius.input),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.calendar_today,
            size: 16,
            color: AppColors.primaryDeep,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.agreedTimeRange,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ],
      ),
    );
  }

  /// In place of the sheet's form once the backend says this date overlaps one the viewer has paid
  /// for. Paying can't work until one of the two is cancelled, so cancelling takes the commit
  /// button's place.
  Widget _buildOverlap(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Read out by a screen reader, since it replaces the form without a new screen.
              Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(DatesCopy.depositOverlapTitle, style: textTheme.headlineMedium),
                    const SizedBox(height: 16),
                    _buildAgreedTime(context),
                    const SizedBox(height: 16),
                    Text(DatesCopy.depositOverlapBody, style: textTheme.bodyMedium),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              AppButton(
                label: 'Cancel this date',
                kind: AppButtonKind.secondary,
                onPressed: () => _showCancelDialog(context),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: AppTheme.quietLink,
                  child: const Text(DatesCopy.depositOverlapClose),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showCancelDialog(BuildContext context) async {
    final currentUid = ref.read(authServiceProvider).currentUser?.uid ?? '';

    final dateEnded = await showDialog<bool>(
      context: context,
      builder: (context) => CancelDateDialog(
        dateId: widget.dateDetail.dateId.toString(),
        dateDetail: widget.dateDetail,
        partnerName: widget.dateDetail.partnerName,
        currentUid: currentUid,
      ),
    );

    // The date is over: there is nothing left to pay, so the sheet goes too.
    if (dateEnded != true || !context.mounted) return;
    final sheet = ModalRoute.of(context);
    if (sheet == null || sheet.isCurrent) {
      Navigator.of(context).pop();
    } else {
      // A safety cancel has already put the report result on top. That one stays.
      Navigator.of(context).removeRoute(sheet);
    }
  }

  Future<void> _handleCommit() async {
    setState(() => _isSubmitting = true);

    try {
      final response = await ref
          .read(depositProvider(widget.dateDetail.dateId.toString()))
          .payDeposit();

      if (!mounted) return;

      // Update wallet balance
      ref
          .read(walletBalanceProvider.notifier)
          .updateBalance(response.newBalance);

      // Once per user, before moving on: whoever forgets to confirm the date loses this deposit,
      // and the reminder is a push.
      await maybeShowPushPermissionPrompt(
        context,
        ref,
        uid: widget.currentUid,
        partnerName: widget.dateDetail.partnerName,
        reason: PushPromptReason.confirmReminders,
      );
      if (!mounted) return;

      if (response.transitionedToRanking) {
        // Both paid! Show success and push to venue ranking
        _showSuccessOverlay(DatesCopy.depositSuccessBothPaid, () {
          // Close the deposit sheet
          Navigator.of(context).pop();
          // Navigate to venue ranking screen (UI-7)
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => VenueRankingScreen(
                dateId: widget.dateDetail.dateId.toString(),
                rankingDeadline: widget.dateDetail.rankingDeadline,
                readOnly: false,
              ),
            ),
          );
        });
      } else {
        // You paid, waiting for partner
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(DatesCopy.depositSuccessWaiting(
              widget.dateDetail.partnerName,
            )),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } on VerificationRequiredFailure {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      // The wall replaces the sheet's form, no error toast (VF-F4).
      unawaited(ref.read(dateVerificationRaisedProvider(_dateId).notifier).raise());
    } on InsufficientBalanceFailure {
      if (!mounted) return;
      // Switch to top-up mode
      setState(() {
        _isSubmitting = false;
        _needsTopUp = true;
      });
      // The balance on the sheet was out of date. So may be one already being read, which
      // fetchBalance would settle for.
      unawaited(ref.read(walletBalanceProvider.notifier).refresh());
    } on DateOverlapFailure {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _overlapsAnotherDate = true;
      });
    } on ConflictException {
      if (!mounted) return;
      // Already paid, deadline passed, or state changed. The message names internal states, so it
      // isn't shown.
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(DatesCopy.cancelSomethingChanged),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  void _handleTopUp() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const PurchaseTokensScreen(),
      ),
    ).then((_) {
      if (!mounted) return;
      // On return, refetch balance and reset top-up flag. Refreshing the provider instead would
      // empty it without fetching, and the sheet would ask for another top-up.
      ref.read(walletBalanceProvider.notifier).fetchBalance();
      setState(() => _needsTopUp = false);
    });
  }

  void _showSuccessOverlay(String message, VoidCallback onDismiss) {
    ModalRoute<dynamic>? dialogRoute;
    NavigatorState? dialogNavigator;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        // Capture dialog's route and navigator for safe dismissal
        dialogRoute = ModalRoute.of(dialogContext);
        dialogNavigator = Navigator.of(dialogContext);

        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: AppColors.cardBackground,
              borderRadius: BorderRadius.circular(AppRadius.dialog),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    color: AppColors.success,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check,
                    color: AppColors.white,
                    size: 36,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ],
            ),
          ),
        );
      },
    ).then((_) {
      // After dialog is dismissed, call the onDismiss callback
      if (mounted) {
        onDismiss();
      }
    });

    // Auto-dismiss after 1.2s
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted) return;

      final route = dialogRoute;
      final navigator = dialogNavigator;

      // Only pop if the dialog route is still current
      if (route?.isCurrent == true && navigator != null) {
        navigator.pop();
      }
    });
  }
}
