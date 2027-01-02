/// `GET /dates/{id}/contact`: the phone numbers shared after a date, as the viewer sees them.
class ContactShare {
  /// The viewer can share their number with their date now.
  final bool canShare;

  /// The viewer's number, if they're sharing it, in E.164.
  final String? mine;

  /// Their date's number, in E.164. Null never says why, so never guess at a reason in the app.
  final String? theirs;

  /// When the numbers stop being shown.
  final DateTime? availableUntil;

  const ContactShare({required this.canShare, this.mine, this.theirs, this.availableUntil});

  factory ContactShare.fromJson(Map<String, dynamic> json) {
    final until = json['availableUntil'] as String?;
    return ContactShare(
      canShare: json['canShare'] as bool,
      mine: _number(json['mine']),
      theirs: _number(json['theirs']),
      availableUntil: until == null ? null : DateTime.parse(until),
    );
  }

  static String? _number(Object? json) => (json as Map<String, dynamic>?)?['phoneNumber'] as String?;
}
