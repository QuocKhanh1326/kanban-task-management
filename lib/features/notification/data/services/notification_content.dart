import 'package:flutter_local_notifications/flutter_local_notifications.dart';

// Định dạng nội dung thông báo đẩy, tô màu xanh thương hiệu cho các thẻ @nhắc tên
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

// Khởi tạo danh sách nút thao tác phù hợp theo loại thông báo
List<AndroidNotificationAction> buildNotificationActions(String type) {
  final normalizedType = type.toUpperCase();
  final canReply =
      normalizedType.contains('MENTION') || normalizedType.contains('COMMENT');
  return <AndroidNotificationAction>[
    const AndroidNotificationAction(
      'mark_read',
      'Đánh dấu đã đọc',
      cancelNotification: true,
      // Dùng phiên Auth và luồng chờ khởi động của ứng dụng để lưu trạng thái.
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
