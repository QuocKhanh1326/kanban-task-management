import 'package:flutter_local_notifications/flutter_local_notifications.dart';

String formatMentionMarkup(String body) {
  if (!body.contains('@')) return body;
  final mentionRegex = RegExp(
    r'(@[A-ZÀ-Ỹ][\p{L}0-9_]*(?:\s+[A-ZÀ-Ỹ][\p{L}0-9_]*)*|@[a-zA-Z0-9_\.]+)',
    unicode: true,
  );
  return body.replaceAllMapped(
    mentionRegex,
    (match) => '<font color="#38BDF8"><b>${match.group(0)}</b></font>',
  );
}

List<AndroidNotificationAction> buildNotificationActions(String type) {
  final normalizedType = type.toUpperCase();
  final canReply =
      normalizedType.contains('MENTION') || normalizedType.contains('COMMENT');
  return <AndroidNotificationAction>[
    const AndroidNotificationAction(
      'mark_read',
      'Đánh dấu đã đọc',
      cancelNotification: true,
      showsUserInterface: true,
    ),
    if (canReply)
      const AndroidNotificationAction(
        'reply',
        'Trả lời',
        showsUserInterface: true,
      ),
  ];
}
