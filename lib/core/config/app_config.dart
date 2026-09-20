class AppConfig {
  const AppConfig({
    required this.baseUrl,
    this.apiPrefix = '/api/loan-management',
    this.appVersion = '1.0.0',
    this.timeoutSeconds = 30,
  });

  final String baseUrl;
  final String apiPrefix;
  final String appVersion;
  final int timeoutSeconds;

  String get apiBaseUrl => '$baseUrl$apiPrefix';

  static AppConfig fromEnvironment() {
    const baseUrl = String.fromEnvironment(
      'BASE_URL',
      defaultValue: 'https://pos.kneayerng.com',
    );
    const appVersion =
        String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0');
    const timeoutSeconds =
        int.fromEnvironment('TIMEOUT_SECONDS', defaultValue: 30);
    return const AppConfig(
      baseUrl: baseUrl,
      appVersion: appVersion,
      timeoutSeconds: timeoutSeconds,
    );
  }
}
