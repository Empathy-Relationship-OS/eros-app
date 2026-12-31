import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/constants/user_text_limits.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/core/time/server_clock.dart';
import 'package:eros_app/core/utils/user_text.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/providers/cancel_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/date_detail_provider.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/dates/presentation/widgets/token_amount.dart';
import 'package:eros_app/features/safety/data/models/safety_models.dart';
import 'package:eros_app/features/safety/presentation/providers/report_provider.dart';
import 'package:eros_app/features/safety/presentation/report_flow.dart';
import 'package:eros_app/features/safety/presentation/widgets/report_form.dart';
import 'package:eros_app/features/safety/presentation/widgets/safety_copy.dart';
import 'package:eros_app/features/wallet/presentation/providers/wallet_provider.dart';

/// Cancel date confirmation dialog
///
/// Per UI-9: Shows different copy based on cancellation tier
/// Pre-commitment, post-commitment, or late (within 24h)
///
/// Per CH-F5: "Something came up" is the plain cancel above. "I don't feel safe" swaps the
/// note for the report form and files a safety claim with origin `CANCEL` (RFC-006 §4.7).
/// A viewer who has already reported the date gets the plain cancel only.
///
/// Closes with true when the date is over: cancelled here, or refused because it had already
/// ended. A screen that can't outlive the date (the deposit sheet) uses it to close too.
class CancelDateDialog extends ConsumerStatefulWidget {
  final String dateId;
  final DateDetail dateDetail;
  final String partnerName;
  final String currentUid;

  const CancelDateDialog({
    super.key,
    required this.dateId,
    required this.dateDetail,
    required this.partnerName,
    required this.currentUid,
  });

  @override
  ConsumerState<CancelDateDialog> createState() => _CancelDateDialogState();
}

class _CancelDateDialogState extends ConsumerState<CancelDateDialog> {
  final TextEditingController _reasonController = TextEditingController();

  /// "I don't feel safe" is chosen.
  bool _safety = false;

  /// The reason preselected for a safety cancel, if the API offers it.
  static const String _feelsUnsafeCode = 'FEELS_UNSAFE';

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  /// Determine cancellation tier for copy (client-side, for dialog only)
  CancellationTier _getCancellationTier() {
    final state = widget.dateDetail.state;
    final scheduledStart = widget.dateDetail.scheduledStart;

    // Pre-commitment: before both deposits are paid
    if (state == DateState.awaitingAvailability ||
        state == DateState.awaitingDeposit) {
      return CancellationTier.preCommitment;
    }

    // Post-commitment or late
    if (scheduledStart != null) {
      final hoursUntilDate =
          scheduledStart.difference(ServerClock.instance.now()).inHours;
      if (hoursUntilDate < 24) {
        return CancellationTier.late;
      }
    }

    return CancellationTier.postCommitment;
  }

  /// Get dialog copy based on tier
  ({String title, String body}) _getDialogCopy() {
    final tier = _getCancellationTier();
    final partnerName = widget.partnerName;
    final tokenCost = TokenAmount.formatTokenAmount(widget.dateDetail.tokenCost);

    switch (tier) {
      case CancellationTier.preCommitment:
        return (
          title: DatesCopy.cancelPreCommitmentTitle,
          body: DatesCopy.cancelPreCommitmentBody(partnerName),
        );

      case CancellationTier.postCommitment:
        return (
          title: DatesCopy.cancelPostCommitmentTitle,
          body: DatesCopy.cancelPostCommitmentBody(partnerName, tokenCost),
        );

      case CancellationTier.late:
        return (
          title: DatesCopy.cancelPostCommitmentTitle,
          body: '${DatesCopy.cancelPostCommitmentBody(partnerName, tokenCost)}\n\n'
              '${DatesCopy.cancelLateExtra}',
        );
    }
  }

