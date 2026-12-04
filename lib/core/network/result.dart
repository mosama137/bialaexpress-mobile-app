/// A simple, modern Dart sealed class representing success or failure.
sealed class Result<T> {
  const Result();
}

class Success<T> extends Result<T> {
  final T data;

  /// Non-null when [data] was served from an offline/fallback cache snapshot
  /// rather than a live network response.
  final DateTime? cachedAt;

  const Success(this.data, {this.cachedAt});
}

class Failure<T> extends Result<T> {
  final String message;

  /// Backend error code (e.g. 'ACCOUNT_NOT_VERIFIED'), when the caller needs
  /// to branch on the failure kind rather than just display the message.
  final String? code;
  final int? retryAfterSeconds;
  const Failure(this.message, {this.code, this.retryAfterSeconds});
}
