/// Base exception for all API-related errors
sealed class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final dynamic originalError;
  final StackTrace? stackTrace;

  const ApiException(
    this.message, {
    this.statusCode,
    this.originalError,
    this.stackTrace,
  });

  @override
  String toString() => 'ApiException: $message (status: $statusCode)';
}

/// 400 Bad Request - Validation errors
class ValidationException extends ApiException {
  final Map<String, List<String>>? fieldErrors;

  const ValidationException(
    super.message, {
    this.fieldErrors,
    super.statusCode = 400,
    super.originalError,
    super.stackTrace,
  });

  @override
  String toString() {
    if (fieldErrors != null && fieldErrors!.isNotEmpty) {
      final errors = fieldErrors!.entries
          .map((e) => '${e.key}: ${e.value.join(", ")}')
          .join('; ');
      return 'ValidationException: $message - $errors';
    }
    return 'ValidationException: $message';
  }
}

/// 401 Unauthorized - Invalid or expired token
class UnauthorizedException extends ApiException {
  const UnauthorizedException(
    super.message, {
    super.statusCode = 401,
    super.originalError,
    super.stackTrace,
  });
}

/// 403 Forbidden - Valid token but insufficient permissions
class ForbiddenException extends ApiException {
  const ForbiddenException(
    super.message, {
    super.statusCode = 403,
    super.originalError,
    super.stackTrace,
  });
}

/// 403 `VERIFICATION_REQUIRED`: a date or chat action was refused because the signed-in user
/// isn't selfie-verified yet (RFC-008 §5.3).
///
/// It is a [ForbiddenException], so code that already handles a 403 keeps working. A screen
/// that knows about verification catches this first and shows the wall instead of an error.
class VerificationRequiredFailure extends ForbiddenException {
  /// The `error` code of the 403 body.
  static const String code = 'VERIFICATION_REQUIRED';

  const VerificationRequiredFailure(
    super.message, {
    super.statusCode = 403,
    super.originalError,
    super.stackTrace,
  });

  @override
  String toString() => 'VerificationRequiredFailure: $message';
}

/// 404 Not Found
class NotFoundException extends ApiException {
  const NotFoundException(
    super.message, {
    super.statusCode = 404,
    super.originalError,
    super.stackTrace,
  });
}

/// 409 Conflict - Resource already exists or state conflict
class ConflictException extends ApiException {
  const ConflictException(
    super.message, {
    super.statusCode = 409,
    super.originalError,
    super.stackTrace,
  });
}

/// 409 `ACCOUNT_DELETED`: `POST /users` for a uid whose account was deleted (RFC-011 §5.6,
/// D-12). Signing up again doesn't restore it; the app shows the "account deleted" screen.
///
/// It is a [ConflictException], so code that already handles a 409 keeps working.
class AccountDeletedFailure extends ConflictException {
  /// The `error` code of the 409 body.
  static const String code = 'ACCOUNT_DELETED';

  const AccountDeletedFailure(
    super.message, {
    super.statusCode = 409,
    super.originalError,
    super.stackTrace,
  });

  @override
  String toString() => 'AccountDeletedFailure: $message';
}

/// 409 `DATE_OVERLAP`: `POST /dates/{id}/deposit` when the caller has already paid for another date
/// that overlaps this one. Nothing is charged, and paying again can't work until one of the two
/// dates is cancelled.
///
/// It is about the caller's own dates only. Their partner must never be told.
///
/// It is a [ConflictException], so code that already handles a 409 keeps working.
class DateOverlapFailure extends ConflictException {
  /// The `error` code of the 409 body.
  static const String code = 'DATE_OVERLAP';

  const DateOverlapFailure(
    super.message, {
    super.statusCode = 409,
    super.originalError,
    super.stackTrace,
  });

  @override
  String toString() => 'DateOverlapFailure: $message';
}

/// 409 `insufficient_balance`: the wallet holds fewer tokens than the action costs.
///
/// It is a [ConflictException], so code that already handles a 409 keeps working.
class InsufficientBalanceFailure extends ConflictException {
  /// The `error` code of the 409 body.
  static const String code = 'insufficient_balance';

  const InsufficientBalanceFailure(
    super.message, {
    super.statusCode = 409,
    super.originalError,
    super.stackTrace,
  });

  @override
  String toString() => 'InsufficientBalanceFailure: $message';
}

/// 429 Too Many Requests - Rate limiting
class RateLimitException extends ApiException {
  final Duration? retryAfter;

  const RateLimitException(
    super.message, {
    this.retryAfter,
    super.statusCode = 429,
    super.originalError,
    super.stackTrace,
  });
}

/// 500-599 Server errors
class ServerException extends ApiException {
  const ServerException(
    super.message, {
    super.statusCode = 500,
    super.originalError,
    super.stackTrace,
  });
}

/// Network connectivity issues (no internet, timeout, etc.)
class NetworkException extends ApiException {
  const NetworkException(
    super.message, {
    super.originalError,
    super.stackTrace,
  }) : super(statusCode: null);
}

/// Unexpected/unknown errors
class UnknownApiException extends ApiException {
  const UnknownApiException(
    super.message, {
    super.statusCode,
    super.originalError,
    super.stackTrace,
  });
}
