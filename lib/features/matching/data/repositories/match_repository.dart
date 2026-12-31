import 'package:logger/logger.dart';
import 'package:eros_app/core/network/api_client.dart';
import 'package:eros_app/core/network/api_endpoints.dart';
import 'package:eros_app/core/network/exceptions/api_exception.dart';
import 'package:eros_app/features/matching/domain/models/match_models.dart';

/// Repository for match-related API operations
class MatchRepository {
  final ApiClient _apiClient;
  final Logger _logger = Logger();

  MatchRepository(this._apiClient);

  /// Fetch daily batch of matches
  ///
  /// Returns a batch of up to 7 unserved matches for the authenticated user.
  /// Users can fetch maximum 3 batches per day (21 total matches).
  ///
  /// Returns:
  /// - [DailyBatchResponse] on success (200)
  /// - `null` if no matches available (204 No Content)
  ///
  /// Throws:
  /// - [RateLimitException] if daily batch limit exceeded (429) with resetAt time
  /// - [UnauthorizedException] if not authenticated (401)
  /// - Other [ApiException] subclasses for other errors
  Future<DailyBatchResponse?> fetchDailyBatch() async {
    try {
      _logger.d('🎯 Fetching daily match batch');

      final response = await _apiClient.get<Map<String, dynamic>?>(
        ApiEndpoints.match.fetchBatch(),
      );

      // Handle 204 No Content (null response)
      if (response == null) {
        _logger.d('ℹ️  No matches available (204 No Content)');
        return null;
      }

      final batchResponse = DailyBatchResponse.fromJson(response);
      _logger.d(
        '✅ Fetched batch ${batchResponse.batchNumber} with ${batchResponse.profiles.length} profiles. Remaining: ${batchResponse.remainingBatches}',
      );

      return batchResponse;
    } on RateLimitException catch (e) {
      // 429 - daily batch limit exceeded
      _logger.w('⏰ Daily batch limit exceeded. Retry after: ${e.retryAfter}');
      _logger.d('Original error data: ${e.originalError}');
      rethrow;
    } on ApiException catch (e) {
      _logger.e('🚨 Failed to fetch daily batch. Type: ${e.runtimeType}, Message: ${e.message}');
      _logger.d('Status code: ${e.statusCode}, Original error: ${e.originalError}');
      rethrow;
    } catch (e, stackTrace) {
      _logger.e('🚨 Unexpected error in fetchDailyBatch', error: e, stackTrace: stackTrace);
      rethrow;
    }
  }

  /// Take action on a match (like or pass)
  ///
  /// Sends user's action (like/pass) on a match they've been served.
  ///
  /// Returns:
  /// - [MutualMatchInfo] if both users liked each other (200)
  /// - `null` if action recorded but no mutual match (204 No Content)
  ///
  /// Throws:
  /// - [ValidationException] if invalid matchId (400)
  /// - [UnauthorizedException] if not authenticated (401)
  /// - [ForbiddenException] if user doesn't own this match (403)
  /// - [ConflictException] if user already took action on this match (409)
  /// - Other [ApiException] subclasses for other errors
  Future<MutualMatchInfo?> takeMatchAction(int matchId, bool liked) async {
    try {
      _logger.d('💘 Taking action on match $matchId: ${liked ? "LIKE" : "PASS"}');

      final request = MatchActionRequest(liked: liked);
      final response = await _apiClient.patch<Map<String, dynamic>?>(
        ApiEndpoints.match.action(matchId.toString()),
        data: request.toJson(),
      );

      // Handle 204 No Content (action recorded, no mutual match)
      if (response == null) {
        _logger.d('✅ Action recorded, no mutual match');
        return null;
      }

      // 200 OK - mutual match!
      // Response structure: { mutualMatchInfo: {...}, dateId: 4 }, or the match info on its own
      // when no date was made.
      final mutualMatchInfoData =
          response['mutualMatchInfo'] as Map<String, dynamic>? ?? response;
      final dateId = response['dateId'] as int?;

      // Merge dateId into mutualMatchInfo for parsing
      final mergedData = {
        ...mutualMatchInfoData,
        if (dateId != null) 'dateId': dateId,
      };

      final mutualMatch = MutualMatchInfo.fromJson(mergedData);
      _logger.d('🎉 MUTUAL MATCH! matchId=${mutualMatch.matchId}, dateId=${mutualMatch.dateId}');
      return mutualMatch;
    } on ConflictException {
      _logger.w('⚠️  User already took action on match $matchId');
      rethrow;
    } on ForbiddenException {
      _logger.e('🚫 User does not own match $matchId');
      rethrow;
    } on ApiException catch (e) {
      _logger.e('🚨 Failed to take match action. Type: ${e.runtimeType}, Message: ${e.message}');
      _logger.d('Status code: ${e.statusCode}, Original error: ${e.originalError}');
      rethrow;
    } catch (e, stackTrace) {
      _logger.e('🚨 Unexpected error in takeMatchAction', error: e, stackTrace: stackTrace);
      rethrow;
    }
  }

  /// Fetch profiles user passed on in last 24 hours
  ///
  /// Returns all profiles the user said "no" to within the last 24 hours,
  /// allowing them to reconsider their decision. This is a "second chance"
  /// feature for accidental passes.
  ///
  /// The 24-hour window is calculated from the servedAt timestamp.
  /// Users can change pass→like within this window using [takeMatchAction].
  ///
  /// Returns:
  /// - List of [UserMatchProfile] if passes exist (200)
  /// - Empty list if no passes in last 24 hours (200)
  ///
  /// Throws:
  /// - [UnauthorizedException] if not authenticated (401)
  /// - Other [ApiException] subclasses for other errors
  Future<List<UserMatchProfile>> fetchLast24HourPasses() async {
    try {
      _logger.d('🔄 Fetching last 24 hour passes');

      final response = await _apiClient.get<List<dynamic>>(
        ApiEndpoints.match.getLast24Hours(),
      );

      // Handle empty list
      if (response.isEmpty) {
        _logger.d('ℹ️  No passes in last 24 hours');
        return [];
      }

      final profiles = response
          .map((json) => UserMatchProfile.fromJson(json as Map<String, dynamic>))
          .toList();

      _logger.d('✅ Fetched ${profiles.length} profiles from last 24 hours');
      return profiles;
    } on ApiException catch (e) {
      _logger.e('🚨 Failed to fetch last 24 hour passes. Type: ${e.runtimeType}, Message: ${e.message}');
      _logger.d('Status code: ${e.statusCode}, Original error: ${e.originalError}');
      rethrow;
    } catch (e, stackTrace) {
      _logger.e('🚨 Unexpected error in fetchLast24HourPasses', error: e, stackTrace: stackTrace);
      rethrow;
    }
  }
}
