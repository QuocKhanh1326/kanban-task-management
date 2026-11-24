/// Phiên bản ứng dụng hiển thị trên giao diện (truyền qua --dart-define=APP_VERSION khi build CI/CD).
const String kAppVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.0.0',
);
