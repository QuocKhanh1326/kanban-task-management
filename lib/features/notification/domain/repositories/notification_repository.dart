import '../../../../core/errors/failures.dart';
import '../../../../core/utils/either.dart';
import '../entities/app_notification.dart';

export '../../../../core/utils/either.dart';

class NotificationSubscription {
  final Future<void> Function() _cancel;
  NotificationSubscription(this._cancel);
  Future<void> cancel() => _cancel();
}

abstract class NotificationRepository {
  String? get currentAccountId;
  Future<Either<Failure, List<AppNotification>>> getNotifications([
    String? userId,
  ]);
  Future<Either<Failure, AppNotification>> getNotificationById(String id);
  Future<Either<Failure, void>> markAsRead(String id);
  Future<Either<Failure, void>> markAllAsRead([String? userId]);
  Future<Either<Failure, void>> deleteNotification(String id);
  NotificationSubscription? subscribeToNotifications({
    required String userId,
    required void Function(AppNotification notification) onInserted,
    required void Function(AppNotification notification) onUpdated,
    required void Function(String id) onDeleted,
  });
  Future<void> unsubscribe(NotificationSubscription subscription);
}
