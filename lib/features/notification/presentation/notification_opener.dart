import 'package:flutter/widgets.dart';

import '../domain/entities/app_notification.dart';

typedef NotificationOpener = Future<void> Function(
  BuildContext context,
  AppNotification notification, {
  bool isReply,
});
