import 'package:flutter/material.dart';

import '../../core/widgets/app_snack_bar.dart';

// Khóa điều hướng và thông báo dùng chung trong phạm vi ứng dụng.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
final appScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
final appSnackBarObserver = AppSnackBarNavigatorObserver(
  appScaffoldMessengerKey,
);

// Lỗi đồng bộ có hành động thử lại nhưng không giữ các lỗi khác chờ vô hạn.
void showSyncFailure(String message, VoidCallback retry) {
  showAppSnackBarOn(
    appScaffoldMessengerKey.currentState,
    message,
    kind: AppSnackBarKind.warning,
    onRetry: retry,
  );
}
