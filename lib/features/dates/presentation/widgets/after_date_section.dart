import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/core/theme/app_radius.dart';
import 'package:eros_app/core/theme/app_theme.dart';
import 'package:eros_app/core/widgets/app_button.dart';
import 'package:eros_app/features/dates/data/models/contact_share.dart';
import 'package:eros_app/features/dates/data/models/date_review.dart';
import 'package:eros_app/features/dates/presentation/providers/contact_share_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/date_review_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/dates_repository_provider.dart';
import 'package:eros_app/features/dates/presentation/screens/date_review_sheet.dart';
import 'package:eros_app/features/dates/presentation/screens/share_number_sheet.dart';
import 'package:eros_app/features/dates/presentation/widgets/date_formats.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/dates/presentation/widgets/google_review_button.dart';

/// What comes after a date, in order: share your number if it went well, review the date, then review
/// the venue on Google.
///
/// Each step shows only when there's something in it: sharing goes once they say they didn't meet, and
/// Google comes after they say they did, if the venue has a page. Shows nothing with no steps, such as
/// 30 days on, or while it loads.
class AfterDateSection extends ConsumerWidget {
  final String dateId;
  final String partnerName;
  final String? venueName;

  const AfterDateSection({
    super.key,
    required this.dateId,
    required this.partnerName,
    required this.venueName,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contact = ref.watch(contactShareProvider(dateId)).valueOrNull;
    final review = ref.watch(dateReviewProvider(dateId)).valueOrNull;

    final didNotMeet = review?.outcome != null && review!.outcome != DateOutcome.met;
    final showShare = contact != null &&
        (contact.mine != null || contact.theirs != null || (contact.canShare && !didNotMeet));
    final showReview = review != null && (review.canReview || review.outcome != null);
    final googleUrl = review?.googleReviewUrl;

    final steps = <({bool done, String title, List<Widget> children})>[
      if (showShare)
        (
          done: contact.mine != null,
          title: DatesCopy.shareTitle,
          children: _share(context, ref, contact, canOffer: contact.canShare && !didNotMeet),
        ),
      if (showReview)
        (done: !review.canReview, title: DatesCopy.reviewTitle, children: _review(context, review)),
      if (googleUrl != null)
        (
          done: false,
          title: DatesCopy.reviewGoogleTitle(venueName),
          children: [
            _text(context, DatesCopy.reviewGoogleBody),
            const SizedBox(height: 12),
            GoogleReviewButton(dateId: dateId, url: googleUrl),
          ],
        ),
    ];
    if (steps.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(DatesCopy.afterDateTitle, style: Theme.of(context).textTheme.titleLarge),
          for (final (index, step) in steps.indexed) ...[
            const SizedBox(height: 20),
            _Step(number: index + 1, done: step.done, title: step.title, children: step.children),
          ],
        ],
      ),
    );
  }

  List<Widget> _share(BuildContext context, WidgetRef ref, ContactShare contact, {required bool canOffer}) {
    final textTheme = Theme.of(context).textTheme;
    final (mine, theirs, until) = (contact.mine, contact.theirs, contact.availableUntil);
    return [
      if (theirs != null) ...[
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          decoration: BoxDecoration(
            color: AppColors.primaryTint,
            borderRadius: BorderRadius.circular(AppRadius.input),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(DatesCopy.shareTheirs(partnerName), style: textTheme.bodySmall),
                    PhoneNumberText(theirs, style: textTheme.titleMedium),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.copy, color: AppColors.primaryDeep),
                tooltip: DatesCopy.shareCopy,
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await Clipboard.setData(ClipboardData(text: theirs));
                  messenger.showSnackBar(const SnackBar(content: Text(DatesCopy.shareCopied)));
                },
              ),
            ],
          ),
        ),
        if (until != null) ...[
          const SizedBox(height: 4),
          Text(
            DatesCopy.shareSaveBy(DateFormats.formatDate(until)),
            style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ],
        if (mine != null || canOffer) const SizedBox(height: 12),
      ],
      if (mine != null) ...[
        _text(context, DatesCopy.shareMine(partnerName)),
        PhoneNumberText(mine, style: textTheme.titleSmall),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: () => _stopSharing(context, ref),
            style: AppTheme.quietLink.copyWith(padding: const WidgetStatePropertyAll(EdgeInsets.zero)),
            child: const Text(DatesCopy.shareStop),
          ),
        ),
      ] else if (canOffer) ...[
        _text(context, theirs == null ? DatesCopy.shareBody(partnerName) : DatesCopy.shareBackBody(partnerName)),
        const SizedBox(height: 12),
        AppButton(
          label: DatesCopy.shareStart,
          // Quieter than the review: nobody should feel they have to.
          kind: AppButtonKind.secondary,
          onPressed: () => shareMyNumber(context, ref, dateId: dateId, partnerName: partnerName),
        ),
      ],
    ];
  }

  Future<void> _stopSharing(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await container.read(datesRepositoryProvider).stopSharingNumber(dateId);
      container.invalidate(contactShareProvider(dateId));
    } on ApiException {
      messenger.showSnackBar(const SnackBar(content: Text(DatesCopy.shareStopFailed)));
    }
  }

  List<Widget> _review(BuildContext context, DateReview review) {
    if (!review.canReview) {
      final (:heading, :body) = DatesCopy.reviewThanks(review, venueName: venueName);
      // The Google step has its own words.
      return [_text(context, body == null || review.googleReviewUrl != null ? heading : '$heading. $body')];
    }
    return [
      _text(context, DatesCopy.reviewPrompt),
      const SizedBox(height: 12),
      AppButton(
        label: DatesCopy.reviewStart,
        onPressed: () => showDateReviewSheet(
          context,
          dateId: dateId,
          partnerName: partnerName,
          venueName: venueName,
        ),
      ),
    ];
  }

  Widget _text(BuildContext context, String text) => Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
      );
}

/// One numbered step, or a tick once it's done.
class _Step extends StatelessWidget {
  final int number;
  final bool done;
  final String title;
  final List<Widget> children;

  const _Step({required this.number, required this.done, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: AppColors.primaryTint,
          child: done
              ? const Icon(Icons.check, size: 16, color: AppColors.primaryDeep, semanticLabel: 'Done')
              : Text(
                  '$number',
                  style: textTheme.titleSmall?.copyWith(color: AppColors.primaryDeep),
                  textScaler: TextScaler.noScaling,
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: textTheme.titleMedium),
              const SizedBox(height: 4),
              ...children,
            ],
          ),
        ),
      ],
    );
  }
}
