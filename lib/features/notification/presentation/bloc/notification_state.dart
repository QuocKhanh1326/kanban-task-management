import 'package:flutter/foundation.dart';

import '../../domain/entities/app_notification.dart';

// Các trạng thái của NotificationBloc
abstract class NotificationState {
  const NotificationState();
}

// Trạng thái khởi tạo ban đầu
class NotificationInitial extends NotificationState {
  const NotificationInitial();
}

// Trạng thái đang tải dữ liệu thông báo
class NotificationLoading extends NotificationState {
  const NotificationLoading();
}

// Trạng thái đã tải thành công danh sách thông báo
class NotificationLoaded extends NotificationState {
  final List<AppNotification> notifications;
  final List<AppNotification> filteredNotifications;
  final int unreadCount;
  final String currentFilter;
  final String? errorMessage;

  NotificationLoaded({
    required this.notifications,
    List<AppNotification>? filteredNotifications,
    int? unreadCount,
    this.currentFilter = 'all',
    this.errorMessage,
  }) : unreadCount =
           unreadCount ?? notifications.where((n) => !n.isRead).length,
       filteredNotifications =
           filteredNotifications ??
           filterNotifications(notifications, currentFilter);

  // Bộ lọc danh mục thông báo theo tab
  static List<AppNotification> filterNotifications(
    List<AppNotification> items,
    String filter,
  ) {
    if (filter == 'mentions') {
      return items.where((n) => n.isMention).toList();
    } else if (filter == 'assigned') {
      return items.where((n) => n.isAssignment).toList();
    }
    return items;
  }

  NotificationLoaded copyWith({
    List<AppNotification>? notifications,
    String? currentFilter,
    String? errorMessage,
  }) {
    final newItems = notifications ?? this.notifications;
    final newFilter = currentFilter ?? this.currentFilter;
    return NotificationLoaded(
      notifications: newItems,
      errorMessage: errorMessage,
      currentFilter: newFilter,
      filteredNotifications: filterNotifications(newItems, newFilter),
      unreadCount: newItems.where((n) => !n.isRead).length,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NotificationLoaded &&
        listEquals(other.notifications, notifications) &&
        listEquals(other.filteredNotifications, filteredNotifications) &&
        other.unreadCount == unreadCount &&
        other.currentFilter == currentFilter &&
        other.errorMessage == errorMessage;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAll(notifications),
    currentFilter,
    errorMessage,
    unreadCount,
  );
}

// Trạng thái phát sinh lỗi khi xử lý thông báo
class NotificationError extends NotificationState {
  final String message;

  const NotificationError(this.message);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NotificationError && other.message == message;
  }

  @override
  int get hashCode => message.hashCode;
}
