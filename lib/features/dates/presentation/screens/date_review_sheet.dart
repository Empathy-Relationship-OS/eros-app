import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eros_app/core/constants/user_text_limits.dart';
import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/core/theme/app_colors.dart';
import 'package:eros_app/core/theme/app_theme.dart';
import 'package:eros_app/core/utils/user_text.dart';
import 'package:eros_app/core/widgets/app_button.dart';
import 'package:eros_app/features/dates/data/models/date_review.dart';
import 'package:eros_app/features/dates/presentation/providers/date_review_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/dates_list_provider.dart';
import 'package:eros_app/features/dates/presentation/providers/dates_repository_provider.dart';
import 'package:eros_app/features/dates/presentation/widgets/dates_copy.dart';
import 'package:eros_app/features/dates/presentation/widgets/google_review_button.dart';
import 'package:eros_app/features/dates/presentation/widgets/star_rating.dart';

/// Opens the review of a finished date.
Future<void> showDateReviewSheet(
  BuildContext context, {
  required String dateId,
  required String partnerName,
  required String? venueName,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DateReviewSheet(dateId: dateId, partnerName: partnerName, venueName: venueName),
    );

/// The review after a date: whether they met, then how the venue was, then a thank you with a link to
/// the venue's Google review page.
///
/// Rating the venue is optional, and the Google link comes either way.
class DateReviewSheet extends ConsumerStatefulWidget {
  final String dateId;
  final String partnerName;

  /// Null leaves the venue questions out.
  final String? venueName;

  const DateReviewSheet({
    super.key,
    required this.dateId,
    required this.partnerName,
    required this.venueName,
  });

  @override
  ConsumerState<DateReviewSheet> createState() => _DateReviewSheetState();
}

class _DateReviewSheetState extends ConsumerState<DateReviewSheet> {
  final _note = TextEditingController();

  DateOutcome? _outcome;
  int? _overall;
  int? _atmosphere;
  int? _value;
  bool? _wouldGoAgain;

  bool _sending = false;
  String? _error;

  /// The server's answer once the review is saved, which turns the form into a thank you.
  DateReview? _saved;

  bool get _askAboutVenue => _outcome == DateOutcome.met && widget.venueName != null;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send({bool skipVenue = false}) async {
    final outcome = _outcome;
    if (outcome == null) {
      setState(() => _error = DatesCopy.reviewChooseOutcome);
      return;
    }

    VenueRating? rating;
    if (_askAboutVenue && !skipVenue) {
      final (overall, atmosphere, value, again) = (_overall, _atmosphere, _value, _wouldGoAgain);
      if (overall == null || atmosphere == null || value == null || again == null) {
        setState(() => _error = DatesCopy.reviewVenueIncomplete);
        return;
      }
      final note = UserText.clean(_note.text, multiline: true);
      final noteError = UserText.validate(
        note,
        name: 'Your note',
        maxLength: UserTextLimits.venueNote,
        multiline: true,
      );
      if (noteError != null) {
        setState(() => _error = noteError);
        return;
      }
      rating = VenueRating(
        overall: overall,
        atmosphere: atmosphere,
        value: value,
        wouldGoAgain: again,
        note: note.isEmpty ? null : note,
      );
    }

    setState(() {
      _sending = true;
      _error = null;
    });
    // The sheet can be closed while this is sent, and the date still has to show the answer.
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      final saved = await container.read(datesRepositoryProvider).submitReview(widget.dateId, outcome, venue: rating);
      _refresh(container);
      if (!mounted) return;
      setState(() => _saved = saved);
    } on ConflictException {
      // Already reviewed on another phone, or too long ago. The date screen shows which.
      _refresh(container);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(content: Text(DatesCopy.reviewClosed)));
    } on ApiException {
      if (mounted) setState(() => _error = DatesCopy.reviewFailed);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Reads the review again on the date, and takes it off History and the Dates tab.
  void _refresh(ProviderContainer container) {
    container.invalidate(dateReviewProvider(widget.dateId));
    if (container.exists(pastDatesProvider)) container.read(pastDatesProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final saved = _saved;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: saved == null ? _form(context) : _thanks(context, saved),
          ),
        ),
      ),
    );
  }

  List<Widget> _form(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final secondary = textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary);
    return [
      Text(DatesCopy.reviewHeading, style: textTheme.headlineMedium),
      const SizedBox(height: 8),
      Text(DatesCopy.reviewPrivate(widget.partnerName), style: secondary),
      const SizedBox(height: 16),
      Text(DatesCopy.reviewOutcomeQuestion, style: textTheme.titleSmall),
      RadioGroup<DateOutcome>(
        groupValue: _outcome,
        onChanged: (outcome) => setState(() {
          _outcome = outcome;
          _error = null;
        }),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final outcome in DateOutcome.values)
              RadioListTile<DateOutcome>(
                value: outcome,
                enabled: !_sending,
                title: Text(DatesCopy.reviewOutcome(outcome, widget.partnerName)),
                contentPadding: EdgeInsets.zero,
                dense: true,
              ),
          ],
        ),
      ),
      if (_askAboutVenue) ..._venueQuestions(context),
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
      ],
      const SizedBox(height: 16),
      AppButton(label: DatesCopy.reviewSend, loading: _sending, onPressed: _send),
      if (_askAboutVenue)
        TextButton(
          onPressed: _sending ? null : () => _send(skipVenue: true),
          style: AppTheme.quietLink,
          child: const Text(DatesCopy.reviewSkipVenue),
        ),
    ];
  }

  List<Widget> _venueQuestions(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return [
      const SizedBox(height: 16),
      Text(DatesCopy.reviewVenueQuestion(widget.venueName!), style: textTheme.titleSmall),
      const SizedBox(height: 4),
      StarRating(
        label: DatesCopy.reviewOverall,
        value: _overall,
        onChanged: _sending ? null : (stars) => setState(() => _overall = stars),
      ),
      StarRating(
        label: DatesCopy.reviewAtmosphere,
        value: _atmosphere,
        onChanged: _sending ? null : (stars) => setState(() => _atmosphere = stars),
      ),
      StarRating(
        label: DatesCopy.reviewValue,
        value: _value,
        onChanged: _sending ? null : (stars) => setState(() => _value = stars),
      ),
      const SizedBox(height: 8),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(DatesCopy.reviewGoAgain, style: textTheme.bodyLarge),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final again in [true, false]) ...[
                if (!again) const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(again ? DatesCopy.reviewYes : DatesCopy.reviewNo),
                  selected: _wouldGoAgain == again,
                  onSelected: _sending ? null : (_) => setState(() => _wouldGoAgain = again),
                ),
              ],
            ],
          ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _note,
        enabled: !_sending,
        minLines: 2,
        maxLines: 4,
        maxLength: UserTextLimits.venueNote,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: DatesCopy.reviewNoteHint),
      ),
      Text(
        DatesCopy.reviewNotePrivacy,
        style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
      ),
    ];
  }

  List<Widget> _thanks(BuildContext context, DateReview saved) {
    final textTheme = Theme.of(context).textTheme;
    final (:heading, :body) = DatesCopy.reviewThanks(saved, venueName: widget.venueName);
    final url = saved.googleReviewUrl;
    return [
      Text(heading, style: textTheme.headlineMedium),
      if (body != null) ...[
        const SizedBox(height: 8),
        Text(body, style: textTheme.bodyLarge),
      ],
      const SizedBox(height: 20),
      if (url != null) ...[
        GoogleReviewButton(dateId: widget.dateId, url: url),
        const SizedBox(height: 8),
      ],
      AppButton(
        label: DatesCopy.reviewDone,
        kind: url == null ? AppButtonKind.primary : AppButtonKind.secondary,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ];
  }
}
