import '../../domain/repositories/comment_repository.dart';
import '../../domain/entities/comment.dart';
import '../../domain/entities/activity_log.dart';

import 'dart:async';

import '../../../../core/database/delta_sync.dart';
import '../../../../core/database/app_database.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../board/data/sync/mutation_queue_local_data_source.dart';
import '../../../board/data/sync/mutation_types.dart';
import '../../../../core/database/sync_metadata_local_data_source.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/services/network_info_service.dart';
import '../../../../core/services/uuid_service.dart';
import '../datasources/comment_local_data_source.dart';
import '../datasources/comment_remote_data_source.dart';

import '../models/comment_model.dart';

// Triển khai CommentRepository với kiến trúc Offline-First (Local 0ms, Delta Sync, Optimistic Write & Mutation Queue)
class CommentRepositoryImpl implements CommentRepository {
  final CommentRemoteDataSource remoteDataSource;
  final CommentLocalDataSource localDataSource;
  final SyncMetadataLocalDataSource syncMetadata;
  final MutationQueueLocalDataSource mutationQueue;
  final NetworkInfoService networkInfo;

  CommentRepositoryImpl({
    required this.remoteDataSource,
    CommentLocalDataSource? localDataSource,
    SyncMetadataLocalDataSource? syncMetadata,
    MutationQueueLocalDataSource? mutationQueue,
    NetworkInfoService? networkInfo,
  }) : localDataSource = localDataSource ?? CommentLocalDataSource(),
       syncMetadata = syncMetadata ?? SyncMetadataLocalDataSource(),
       mutationQueue = mutationQueue ?? MutationQueueLocalDataSource(),
       networkInfo = networkInfo ?? NetworkInfoService();

  @override
  Stream<List<Comment>> watchComments(String cardId) => cacheFirst(
    () async =>
        (await localDataSource.getComments(cardId))
            .map((row) => row.toEntity())
            .toList(),
    () => getComments(cardId),
  );

  @override
  Future<List<Comment>> getComments(
    String cardId,
  ) => AppDatabase.inAccount(() async {
    final isCurrentRead = beginRemoteRead('card_comments_$cardId');
    final account = AppDatabase.instance.accountId;
    final local = await localDataSource.getComments(cardId);

    if (!await AppDatabase.guardAccount(account, networkInfo.isConnected)) {
      return local.map((row) => row.toEntity()).toList();
    }
    try {
      final since = await syncMetadata.getLastSyncedAt('card_comments_$cardId');

      final remote = since == null
          ? await remoteDataSource.getComments(cardId)
          : await remoteDataSource.getComments(cardId, lastSyncedAt: since);

      if (!isCurrentRead()) {
        return (await localDataSource.getComments(cardId))
            .map((row) => row.toEntity())
            .toList();
      }
      await mutationQueue.transaction(() async {
        if (!isCurrentRead()) return;
        final protected = await mutationQueue.protectedEntityIds();
        final changes = remote
            .where((row) => !protected.contains(row.id))
            .toList();
        await localDataSource.saveComments(cardId, changes);
        if (!remote.any((row) => protected.contains(row.id))) {
          await syncMetadata.advanceFromRemote(
            'card_comments_$cardId',
            remote.map((row) => row.updatedAt ?? row.createdAt),
          );
        }
      });

      return (await AppDatabase.guardAccount(
        account,
        localDataSource.getComments(cardId),
      )).map((row) => row.toEntity()).toList();
    } on StateError {
      rethrow;
    } on PostgrestException catch (e) {
      if (local.isNotEmpty) return local.map((row) => row.toEntity()).toList();
      throw ServerFailure(e.message);
    } on Failure {
      if (local.isNotEmpty) return local.map((row) => row.toEntity()).toList();
      rethrow;
    } catch (_) {
      if (local.isNotEmpty) return local.map((row) => row.toEntity()).toList();
      throw const ServerFailure('Không thể tải dữ liệu. Vui lòng thử lại.');
    }
  });

