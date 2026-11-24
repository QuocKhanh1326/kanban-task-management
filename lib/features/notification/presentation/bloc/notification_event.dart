import '../../domain/entities/app_notification.dart';

// Các sự kiện tương tác với NotificationBloc
abstract class NotificationEvent {
  const NotificationEvent();
}

abstract class NotificationMutation extends NotificationEvent {
  const NotificationMutation();
}

// Yêu cầu tải danh sách thông báo của người dùng
class LoadNotifications extends NotificationEvent {
  final String? userId;

  const LoadNotifications([this.userId]);
}

// Yêu cầu đánh dấu một thông báo đã đọc
class MarkAsRead extends NotificationMutation {
  final String id;

  const MarkAsRead(this.id);
}

// Yêu cầu đánh dấu tất cả thông báo của người dùng đã đọc
class MarkAllAsRead extends NotificationMutation {
  final String? userId;

  const MarkAllAsRead([this.userId]);
}

// Yêu cầu xóa một thông báo
class DeleteNotification extends NotificationMutation {
  final String id;

  const DeleteNotification(this.id);
}

// Nhận thông báo mới từ kênh Supabase Realtime
class NotificationReceivedRealtime extends NotificationEvent {
  final AppNotification notification;

  const NotificationReceivedRealtime(this.notification);
}

// Nhận cập nhật thông báo từ kênh Supabase Realtime
class NotificationUpdatedRealtime extends NotificationEvent {
  final AppNotification notification;

  const NotificationUpdatedRealtime(this.notification);
}

// Nhận sự kiện xóa thông báo từ kênh Supabase Realtime
class NotificationDeletedRealtime extends NotificationEvent {
  final String id;

  const NotificationDeletedRealtime(this.id);
}

// Chuyển đổi bộ lọc danh mục thông báo (all, mentions, assigned)
class NotificationFilterChanged extends NotificationEvent {
  final String filter;

  const NotificationFilterChanged(this.filter);
}

// Yêu cầu mở kênh lắng nghe Supabase Realtime
class NotificationSubscribeRequested extends NotificationEvent {
  final String userId;

  const NotificationSubscribeRequested(this.userId);
}

// Yêu cầu hủy đăng ký kênh lắng nghe Supabase Realtime
class NotificationUnsubscribeRequested extends NotificationEvent {
  const NotificationUnsubscribeRequested();
}
