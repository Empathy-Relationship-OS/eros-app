enum Environment {
  local,
  develop,
  beta,
  production;

  static Environment get current {
    const envString = String.fromEnvironment('ENV', defaultValue: 'local');
    return Environment.values.firstWhere(
      (e) => e.name == envString,
      orElse: () => Environment.local,
    );
  }
}

class ApiConfig {
  /// The backend this build talks to.
  static String get baseUrl => baseUrlFor(Environment.current);

  /// Every host but local is under meetmymuse.com. `muse.app` isn't ours.
  static String baseUrlFor(Environment environment) {
    switch (environment) {
      case Environment.local:
        return 'http://localhost:8940';
      case Environment.develop:
      // There is no beta server. Beta builds take test payments, as the dev server does.
      case Environment.beta:
        return 'https://api.dev.meetmymuse.com';
      case Environment.production:
        return 'https://api.meetmymuse.com';
    }
  }

  // Timeouts
  static Duration get connectTimeout => Environment.current == Environment.local
      ? const Duration(seconds: 60)
      : const Duration(seconds: 30);

  static Duration get receiveTimeout => Environment.current == Environment.local
      ? const Duration(seconds: 60)
      : const Duration(seconds: 30);

  // Retry configuration
  static const int maxRetries = 3;
  static const Duration retryDelay = Duration(seconds: 1);

  // Rate limiting
  static const Duration rateLimitBackoff = Duration(seconds: 5);

  // Logging
  static bool get enableDetailedLogging =>
      Environment.current == Environment.local ||
      Environment.current == Environment.develop;
}
