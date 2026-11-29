class ApiConfig {
  ApiConfig._();

  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static const Duration requestTimeout = Duration(seconds: 90);

  static String get normalizedBaseUrl {
    return baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  }

  static bool get isConfigured => normalizedBaseUrl.isNotEmpty;

  static Uri get recognitionUri =>
      Uri.parse('$normalizedBaseUrl/v1/recognitions');

  static Uri get healthUri => Uri.parse('$normalizedBaseUrl/health');
}
