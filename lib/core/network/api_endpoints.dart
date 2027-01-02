/// Centralized API endpoint definitions
/// All endpoints are strongly-typed and provide compile-time safety
class ApiEndpoints {
  ApiEndpoints._(); // Private constructor - use static members only

  // Root health check
  static const String healthCheck = '/';

  // Feature-specific endpoint groups
  static final users = _UsersEndpoints();
  static final devices = _DevicesEndpoints();
  static final photos = _PhotosEndpoints();
  static final qa = _QAEndpoints();
  static final match = _MatchEndpoints();
  static final dates = _DatesEndpoints();
  static final chat = _ChatEndpoints();
  static final marketing = _MarketingEndpoints();
  static final wallet = _WalletEndpoints();
  static final datePreferences = _DatePreferencesEndpoints();
  static final matchPreferences = _MatchPreferencesEndpoints();
  static final safety = _SafetyEndpoints();
  static final verification = _VerificationEndpoints();
  static final notices = _NoticesEndpoints();
  static final legal = _LegalEndpoints();
}

// ====================
// USERS ENDPOINTS
// ====================
class _UsersEndpoints {
  /// POST /users - Create new user
  String create() => '/users';

  /// GET /users/exists - Check if user exists
  String checkExists() => '/users/exists';

  /// GET /users/me - Get current user profile
  String getCurrentUser() => '/users/me';

  /// PATCH /users/me - Update current user profile
  String updateCurrentUser() => '/users/me';

  /// PUT /users/me/phone - Set, replace or remove the current user's phone number (RFC-010)
  String updatePhoneNumber() => '/users/me/phone';

  /// POST /users/me/age-signal - Send an existing user's app-store age signal (RFC-009 CF-B12)
  String sendAgeSignal() => '/users/me/age-signal';

  /// GET /users/id/{userId}/public - Get public profile by ID
  String getPublicProfile(String userId) => '/users/id/$userId/public';

  /// DELETE /users/me - Close the account (soft delete; erased 30 days later, RFC-009 §5.9)
  String deleteCurrentUser() => '/users/me';
}

// ====================
// DEVICES ENDPOINTS (RFC-006 §5)
// ====================
class _DevicesEndpoints {
  /// POST /users/me/devices - Register this device's push token (upserts by token)
  String register() => '/users/me/devices';

  /// POST /users/me/devices/remove - Remove this device's push token, if it is the caller's
  String remove() => '/users/me/devices/remove';
}

// ====================
// PHOTOS ENDPOINTS
// ====================
class _PhotosEndpoints {
  /// POST /users/me/photos/presigned-url - Get S3 presigned upload URL
  String getPresignedUrl() => '/users/me/photos/presigned-url';

  /// DELETE /users/me/photos/{photoId} - Delete photo
  String delete(String photoId) => '/users/me/photos/$photoId';

  /// GET /users/me/photos - The user's photos, with the set's `revision` (RFC-004 PE-B4)
  String list() => '/users/me/photos';

  /// PUT /users/me/photos - Commit the whole ordered photo set (RFC-004 PE-B6)
  String commit() => '/users/me/photos';
}

// ====================
// Q&A ENDPOINTS
// ====================
class _QAEndpoints {
  /// GET /users/qa/me - Get user's Q&A collection
  String getCurrentUserQA() => '/users/qa/me';

  /// POST /users/qa/me/collection - Create/update Q&A collection
  String createOrUpdateCollection() => '/users/qa/me/collection';

  /// GET /users/qa/id/{userId} - Get public Q&A for user
  String getPublicQA(String userId) => '/users/qa/id/$userId';
}

// ====================
// MATCHING ENDPOINTS
// ====================
class _MatchEndpoints {
  /// GET /match/ - Fetch daily batch of matches
  String fetchBatch() => '/match/';

  /// PATCH /match/action/{matchId} - Like or pass on match
  String action(String matchId) => '/match/action/$matchId';

  /// GET /match/last-24 - Get last 24 hours of passes
  String getLast24Hours() => '/match/last-24';
}

// ====================
// DATES ENDPOINTS
// ====================

/// Filter for dates list endpoint
enum DateListFilter {
  active,
  past,
  cancelled,
}

class _DatesEndpoints {
  /// GET /dates?filter=active|past|cancelled - Get dates list
  String getList({DateListFilter? filter}) {
    if (filter != null) {
      return '/dates?filter=${Uri.encodeQueryComponent(filter.name)}';
    }
    return '/dates';
  }

  /// GET /dates/{dateId} - Get date detail
  String getById(String dateId) => '/dates/$dateId';

  /// GET /dates/{dateId}/availability - Get availability for date
  String getAvailability(String dateId) => '/dates/$dateId/availability';

