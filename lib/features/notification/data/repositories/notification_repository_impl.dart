import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/errors/failures.dart';
import '../datasources/notification_remote_data_source.dart';
import '../../domain/entities/app_notification.dart';
import '../../domain/repositories/notification_repository.dart';

// Triển khai NotificationRepository xử lý ngoại lệ và ánh xạ kết quả với Either<Failure, ...>
class NotificationRepositoryImpl implements NotificationRepository {
  final NotificationRemoteDataSource remoteDataSource;
  final SupabaseClient? client;

  NotificationRepositoryImpl({required this.remoteDataSource, this.client});

  @override
  String? get currentAccountId {
    final id = _resolveUserId(null);
    return id.isEmpty ? null : id;
  }

  String _resolveUserId(String? userId) {
    if (userId != null && userId.isNotEmpty) return userId;
    try {
      final authUser =
          client?.auth.currentUser ?? Supabase.instance.client.auth.currentUser;
      return authUser?.id ?? '';
    } catch (_) {
      return '';
    }
  }

  @override
  Future<Either<Failure, List<AppNotification>>> getNotifications([
    String? userId,
  ]) async {
    try {
      final uid = _resolveUserId(userId);
      if (uid.isEmpty) {
        return const Left(
          AuthFailure('Phiên đăng nhập không hợp lệ hoặc đã hết hạn.'),
        );
      }
      final result = await remoteDataSource.getNotifications(uid);
      return Right(result);
    } catch (_) {
      return const Left(ServerFailure('Không thể tải danh sách thông báo.'));
    }
  }

  @override
  Future<Either<Failure, AppNotification>> getNotificationById(
    String id,
  ) async {
    try {
      final notification = await remoteDataSource.getNotificationById(id);
      if (notification == null) {
        return const Left(
          PermissionFailure(
            'Thông báo đã bị xóa hoặc không thuộc tài khoản hiện tại.',
          ),
        );
      }
      return Right(notification.toEntity());
    } catch (_) {
      return const Left(
        ServerFailure(
          'Không thể xác minh thông báo. Vui lòng kiểm tra kết nối mạng.',
        ),
      );
    }
  }

  @override
  Future<Either<Failure, void>> markAsRead(String id) async {
    try {
      await remoteDataSource.markAsRead(id);
      return const Right(null);
    } catch (_) {
      return const Left(
        ServerFailure('Không thể cập nhật trạng thái thông báo.'),
      );
    }
  }

  @override
  Future<Either<Failure, void>> markAllAsRead([String? userId]) async {
    try {
      final uid = _resolveUserId(userId);
      if (uid.isEmpty) {
        return const Left(
          AuthFailure('Phiên đăng nhập không hợp lệ hoặc đã hết hạn.'),
        );
      }
      await remoteDataSource.markAllAsRead(uid);
      return const Right(null);
    } catch (_) {
      return const Left(
        ServerFailure('Không thể đánh dấu tất cả thông báo đã đọc.'),
      );
    }
  }

  @override
  Future<Either<Failure, void>> deleteNotification(String id) async {
    try {
      await remoteDataSource.deleteNotification(id);
      return const Right(null);
    } catch (_) {
      return const Left(ServerFailure('Không thể xóa thông báo.'));
    }
  }

  @override
  NotificationSubscription? subscribeToNotifications({
    required String userId,
    required void Function(AppNotification notification) onInserted,
    required void Function(AppNotification notification) onUpdated,
    required void Function(String id) onDeleted,
  }) {
    try {
      final channel = remoteDataSource.subscribeToNotifications(
        userId: userId,
        onInserted: (model) => onInserted(model.toEntity()),
        onUpdated: (model) => onUpdated(model.toEntity()),
        onDeleted: onDeleted,
      );
      return NotificationSubscription(
        () => remoteDataSource.unsubscribe(channel),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> unsubscribe(NotificationSubscription subscription) async {
    try {
      await subscription.cancel();
    } catch (_) {}
  }
}
