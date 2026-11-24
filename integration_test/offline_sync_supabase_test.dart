import 'package:taks_management_kanban/features/board/domain/entities/card_assignee.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/constants/supabase_constants.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_types.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/board/data/sync/offline_sync_worker.dart';
import 'package:taks_management_kanban/core/services/uuid_service.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/offline_mutation_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/label_model.dart';
import 'package:taks_management_kanban/features/board/data/models/subtask_model.dart';
import 'package:taks_management_kanban/features/board/data/repositories/board_repository_impl.dart';
import 'package:taks_management_kanban/features/board/data/repositories/card_repository_impl.dart';
import 'package:taks_management_kanban/features/board/data/repositories/offline_cache_reconciler.dart';
import 'package:taks_management_kanban/features/comment/data/datasources/comment_local_data_source.dart';
import 'package:taks_management_kanban/features/comment/data/datasources/comment_remote_data_source.dart';
import 'package:taks_management_kanban/features/comment/data/repositories/comment_repository.dart';

class _OfflineNetwork extends NetworkInfoService {
  @override
  Future<bool> get isConnected async => false;
}

void main() {
  test(
    'OFF-04: Ghi thật, phục hồi ACK và Realtime qua hai phiên độc lập',
    () async {
      final email = Platform.environment['KANBAN_TEST_EMAIL'];
      final password = Platform.environment['KANBAN_TEST_PASSWORD'];
      if (email == null || password == null) {
        throw StateError(
          'Cần cấp danh tính thử bằng biến môi trường của tiến trình.',
        );
      }
      final first = SupabaseClient(
        SupabaseConstants.supabaseUrl,
        SupabaseConstants.supabaseAnonKey,
      );
      final second = SupabaseClient(
        SupabaseConstants.supabaseUrl,
        SupabaseConstants.supabaseAnonKey,
      );
      final boardId = UuidService.generate();
      final title = 'Kiểm thử OFF-04 $boardId';
      Database? db;
      OfflineSyncWorker? worker;
      try {
        await first.auth.signInWithPassword(email: email, password: password);
        await second.auth.signInWithPassword(email: email, password: password);
        final userId = first.auth.currentUser!.id;
        expect(second.auth.currentUser!.id, userId);
        AppDatabase.instance.accountIdProvider = () =>
            first.auth.currentUser?.id;
        await first.from('boards').insert({
          'id': boardId,
          'owner_id': userId,
          'title': title,
          'is_private': true,
        });
        await first.from('board_members').insert({
          'board_id': boardId,
          'user_id': userId,
          'role': 'OWNER',
        });
        sqfliteFfiInit();
        db = await AppDatabase.instance.openAppDatabase(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
        );
        final localBoards = BoardLocalDataSource(database: db);
        final localCards = CardLocalDataSource(database: db);
        final localComments = CommentLocalDataSource(database: db);
        final queue = MutationQueueLocalDataSource(database: db);
        await localBoards.saveBoard(
          BoardModel(id: boardId, ownerId: userId, title: title),
        );
        final boards = BoardRepositoryImpl(
          remoteDataSource: BoardRemoteDataSourceImpl(client: first),
          localDataSource: localBoards,
          cardLocalDataSource: localCards,
          mutationQueue: queue,
          networkInfo: _OfflineNetwork(),
        );
        final cards = CardRepositoryImpl(
          remoteDataSource: CardRemoteDataSourceImpl(client: first),
          localDataSource: localCards,
          mutationQueue: queue,
          networkInfo: _OfflineNetwork(),
        );
        final comments = CommentRepositoryImpl(
          remoteDataSource: CommentRemoteDataSourceImpl(client: first),
          localDataSource: localComments,
          mutationQueue: queue,
          networkInfo: _OfflineNetwork(),
        );
        final column = await boards.createColumn(
          boardId: boardId,
          title: 'Cột thử',
          position: 1000,
        );
        var card = await cards.createCard(
          boardId: boardId,
          columnId: column.id,
          title: 'Thẻ thử',
          position: 1000,
        );
        final labelId = UuidService.generate();
        await first.from('labels').insert({
          'id': labelId,
          'board_id': boardId,
          'name': 'Nhãn thử',
          'color_hex': '#6366F1',
        });
        card = card.copyWith(
          subtasks: [
            SubtaskModel(
              id: UuidService.generate(),
              cardId: card.id,
              title: 'Việc phụ thử',
              position: 1000,
            ).toEntity(),
          ],
          labels: [
            LabelModel(
              id: labelId,
              boardId: boardId,
              name: 'Nhãn thử',
              colorHex: '#6366F1',
            ).toEntity(),
          ],
          assignees: [CardAssignee(id: userId, name: 'Người kiểm thử')],
        );
        await cards.updateCard(card);
        final comment = await comments.addComment(
          card.id,
          'Bình luận thử ngoại tuyến',
        );
        final sender = OfflineMutationRemoteDataSource(first);
        for (final type in [
          MutationType.createColumn,
          MutationType.createCard,
        ]) {
          final mutation = (await queue.getPendingMutations()).firstWhere(
            (m) => m.type == type,
          );
          // Máy chủ đã ghi, phía client chưa có ACK và chỉ giữ dấu đã thử gửi.
          await sender.send(mutation);
          await queue.markAsFailed(mutation.id);
        }
        final ready = Completer<void>();
        final changed = Completer<void>();
        final childEvents = <String>{};
        final channel = second.channel('offline_probe:$boardId');
        channel.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'cards',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'board_id',
            value: boardId,
          ),
          callback: (payload) {
            if (payload.newRecord['title'] == 'Tiêu đề sau cùng' &&
                !changed.isCompleted) {
              changed.complete();
            }
          },
        );
        for (final table in [
          'subtasks',
          'card_labels',
          'card_assignees',
          'comments',
        ]) {
          channel.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'card_id',
              value: card.id,
            ),
            callback: (_) {
              childEvents.add(table);
            },
          );
        }
        channel.onSystemEvents((payload) {
          if (payload is Map &&
              payload['status'] == 'ok' &&
              !ready.isCompleted) {
            ready.complete();
          }
          if (payload is Map &&
              payload['status'] == 'error' &&
              !ready.isCompleted) {
            ready.completeError(StateError('Luồng PostgreSQL chưa sẵn sàng.'));
          }
        });
        channel.subscribe();
        await ready.future.timeout(const Duration(seconds: 20));
        worker = OfflineSyncWorker(
          queue: queue,
          accountId: () => first.auth.currentUser?.id,
          isConnected: () async => true,
          send: sender.send,
          reconcile: (sendPending) => OfflineCacheReconciler(
            first,
            database: db,
          ).reconcile(sendPending: sendPending),
        );
        await worker.sync();
        expect(await queue.getFailures(), isEmpty);
        expect(await queue.getPendingCount(), 0);
        expect(
          (await first.from('cards').select('id').eq('id', card.id)).length,
          1,
        );
        expect(
          (await first.from('comments').select('id').eq('id', comment.id))
              .length,
          1,
        );
        expect(
          (await first
                  .from('activity_logs')
                  .select('id')
                  .eq('card_id', card.id)
                  .eq('action_type', 'CARD_CREATED'))
              .length,
          1,
        );
        await second
            .from('cards')
            .update({
              'description': 'Nội dung từ phiên thứ hai',
              'title': 'Tiêu đề phiên hai',
            })
            .eq('id', card.id);
        final cached = (await localCards.getCardById(card.id))!;
        await cards.updateCard(
          cached.copyWith(title: 'Tiêu đề sau cùng').toEntity(),
        );
        await worker.sync();
        await changed.future.timeout(const Duration(seconds: 15));
        final remote = await second
            .from('cards')
            .select('title,description')
            .eq('id', card.id)
            .single();
        expect(remote['title'], 'Tiêu đề sau cùng');
        expect(remote['description'], 'Nội dung từ phiên thứ hai');
        expect(
          childEvents,
          containsAll([
            'subtasks',
            'card_labels',
            'card_assignees',
            'comments',
          ]),
        );
        await second.from('cards').delete().eq('id', card.id);
        await worker.sync();
        expect(await localCards.getCardById(card.id), isNull);
        expect(await localComments.getComments(card.id), isEmpty);
      } finally {
        await worker?.dispose();
        if (db != null && db.isOpen) await db.close();
        AppDatabase.instance.accountIdProvider = null;
        if (first.auth.currentUser != null) {
          final owned = await first
              .from('boards')
              .select('id,title,owner_id')
              .eq('id', boardId)
              .maybeSingle();
          if (owned != null &&
              owned['title'] == title &&
              owned['owner_id'] == first.auth.currentUser!.id) {
            await first
                .from('boards')
                .delete()
                .eq('id', boardId)
                .select('id')
                .single();
          }
          expect(
            await first.from('boards').select('id').eq('id', boardId),
            isEmpty,
          );
        }
        await first.dispose();
        await second.dispose();
      }
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