  /// POST /dates/{dateId}/availability - Submit availability slots
  String submitAvailability(String dateId) => '/dates/$dateId/availability';

  /// POST /dates/{dateId}/deposit - Pay deposit
  String payDeposit(String dateId) => '/dates/$dateId/deposit';

  /// GET /dates/{dateId}/venue-options - Get venue options
  String getVenueOptions(String dateId) => '/dates/$dateId/venue-options';

  /// POST /dates/{dateId}/venue-rankings - Submit venue rankings
  String submitVenueRankings(String dateId) => '/dates/$dateId/venue-rankings';

  /// GET /dates/{dateId}/presence-status - Get presence confirmation status
  String getPresenceStatus(String dateId) => '/dates/$dateId/presence-status';

  /// POST /dates/{dateId}/confirm-presence - Confirm presence
  String confirmPresence(String dateId) => '/dates/$dateId/confirm-presence';

  /// POST /dates/{dateId}/cancel - Cancel date
  String cancel(String dateId) => '/dates/$dateId/cancel';

  /// GET /dates/{dateId}/venue-details - Get venue public info
  String getVenueDetails(String dateId) => '/dates/$dateId/venue-details';

  /// GET, POST, DELETE /dates/{dateId}/contact - The phone numbers shared after a date
  String contact(String dateId) => '/dates/$dateId/contact';

  /// GET, POST /dates/{dateId}/review - The viewer's review of a finished date
  String review(String dateId) => '/dates/$dateId/review';

  /// POST /dates/{dateId}/review/google-opened - They opened the venue's Google review page
  String googleReviewOpened(String dateId) => '/dates/$dateId/review/google-opened';
}

// ====================
// CHAT ENDPOINTS (RFC-006 §5 "Chat")
// ====================
class _ChatEndpoints {
  /// GET /dates/{dateId}/chat - Chat status, counts, partner and quick replies
  String getStatus(String dateId) => '/dates/$dateId/chat';

  /// GET /dates/{dateId}/chat/messages?afterSeq=|beforeSeq=&limit= - A page of messages
  ///
  /// [afterSeq] gets newer messages and [beforeSeq] older ones, both ascending. Neither gets
  /// the latest page. Never pass both.
  String getMessages(String dateId, {int? afterSeq, int? beforeSeq, int? limit}) {
    assert(afterSeq == null || beforeSeq == null, 'afterSeq and beforeSeq are exclusive');
    final queryParts = <String>[
      if (afterSeq != null) 'afterSeq=${Uri.encodeQueryComponent(afterSeq.toString())}',
      if (beforeSeq != null) 'beforeSeq=${Uri.encodeQueryComponent(beforeSeq.toString())}',
      if (limit != null) 'limit=${Uri.encodeQueryComponent(limit.toString())}',
    ];
    final base = '/dates/$dateId/chat/messages';
    return queryParts.isEmpty ? base : '$base?${queryParts.join('&')}';
  }

  /// POST /dates/{dateId}/chat/messages - Send a message (idempotent by clientMessageId)
  String sendMessage(String dateId) => '/dates/$dateId/chat/messages';

  /// POST /dates/{dateId}/chat/read - Mark messages up to a seq as read (204)
  String markRead(String dateId) => '/dates/$dateId/chat/read';

  /// GET /dates/{dateId}/chat/stream - Live signals as `text/event-stream` (409 unless OPEN)
  String stream(String dateId) => '/dates/$dateId/chat/stream';
}

// ====================
// MARKETING ENDPOINTS
// ====================
class _MarketingEndpoints {
  /// POST /marketing/preference - Create marketing preference
  String createPreference() => '/marketing/preference';

  /// PUT /marketing/preference - Update marketing preference
  String updatePreference() => '/marketing/preference';

  /// GET /marketing/preference - Get marketing preference
  String getPreference() => '/marketing/preference';
}

// ====================
// WALLET ENDPOINTS
// ====================
class _WalletEndpoints {
  /// GET /wallet/balance - Get wallet balance
  String getBalance() => '/wallet/balance';

  /// GET /wallet/transactions - Get transaction history (paginated)
  ///
  /// Supports filtering by type and multiple statuses:
  /// - type: PURCHASE, SPEND, REFUND, ADJUSTMENT
  /// - statuses: PENDING, COMPLETED, FAILED, CANCELLED, REFUNDED, REFUND_FAILED
  String getTransactions({
    required int limit,
    required int offset,
    String? type,
    List<String>? statuses,
  }) {
    final queryParts = <String>[];
    queryParts.add('limit=${Uri.encodeQueryComponent(limit.toString())}');
    queryParts.add('offset=${Uri.encodeQueryComponent(offset.toString())}');

    if (type != null) {
      queryParts.add('type=${Uri.encodeQueryComponent(type)}');
    }

    // Add multiple status parameters
    if (statuses != null && statuses.isNotEmpty) {
      for (final status in statuses) {
        queryParts.add('status=${Uri.encodeQueryComponent(status)}');
      }
    }

    return '/wallet/transactions?${queryParts.join('&')}';
  }

