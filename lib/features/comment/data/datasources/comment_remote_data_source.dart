import '../../../../core/database/app_database.dart';
import '../../../../core/database/delta_sync.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/activity_log_model.dart';
import '../models/comment_model.dart';

// Giao diện nguồn dữ liệu từ xa cho phân hệ Bình luận và Nhật ký hoạt động
abstract class CommentRemoteDataSource {
  Future<List<CommentModel>> getComments(
    String cardId, {
    DateTime? lastSyncedAt,
  });
  Future<List<ActivityLogModel>> getActivityLogs(String cardId);
  Future<CommentModel> addComment({
    String? id,
    required String cardId,
    required String content,
  });
  Future<CommentModel> updateComment({
    required String commentId,
    required String content,
  });
  Future<void> deleteComment(String commentId);
  RealtimeChannel subscribeCardRealtime({
    required String cardId,
    required void Function(CommentModel comment) onCommentInserted,
    required void Function(String commentId) onCommentDeleted,
    required void Function(ActivityLogModel log) onActivityLogInserted,
  });
  Future<void> unsubscribeCardChannel(RealtimeChannel channel);
}

// Triển khai CommentRemoteDataSource kết nối Supabase PostgREST và WebSocket Channels
class CommentRemoteDataSourceImpl implements CommentRemoteDataSource {
  final SupabaseClient client;

  CommentRemoteDataSourceImpl({required this.client});

  @override
  Future<List<CommentModel>> getComments(
    String cardId, {
    DateTime? lastSyncedAt,
  }) async {
    AppDatabase.checkSession();
    final rows = await fetchDeltaRows(
      () => client
          .from('comments')
          .select('''
          id, card_id, user_id, content, created_at, updated_at,
          profiles(id, full_name, email, avatar_url)
        ''')
          .eq('card_id', cardId),
      lastSyncedAt: lastSyncedAt,
    );
    return rows.map(CommentModel.fromMap).toList();
  }

  @override
  Future<List<ActivityLogModel>> getActivityLogs(String cardId) async {
    AppDatabase.checkSession();
    final response = await client
        .from('activity_logs')
        .select('''
          id, board_id, card_id, user_id, action_type, details, created_at,
          profiles(id, full_name, email, avatar_url)
        ''')
        .eq('card_id', cardId)
        .order('created_at', ascending: true);

    return (response as List<dynamic>)
        .map((e) => ActivityLogModel.fromMap(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<CommentModel> addComment({
    String? id,
    required String cardId,
    required String content,
  }) async {
    AppDatabase.checkSession();
    final user = client.auth.currentUser;
    final userId = user?.id ?? '';
    final insertData = {
      'id': ?id,
      'card_id': cardId,
      'user_id': userId,
      'content': content,
    };

    final response = await client.from('comments').insert(insertData).select('''
          id, card_id, user_id, content, created_at, updated_at,
          profiles(id, full_name, email, avatar_url)
        ''').single();

    return CommentModel.fromMap(response);
  }

  @override
  Future<CommentModel> updateComment({
    required String commentId,
    required String content,
  }) async {
    AppDatabase.checkSession();
    final response = await client
        .from('comments')
        .update({'content': content})
        .eq('id', commentId)
        .select('''
          id, card_id, user_id, content, created_at, updated_at,
          profiles(id, full_name, email, avatar_url)
        ''')
        .single();

    return CommentModel.fromMap(response);
  }

  @override
  Future<void> deleteComment(String commentId) async {
    AppDatabase.checkSession();
    await client
        .from('comments')
        .delete()
        .eq('id', commentId)
        .select('id')
        .single();
  }

  @override
  RealtimeChannel subscribeCardRealtime({
    required String cardId,
    required void Function(CommentModel comment) onCommentInserted,
    required void Function(String commentId) onCommentDeleted,
    required void Function(ActivityLogModel log) onActivityLogInserted,
  }) {
    final channel = client.channel('realtime:card_$cardId');

    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'comments',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'card_id',
            value: cardId,
          ),
          callback: (payload) async {
            AppDatabase.checkSession();
            final newRecord = payload.newRecord;
            if (newRecord.isNotEmpty) {
              try {
                final id = newRecord['id'];
                final fullData = await client
                    .from('comments')
                    .select('''
                    id, card_id, user_id, content, created_at, updated_at,
                    profiles(id, full_name, email, avatar_url)
                  ''')
                    .eq('id', id)
                    .maybeSingle();
                if (fullData != null) {
                  onCommentInserted(CommentModel.fromMap(fullData));
                  return;
                }
              } catch (_) {}
              onCommentInserted(CommentModel.fromMap(newRecord));
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'comments',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'card_id',
            value: cardId,
          ),
          callback: (payload) async {
            AppDatabase.checkSession();
            final newRecord = payload.newRecord;
            if (newRecord.isNotEmpty) {
              try {
                final id = newRecord['id'];
                final fullData = await client
                    .from('comments')
                    .select('''
                    id, card_id, user_id, content, created_at, updated_at,
                    profiles(id, full_name, email, avatar_url)
                  ''')
                    .eq('id', id)
                    .maybeSingle();
                if (fullData != null) {
                  onCommentInserted(CommentModel.fromMap(fullData));
                  return;
                }
              } catch (_) {}
              onCommentInserted(CommentModel.fromMap(newRecord));
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'comments',
          callback: (payload) {
            final oldRecord = payload.oldRecord;
            final id = oldRecord['id']?.toString();
            if (id != null && id.isNotEmpty) {
              onCommentDeleted(id);
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'activity_logs',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'card_id',
            value: cardId,
          ),
          callback: (payload) async {
            AppDatabase.checkSession();
            final newRecord = payload.newRecord;
            if (newRecord.isNotEmpty) {
              try {
                final id = newRecord['id'];
                final fullData = await client
                    .from('activity_logs')
                    .select('''
                    id, board_id, card_id, user_id, action_type, details, created_at,
                    profiles(id, full_name, email, avatar_url)
                  ''')
                    .eq('id', id)
                    .maybeSingle();
                if (fullData != null) {
                  onActivityLogInserted(ActivityLogModel.fromMap(fullData));
                  return;
                }
              } catch (_) {}
              onActivityLogInserted(ActivityLogModel.fromMap(newRecord));
            }
          },
        )
        .subscribe();

    return channel;
  }

  @override
  Future<void> unsubscribeCardChannel(RealtimeChannel channel) async {
    AppDatabase.checkSession();
    try {
      await client.removeChannel(channel);
    } catch (_) {}
  }
}
