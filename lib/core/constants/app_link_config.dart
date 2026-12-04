class AppLinkConfig {
  AppLinkConfig._();

  static const String defaultHttpsHost = 'kboard-links.pages.dev';

  static const String httpsHost = String.fromEnvironment(
    'APP_LINK_HOST',
    defaultValue: defaultHttpsHost,
  );

  static String get normalizedHost {
    final value = httpsHost.trim().toLowerCase();
    return value.isEmpty ? defaultHttpsHost : value;
  }
}