  /// Files a safety claim with origin `CANCEL`, then shows the result screen.
  Future<void> _handleSafetyCancel() async {
    final dateId = widget.dateId;
    final filed = await ref.read(reportProvider(dateId).notifier).submit(ReportOrigin.cancel);
    if (!mounted) return;
    final report = ref.read(reportProvider(dateId));

    if (filed && report.result != null) {
      final navigator = Navigator.of(context);
      navigator.pop(report.result!.dateEnded);
      await showReportResult(navigator, ref, dateDetail: widget.dateDetail, result: report.result!);
    } else if (report.conflict) {
      // The date has already ended: close, refetch, and say where reporting still works.
      final messenger = ScaffoldMessenger.of(context);
      ref.read(dateDetailProvider(dateId).notifier).refresh();
      Navigator.of(context).pop(true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(report.errorMessage ?? SafetyCopy.alreadyEndedOnCancel),
        ),
      );
    }
    // Any other error shows in the dialog, with everything typed kept.
  }

  void _handleCancel() async {
    // Cleaned by D-16 (line breaks become spaces) and checked against the backend's limit.
    final reason = UserText.clean(_reasonController.text);
    final error = UserText.validate(
      reason,
      name: 'Cancellation note',
      maxLength: UserTextLimits.cancellationReason,
    );
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    // Trigger cancellation
    await ref
        .read(cancelProvider(widget.dateId).notifier)
        .cancelDate(reason: reason.isEmpty ? null : reason);

    // Handle result
    if (!mounted) return;
    final cancelState = ref.read(cancelProvider(widget.dateId));

    // Close dialog after cancellation completes
    final dateEnded = cancelState.result != null || cancelState.errorMessage == 'conflict';
    Navigator.of(context).pop(dateEnded);

    if (cancelState.errorMessage == 'conflict') {
      // Date moved on - refetch and show toast
      ref.read(dateDetailProvider(widget.dateId).notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Something changed. Updated.'),
        ),
      );
    } else if (cancelState.errorMessage != null) {
      // Other error
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(cancelState.errorMessage!),
          backgroundColor: AppColors.error,
        ),
      );
    } else if (cancelState.result != null) {
      // Success - refetch to show terminal state
      ref.read(dateDetailProvider(widget.dateId).notifier).refresh();

      // Show refund message if applicable
      final refund = cancelState.result!.mine(widget.currentUid);
      if (refund != null && double.tryParse(refund.amount) != null) {
        final amount = double.parse(refund.amount);
        if (amount > 0) {
          // Refresh wallet balance after refund
          ref.read(walletBalanceProvider.notifier).refresh();

          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${TokenAmount.formatTokenAmount(refund.amount)} refunded to your wallet.',
              ),
                ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cancelState = ref.watch(cancelProvider(widget.dateId));
    final report = _safety ? ref.watch(reportProvider(widget.dateId)) : null;
    final isLoading = cancelState.isLoading || (report?.isSubmitting ?? false);
    final copy = _safety
        ? (title: SafetyCopy.cancelSafetyTitle, body: SafetyCopy.cancelSafetyBody)
        : _getDialogCopy();

    return AlertDialog(
      scrollable: true,
      title: Text(copy.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(copy.body),
          const SizedBox(height: 16),
          // Once the viewer has reported the date, "I don't feel safe" would file a second
          // report, so only the plain cancel is left.
          if (!widget.dateDetail.youReported) ...[
            _CancelChoice(
              safety: _safety,
              onChanged: isLoading ? null : (safety) => setState(() => _safety = safety),
            ),
            const SizedBox(height: 8),
          ],
          if (_safety) ...[
            ReportForm(dateId: widget.dateId, initialReasonCode: _feelsUnsafeCode),
            if (report?.errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                report!.errorMessage!,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.error),
              ),
            ],
          ] else
            TextField(
              controller: _reasonController,
              decoration: const InputDecoration(hintText: 'Add a note (optional)'),
              maxLines: 2,
              maxLength: UserTextLimits.cancellationReason,
              enabled: !cancelState.isLoading,
            ),
        ],
      ),
      actions: [
        // Keep the date (primary action)
        TextButton(
          onPressed: isLoading
              ? null
              : () => Navigator.of(context).pop(),
          child: const Text('Keep the date'),
        ),

        // Cancel date (destructive action)
        TextButton(
          onPressed: isLoading ? null : (_safety ? _handleSafetyCancel : _handleCancel),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.error,
          ),
          child: isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : const Text('Cancel date'),
        ),
      ],
    );
  }
}

/// "Something came up" (a plain cancel) or "I don't feel safe" (a safety claim).
class _CancelChoice extends StatelessWidget {
  final bool safety;
  final ValueChanged<bool>? onChanged;

  const _CancelChoice({required this.safety, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return RadioGroup<bool>(
      groupValue: safety,
      onChanged: (value) {
        if (value != null) onChanged?.call(value);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, label) in const [
            (false, SafetyCopy.cancelSomethingCameUp),
            (true, SafetyCopy.cancelNotSafe),
          ])
            RadioListTile<bool>(
              value: value,
              enabled: onChanged != null,
              title: Text(label),
              contentPadding: EdgeInsets.zero,
              dense: true,
            ),
        ],
      ),
    );
  }
}
