import 'dart:async';

/// Tín hiệu hoàn tất đồng bộ theo tài khoản, không mang dữ liệu hoặc SDK.
abstract final class OfflineSyncEvents {
  static final completions = StreamController<String?>.broadcast();
}
