import 'package:eros_app/features/dates/data/models/date_models.dart';

/// What happened on a finished date, as the viewer tells it. The partner never sees it.
enum DateOutcome { met, partnerNoShow, didNotGo }

/// `GET /dates/{id}/review`: the viewer's own review. Never says whether the partner has answered.
class DateReview {
  /// The date is over, they haven't reviewed it, and it's still recent enough.
  final bool canReview;

  /// What they answered, or null if they haven't.
  final DateOutcome? outcome;

  /// The venue's Google review page, once they've said they met. Shown whatever they rated the
  /// venue: Google doesn't allow asking only happy customers.
  final String? googleReviewUrl;

  const DateReview({required this.canReview, this.outcome, this.googleReviewUrl});

  factory DateReview.fromJson(Map<String, dynamic> json) {
    final outcome = json['outcome'] as String?;
    return DateReview(
      canReview: json['canReview'] as bool,
      outcome: outcome == null ? null : enumFromWire(DateOutcome.values, outcome),
      googleReviewUrl: json['googleReviewUrl'] as String?,
    );
  }
}

/// A rating of the venue, sent with [DateOutcome.met]. Only staff read [note].
class VenueRating {
  final int overall;
  final int atmosphere;
  final int value;
  final bool wouldGoAgain;
  final String? note;

  const VenueRating({
    required this.overall,
    required this.atmosphere,
    required this.value,
    required this.wouldGoAgain,
    this.note,
  });

  Map<String, dynamic> toJson() => {
        'overallRating': overall,
        'atmosphereRating': atmosphere,
        'valueRating': value,
        'wouldGoAgain': wouldGoAgain,
        'note': ?note,
      };
}