  /// POST /wallet/purchase - Purchase tokens
  String purchase() => '/wallet/purchase';

  /// POST /wallet/spend - Spend tokens on a date
  String spend() => '/wallet/spend';

  /// POST /wallet/refund - Request refund
  String refund() => '/wallet/refund';
}

// ====================
// DATE PREFERENCES ENDPOINTS (RFC-005 §5)
// ====================
class _DatePreferencesEndpoints {
  /// GET /users/me/date-preferences - The user's date preferences, or the defaults
  String getCurrentUser() => '/users/me/date-preferences';

  /// PATCH /users/me/date-preferences - Replace one or more sections
  String updateCurrentUser() => '/users/me/date-preferences';

  /// GET /date-preferences/options?cityId={cityId} - Every option list the screens render
  ///
  /// Without [cityId], the server uses the user's first dating city.
  String options({int? cityId}) {
    if (cityId != null) {
      return '/date-preferences/options?cityId=${Uri.encodeQueryComponent(cityId.toString())}';
    }
    return '/date-preferences/options';
  }

  /// GET /city/{cityId}/districts - A city's districts, sorted by name
  String districts(int cityId) => '/city/$cityId/districts';

  /// GET /city/all - Every city users can date in (RFC-004 D-14)
  String cities() => '/city/all';
}

// ====================
// MATCH PREFERENCES ENDPOINTS (RFC-007 §5)
// ====================
class _MatchPreferencesEndpoints {
  /// GET /users/me/match-preferences - The user's match preferences, or the defaults
  String getCurrentUser() => '/users/me/match-preferences';

  /// PATCH /users/me/match-preferences - Replace one or more filters
  String updateCurrentUser() => '/users/me/match-preferences';

  /// GET /match-preferences/options - Bounds, distance stops, the age default and the gender
  /// suggestion
  String options() => '/match-preferences/options';
}

// ====================
// SAFETY ENDPOINTS (RFC-006 §5 "Safety")
// ====================
class _SafetyEndpoints {
  /// GET /safety/reasons - Report reasons, in display order
  String reasons() => '/safety/reasons';

  /// POST /dates/{dateId}/report/evidence-url - Presigned upload for one evidence image
  String evidenceUrl(String dateId) => '/dates/$dateId/report/evidence-url';

  /// POST /dates/{dateId}/report - Report the partner, or cancel on safety grounds
  String report(String dateId) => '/dates/$dateId/report';

  /// POST /safety/content-reports - Report a profile or one of its photos, without a date
  /// (RFC-009 §5.5)
  String contentReports() => '/safety/content-reports';

  /// POST /safety/blocks - Block a match, without a report (RFC-009 §5.8)
  String blocks() => '/safety/blocks';
}

// ====================
// VERIFICATION ENDPOINTS (RFC-008 §6 "User")
// ====================
class _VerificationEndpoints {
  /// GET /users/me/verification - The signed-in user's verification status
  String status() => '/users/me/verification';

  /// POST /users/me/verification/attempts - Start an attempt and get a selfie upload link
  String attempts() => '/users/me/verification/attempts';

  /// POST /users/me/verification/attempts/{attemptId}/submit - Say the selfie is uploaded
  String submit(String attemptId) => '/users/me/verification/attempts/$attemptId/submit';

  /// POST /users/me/verification/age-check - Start Didit's ID check and get its link
  String ageCheck() => '/users/me/verification/age-check';
}

// ====================
// NOTICES ENDPOINTS (RFC-009 §5.7, §6)
// ====================
class _NoticesEndpoints {
  /// GET /users/me/notices - The signed-in user's notices, newest first
  String list() => '/users/me/notices';

  /// POST /users/me/notices/{noticeId}/read - Mark one of them read (204)
  String markRead(int noticeId) => '/users/me/notices/$noticeId/read';
}

// ====================
// LEGAL ENDPOINTS (RFC-009 §6)
// ====================
class _LegalEndpoints {
  /// GET /legal/documents?cityId={cityId} - The current documents for the city's region
  ///
  /// Without [cityId], the server answers for the `ALL` region.
  String documents({int? cityId}) {
    if (cityId != null) {
      return '/legal/documents?cityId=${Uri.encodeQueryComponent(cityId.toString())}';
    }
    return '/legal/documents';
  }

  /// GET /users/me/consents - The newest consent per kind; POST - grant or withdraw
  String consents() => '/users/me/consents';
}
