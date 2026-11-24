/// Cấu hình tên miền HTTPS duy nhất cho Android App Links của KBoard.
///
/// Mặc định dùng `kboard-links.pages.dev`, có thể ghi đè khi build bằng
/// `--dart-define=APP_LINK_HOST=<domain>`.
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
