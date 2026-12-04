import '../../domain/entities/app_notification.dart';

abstract class NotificationEvent {
  const NotificationEvent();
}

abstract class NotificationMutation extends NotificationEvent {
  const NotificationMutation();
}

class LoadNotifications extends NotificationEvent {
  final String? userId;

  const LoadNotifications([this.userId]);
}

class MarkAsRead extends NotificationMutation {
  final String id;

  const MarkAsRead(this.id);
}

class MarkAllAsRead extends NotificationMutation {
  final String? userId;

  const MarkAllAsRead([this.userId]);
}

class DeleteNotification extends NotificationMutation {
  final String id;

  const DeleteNotification(this.id);
}

class NotificationReceivedRealtime extends NotificationEvent {
  final AppNotification notification;

  const NotificationReceivedRealtime(this.notification);
}

class NotificationUpdatedRealtime extends NotificationEvent {
  final AppNotification notification;

  const NotificationUpdatedRealtime(this.notification);
}

class NotificationDeletedRealtime extends NotificationEvent {
  final String id;

  const NotificationDeletedRealtime(this.id);
}

class NotificationFilterChanged extends NotificationEvent {
  final String filter;

  const NotificationFilterChanged(this.filter);
}

class NotificationSubscribeRequested extends NotificationEvent {
  final String userId;

  const NotificationSubscribeRequested(this.userId);
}

class NotificationUnsubscribeRequested extends NotificationEvent {
  const NotificationUnsubscribeRequested();
}
