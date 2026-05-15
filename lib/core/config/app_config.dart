class AppConfig {
  const AppConfig._();

  static const String baseUrl = String.fromEnvironment(
    'DIRECTOR_API_BASE_URL',
    defaultValue: 'https://leemon.kz',
  );

  static const String appName = 'Leemon Boss';

  static const bool enableNetworkLogs = bool.fromEnvironment(
    'ENABLE_NETWORK_LOGS',
    defaultValue: true,
  );
}
