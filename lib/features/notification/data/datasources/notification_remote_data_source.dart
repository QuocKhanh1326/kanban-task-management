import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/notification_model.dart';

// Giao diện nguồn dữ liệu từ xa cho phân hệ Thông báo
abstract class NotificationRemoteDataSource {
  Future<List<NotificationModel>> getNotifications(String userId);
  Future<NotificationModel?> getNotificationById(String id);
  Future<void> markAsRead(String id);
  Future<void> markAllAsRead(String userId);
  Future<void> deleteNotification(String id);
  RealtimeChannel subscribeToNotifications({
    required String userId,
    required void Function(NotificationModel notification) onInserted,
    required void Function(NotificationModel notification) onUpdated,
    required void Function(String id) onDeleted,
  });
  Future<void> unsubscribe(RealtimeChannel channel);
}

// Ánh xạ cùng quan hệ tác giả cho danh sách và sự kiện Realtime.
class NotificationRemoteDataSourceImpl implements NotificationRemoteDataSource {
  final SupabaseClient client;
  NotificationRemoteDataSourceImpl({required this.client});
  static const _selection =
      'id,user_id,actor_id,board_id,card_id,comment_id,title,type,message,is_read,created_at,'
      'profiles!notifications_actor_id_fkey(id,full_name,email,avatar_url)';

  @override
  Future<List<NotificationModel>> getNotifications(String userId) async {
    final rows = await client
        .from('notifications')
        .select(_selection)
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    return rows.map(NotificationModel.fromMap).toList();
  }

  @override
  Future<NotificationModel?> getNotificationById(String id) async {
    final row = await client
        .from('notifications')
        .select(_selection)
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : NotificationModel.fromMap(row);
  }

  @override
  Future<void> markAsRead(String id) async {
    await client
        .from('notifications')
        .update({'is_read': true})
        .eq('id', id)
        .select('id')
        .single();
  }

  @override
  Future<void> markAllAsRead(String userId) async {
    await client
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', userId)
        .eq('is_read', false);
  }

  @override
  Future<void> deleteNotification(String id) async {
    await client.from('notifications').delete().eq('id', id);
  }

  @override
  RealtimeChannel subscribeToNotifications({
    required String userId,
    required void Function(NotificationModel) onInserted,
    required void Function(NotificationModel) onUpdated,
    required void Function(String) onDeleted,
  }) {
    final versions = <String, int>{};
    Future<void> deliver(
      PostgresChangePayload payload,
      void Function(NotificationModel) callback,
    ) async {
      final record = payload.newRecord;
      final id = record['id']?.toString();
      if (id == null || id.isEmpty || record['user_id']?.toString() != userId) {
        return;
      }
      final revision = versions.update(id, (v) => v + 1, ifAbsent: () => 1);
      NotificationModel? item;
      try {
        final row = await client
            .from('notifications')
            .select(_selection)
            .eq('id', id)
            .eq('user_id', userId)
            .maybeSingle();
        if (row != null) item = NotificationModel.fromMap(row);
      } catch (_) {
        item = NotificationModel.fromMap(record);
      }
      // Một sự kiện xóa/cập nhật mới hơn làm hết hiệu lực lượt bổ sung hồ sơ đang chờ.
      if (versions[id] == revision && item != null) callback(item);
    }

    final filter = PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'user_id',
      value: userId,
    );
    return client
        .channel('realtime:public:notifications:user_id=eq.$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: filter,
          callback: (payload) => deliver(payload, onInserted),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'notifications',
          filter: filter,
          callback: (payload) => deliver(payload, onUpdated),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'notifications',
          callback: (payload) {
            final id = payload.oldRecord['id']?.toString();
            if (id != null && id.isNotEmpty) {
              versions.update(id, (v) => v + 1, ifAbsent: () => 1);
              onDeleted(id);
            }
          },
        )
        .subscribe();
  }

  @override
  Future<void> unsubscribe(RealtimeChannel channel) async {
    await client.removeChannel(channel);
  }
}