  @override
  Future<List<ActivityLog>> getActivityLogs(String cardId) =>
      AppDatabase.inAccount(() async {
        final account = AppDatabase.instance.accountId;
        final isOnline = await AppDatabase.guardAccount(
          account,
          networkInfo.isConnected,
        );
        if (isOnline) {
          try {
            final result = await remoteDataSource.getActivityLogs(cardId);

            return result.map((row) => row.toEntity()).toList();
          } catch (_) {
            throw const ServerFailure('Không thể tải nhật ký hoạt động.');
          }
        }
        return [];
      });

  @override
  Future<Comment> addComment(String cardId, String content) =>
      AppDatabase.inAccount(() async {
        // 1. Cấp định danh UUID v4 client-side
        final commentId = UuidService.generate();
        final now = DateTime.now().toUtc();
        String currentUserId = AppDatabase.instance.accountId ?? '';
        try {
          currentUserId =
              AppDatabase.instance.accountId ??
              Supabase.instance.client.auth.currentUser?.id ??
              '';
        } catch (_) {}

        final newComment = CommentModel(
          id: commentId,
          cardId: cardId,
          userId: currentUserId,
          content: content.trim(),
          createdAt: now,
          updatedAt: now,
        );

        await mutationQueue.mutate(
          entityId: commentId,
          type: MutationType.createComment,
          payload: newComment.toLocalMap(),
          write: () =>
              localDataSource.saveComment(newComment, locallyCreated: true),
        );
        final cached = await localDataSource.getComments(cardId);
        return cached
            .firstWhere(
              (comment) => comment.id == commentId,
              orElse: () => newComment,
            )
            .toEntity();
      });

  @override
  Future<Comment> updateComment(String commentId, String content) =>
      AppDatabase.inAccount(() async {
        try {
          final remote = await remoteDataSource.updateComment(
            commentId: commentId,
            content: content,
          );

          await localDataSource.saveComment(remote);

          return remote.toEntity();
        } on Failure {
          rethrow;
        } catch (_) {
          throw const ServerFailure('Không thể cập nhật bình luận.');
        }
      });

  @override
  Future<void> deleteComment(String commentId) =>
      AppDatabase.inAccount(() async {
        await mutationQueue.mutate(
          entityId: commentId,
          type: MutationType.deleteComment,
          payload: {'id': commentId},
          write: () => localDataSource.deleteComment(commentId),
        );
      });

  @override
  CommentSubscription? subscribeCardRealtime({
    required String cardId,
    required void Function(Comment comment) onCommentInserted,
    required void Function(String commentId) onCommentDeleted,
    required void Function(ActivityLog log) onActivityLogInserted,
  }) {
    try {
      final account = AppDatabase.instance.accountId;
      void apply(Future<bool> Function() write, void Function() deliver) {
        unawaited(
          AppDatabase.inAccount(() async {
            AppDatabase.ensureAccount(account);
            final changed = await mutationQueue.transaction(write);
            AppDatabase.ensureAccount(account);
            if (changed) deliver();
          }).catchError((Object _) {}),
        );
      }

      final channel = remoteDataSource.subscribeCardRealtime(
        cardId: cardId,
        onCommentInserted: (comment) => apply(() async {
          final protected = await mutationQueue.protectedEntityIds();
          if (protected.contains(cardId) || protected.contains(comment.id)) {
            return false;
          }
          final previous = (await localDataSource.getComments(cardId))
              .where((row) => row.id == comment.id)
              .firstOrNull;
          if (previous?.updatedAt != null &&
              comment.updatedAt != null &&
              previous!.updatedAt!.isAfter(comment.updatedAt!)) {
            return false;
          }
          await localDataSource.saveComment(comment);
          return true;
        }, () => onCommentInserted(comment.toEntity())),
        onCommentDeleted: (id) => apply(() async {
          final protected = await mutationQueue.protectedEntityIds();
          if (protected.contains(cardId) || protected.contains(id)) {
            return false;
          }
          await localDataSource.deleteComment(id);
          return true;
        }, () => onCommentDeleted(id)),
        onActivityLogInserted: (log) {
          if (account == AppDatabase.instance.accountId) {
            onActivityLogInserted(log.toEntity());
          }
        },
      );
      return CommentSubscription(() async {
        try {
          await remoteDataSource.unsubscribeCardChannel(channel);
        } catch (_) {}
      });
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> unsubscribeCardChannel(CommentSubscription subscription) =>
      subscription.cancel();
}
