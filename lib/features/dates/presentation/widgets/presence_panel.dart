import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/core/time/server_clock.dart';
import 'package:eros_app/core/widgets/app_button.dart';
import 'package:eros_app/features/dates/data/models/date_models.dart';
import 'package:eros_app/features/dates/presentation/providers/date_detail_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/date_verification_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/dates_list_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/presence_provider.dart';
import 'package:eros_app/features/dates/presentation/widgets/date_formats.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/dates/presentation/widgets/deadline_countdown.dart';
import 'package:eros_app/core/notifications/push_prompt_store.dart';
import 'package:eros_app/features/dates/presentation/widgets/push_permission_prompt.dart';
import 'package:eros_app/features/dates/presentation/widgets/refresh_at.dart';

/// UI-8: the final check, in the date screen's bottom panel from the day before.
///
/// Anyone who hasn't confirmed by [DateDetail.presenceDeadline] loses their deposit, so the
/// button is there whenever we don't know that the viewer has confirmed, including when the
/// status can't be read. The server answers 409 if there is nothing left to confirm.
///
/// A date whose table was booked after that deadline has no such rule, and is still confirmed here
/// (see [DatesCopy.presenceAfterDeadline]).
///
/// The verification wall replaces the whole panel (VF-F4): the date screen decides that.
class PresencePanel extends ConsumerStatefulWidget {
  final DateDetail dateDetail;
  final String currentUid;

  const PresencePanel({super.key, required this.dateDetail, required this.currentUid});

  @override
  ConsumerState<PresencePanel> createState() => _PresencePanelState();
}

class _PresencePanelState extends ConsumerState<PresencePanel> {
  bool _isConfirming = false;

  /// The server's answer to the viewer's confirmation, used until the status is reread and if that
  /// fails.
  PresenceConfirmationStatus? _answer;

  String get _dateId => widget.dateDetail.dateId.toString();

  @override
  Widget build(BuildContext context) {
    final presence = ref.watch(presenceProvider(_dateId));
    final status = presence.valueOrNull;
    final partnerName = widget.dateDetail.partnerName;
    final deadline = widget.dateDetail.presenceDeadline;
    final isLate = widget.dateDetail.isPastPresenceDeadline(ServerClock.instance.now());
    final hint = Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary);

    if (_answer != null || (status != null && status.me(widget.currentUid).confirmed)) {
      final waiting = Text(
        [?status, ?_answer].any(_bothConfirmed)
            ? DatesCopy.presenceBothConfirmed
            : DatesCopy.presenceConfirmedWaiting(partnerName),
        style: hint,
        textAlign: TextAlign.center,
      );
      // The partner may miss the deadline, which cancels the date.
      return deadline == null
          ? waiting
          : RefreshAt(time: deadline, onReached: _refresh, child: waiting);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (deadline != null && isLate) ...[
          RefreshAt(
            time: deadline,
            onReached: _refresh,
            child: Text(DatesCopy.presenceAfterDeadline(partnerName), style: hint),
          ),
          const SizedBox(height: 12),
        ] else if (deadline != null) ...[
          DeadlineCountdown(deadline: deadline, onExpired: _refresh),
          const SizedBox(height: 8),
          Text(DatesCopy.presenceDeadline(DateFormats.formatDateTime(deadline)), style: hint),
          const SizedBox(height: 12),
        ],
        if (status != null && status.partner(widget.currentUid).confirmed) ...[
          Text(DatesCopy.presencePartnerConfirmed(partnerName), style: hint),
          const SizedBox(height: 12),
        ],
        AppButton(
          label: DatesCopy.presenceButtonText,
          loading: _isConfirming || (presence.isLoading && !presence.hasValue),
          onPressed: _confirm,
        ),
      ],
    );
  }

  static bool _bothConfirmed(PresenceConfirmationStatus status) =>
      status.user1.confirmed && status.user2.confirmed;

  /// Rereads who has confirmed, the date (the second confirmation makes it READY and opens the
  /// chat) and the Dates list.
  void _refresh() {
    ref.invalidate(presenceProvider(_dateId));
    ref.read(dateDetailProvider(_dateId).notifier).refresh();
    ref.read(activeDatesProvider.notifier).refresh();
  }

  Future<void> _confirm() async {
    final messenger = ScaffoldMessenger.of(context);
    // Taken now, because the user may leave before the server answers
    final datesList = ref.read(activeDatesProvider.notifier);
    setState(() => _isConfirming = true);

    try {
      final status = await ref.read(presenceNotifierProvider(_dateId)).confirmPresence();
      _answer = status;
      final partnerName = widget.dateDetail.partnerName;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _bothConfirmed(status)
                ? DatesCopy.presenceBothConfirmed
                : DatesCopy.presenceConfirmedWaiting(partnerName),
          ),
          backgroundColor: AppColors.success,
        ),
      );
      unawaited(datesList.refresh());
      if (!mounted) return;

      // Once per user: ask for push now that the reason is clear (RFC-006 §6.4). Before the
      // refresh, which takes this panel away once both have confirmed.
      await maybeShowPushPermissionPrompt(
        context,
        ref,
        uid: widget.currentUid,
        partnerName: partnerName,
        reason: PushPromptReason.messages,
      );
      if (mounted) _refresh();
    } on VerificationRequiredFailure {
      // The wall replaces the panel, no error message (VF-F4).
      if (mounted) unawaited(ref.read(dateVerificationRaisedProvider(_dateId).notifier).raise());
    } on ConflictException {
      // Already confirmed on another phone, or the date has moved on: show where it is now.
      messenger.showSnackBar(const SnackBar(content: Text(DatesCopy.cancelSomethingChanged)));
      if (mounted) _refresh();
    } on NetworkException {
      messenger.showSnackBar(
        const SnackBar(content: Text(DatesCopy.errorConnection), backgroundColor: AppColors.error),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text(DatesCopy.errorRetry), backgroundColor: AppColors.error),
      );
    } finally {
      if (mounted) setState(() => _isConfirming = false);
    }
  }
}
