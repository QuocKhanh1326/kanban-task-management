import 'package:flutter/material.dart';

import '../../core/widgets/app_snack_bar.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
final appScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
final appSnackBarObserver = AppSnackBarNavigatorObserver(
  appScaffoldMessengerKey,
);

void showSyncFailure(String message, VoidCallback retry) {
  showAppSnackBarOn(
    appScaffoldMessengerKey.currentState,
    message,
    kind: AppSnackBarKind.warning,
    onRetry: retry,
  );
}
