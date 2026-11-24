import '../../domain/entities/kanban_card.dart';
import '../../domain/ordering/fractional_indexing.dart';
import 'local_order_writer.dart';
import '../../domain/repositories/card_repository.dart';
import '../../../../core/database/delta_sync.dart';
import '../../../../core/database/app_database.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../sync/mutation_queue_local_data_source.dart';
import '../sync/mutation_types.dart';
import '../../../../core/database/sync_metadata_local_data_source.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/services/network_info_service.dart';
import '../../../../core/services/uuid_service.dart';
import '../datasources/card_local_data_source.dart';
import '../datasources/card_remote_data_source.dart';
import '../models/card_model.dart';
import '../../domain/repositories/board_repository.dart';

// Triển khai CardRepository với kiến trúc Offline-First (Local 0ms, Delta Sync, Optimistic Write & Mutation Queue)
class CardRepositoryImpl implements CardRepository {
  @override
  Future<List<PositionAssignment>> moveCardAtIndex({
    required String boardId,
    required String cardId,
    required String targetColumnId,
    required int index,
  }) => LocalOrderWriter(local: localDataSource, queue: mutationQueue).moveCard(
    boardId: boardId,
    cardId: cardId,
    targetColumnId: targetColumnId,
    index: index,
  );
  final CardRemoteDataSource remoteDataSource;
  final CardLocalDataSource localDataSource;
  final SyncMetadataLocalDataSource syncMetadata;
  final MutationQueueLocalDataSource mutationQueue;
  final NetworkInfoService networkInfo;
  final BoardRepository? parentRepository;

  CardRepositoryImpl({
    required this.remoteDataSource,
    this.parentRepository,
    CardLocalDataSource? localDataSource,
    SyncMetadataLocalDataSource? syncMetadata,
    MutationQueueLocalDataSource? mutationQueue,
    NetworkInfoService? networkInfo,
  }) : localDataSource = localDataSource ?? CardLocalDataSource(),
       syncMetadata = syncMetadata ?? SyncMetadataLocalDataSource(),
       mutationQueue = mutationQueue ?? MutationQueueLocalDataSource(),
       networkInfo = networkInfo ?? NetworkInfoService();

  static final _memoryCards = <(String, String), List<KanbanCard>>{};
  static int _memoryGeneration = 0;

  /// Xóa toàn bộ bộ nhớ đệm RAM khi đăng xuất hoặc chuyển tài khoản.
  static void clearMemoryCache() {
    _memoryGeneration++;
    _memoryCards.clear();
  }

  @override
  List<KanbanCard>? getCachedCards(String boardId) {
    final account = AppDatabase.instance.accountId;
    return account == null ? null : _memoryCards[(account, boardId)];
  }

  @override
  Stream<List<KanbanCard>> watchCards(String boardId) async* {
    final account = AppDatabase.instance.accountId;
    final generation = _memoryGeneration;
    await _checkBoardAccess(boardId);
    AppDatabase.ensureAccount(account);
    await for (final rows in cacheFirst(
      () async =>
          (await localDataSource.getCards(boardId))
              .map((row) => row.toEntity())
              .toList(),
      () => fetchCards(boardId),
    )) {
      await _checkBoardAccess(boardId);
      AppDatabase.ensureAccount(account);
      if (generation != _memoryGeneration) return;
      if (account != null) _memoryCards[(account, boardId)] = rows;
      yield rows;
    }
  }

  Future<void> _checkBoardAccess(String boardId) async {
    if (await syncMetadata.getLastSyncedAt('revoked_board:$boardId') != null) {
      throw const PermissionFailure(
        'Bạn không còn quyền truy cập bảng hoặc bảng đã được xóa.',
      );
    }
  }

  @override
  Future<List<KanbanCard>> fetchCards(String boardId) async =>
      (await _fetchCards(boardId)).map((card) => card.toEntity()).toList();

  Future<List<CardModel>> _fetchCards(
    String boardId,
  ) => AppDatabase.inAccount(() async {
    final isCurrentRead = beginRemoteRead('board_cards_$boardId');
    final account = AppDatabase.instance.accountId;
    final local = await localDataSource.getCards(boardId);

    if (await syncMetadata.getLastSyncedAt('revoked_board:$boardId') != null) {
      return <CardModel>[];
    }

    if (await mutationQueue.hasMutation(boardId, MutationType.createBoard)) {
      return local;
    }

    if (!await AppDatabase.guardAccount(account, networkInfo.isConnected)) {
      return local;
    }
    try {
      if (parentRepository != null &&
          (await localDataSource.getColumns(
            boardId,
            includeArchived: true,
          )).isEmpty) {
        await parentRepository!.getBoardById(boardId);
        await parentRepository!.fetchColumns(boardId);
      }
      final since = await syncMetadata.getLastSyncedAt('board_cards_$boardId');

      final remote = since == null
          ? await remoteDataSource.getCards(boardId)
          : await remoteDataSource.getCards(boardId, lastSyncedAt: since);
      final knownColumns = (await localDataSource.getColumns(
        boardId,
        includeArchived: true,
      )).map((column) => column.id).toSet();
      final missing = remote
          .map((card) => card.columnId)
          .toSet()
          .difference(knownColumns);
      if (missing.isNotEmpty && parentRepository != null) {
        await syncMetadata.clearMetadata('board_columns_$boardId');
        await parentRepository!.fetchColumns(boardId);
      }
      final relations = since == null
          ? remote
          : await remoteDataSource.getCardRelations(boardId);

      if (!isCurrentRead()) return await localDataSource.getCards(boardId);
      await mutationQueue.transaction(() async {
        if (!isCurrentRead()) return;
        final protected = await mutationQueue.protectedEntityIds();
        final cached = {
          for (final card in await localDataSource.getCards(boardId))
            card.id: card,
        };
        final merged = <String, CardModel>{};
        for (final row in remote) {
          if (protected.contains(row.id)) continue;
          merged[row.id] = row.copyWith(priority: cached[row.id]?.priority);
        }
        for (final relation in relations) {
          if (protected.contains(relation.id)) continue;
          final card = merged[relation.id] ?? cached[relation.id];
          if (card != null) {
            merged[card.id] = card.copyWith(
              subtasks: relation.subtasks,
              checklists: relation.checklists,
              labels: relation.labels,
              assignees: relation.assignees,
              commentsCount: relation.commentsCount,
              attachmentsCount: relation.attachmentsCount,
            );
          }
        }
        await localDataSource.saveCards(boardId, merged.values.toList());
        if (since == null) {
          await syncMetadata.setLastSyncedAt(
            'board_card_snapshot:$boardId',
            DateTime.now().toUtc(),
          );
        }
        // Đọc lại phần delta bị hoãn sau khi mutation liên quan hoàn tất.
        if (!remote.any((row) => protected.contains(row.id))) {
          await syncMetadata.advanceFromRemote(
            'board_cards_$boardId',
            remote.map((row) => row.updatedAt ?? row.createdAt),
          );
        }
      });

      return await AppDatabase.guardAccount(
        account,
        localDataSource.getCards(boardId),
      );
    } on StateError {
      rethrow;
    } on PostgrestException catch (e) {
      if (local.isNotEmpty) return await localDataSource.getCards(boardId);
      throw ServerFailure(e.message);
    } on Failure {
      if (local.isNotEmpty) return await localDataSource.getCards(boardId);
      rethrow;
    } catch (_) {
      if (local.isNotEmpty) return await localDataSource.getCards(boardId);
      throw const ServerFailure('Không thể tải dữ liệu. Vui lòng thử lại.');
    }
  });

  @override
  Future<KanbanCard> createCard({
    required String boardId,
    required String columnId,
    required String title,
    double? position,
    String? description,
    String? id,
  }) => AppDatabase.inAccount(() async {
    final card = CardModel(
      id: id ?? UuidService.generate(),
      boardId: boardId,
      columnId: columnId,
      title: title.trim(),
      description: description?.trim(),
      position: position ?? FractionalIndexing.calculateFirstPosition(),
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
    );
    if (position == null) {
      return (await LocalOrderWriter(
        local: localDataSource,
        queue: mutationQueue,
      ).appendCard(card)).toEntity();
    }
    await mutationQueue.mutate(
      entityId: card.id,
      type: MutationType.createCard,
      payload: card.toLocalMap(),
      write: () => localDataSource.saveCard(card),
    );

    return card.toEntity();
  });

  @override
  Future<void> updateCardPosition({
    required String cardId,
    required String targetColumnId,
    required double newPosition,
  }) => AppDatabase.inAccount(() async {
    await mutationQueue.mutate(
      entityId: cardId,
      type: MutationType.moveCard,
      payload: {'column_id': targetColumnId, 'position': newPosition},
      write: () => localDataSource.updateCardPosition(
        cardId,
        targetColumnId,
        newPosition,
      ),
    );
  });

  @override
  Future<void> updateCard(KanbanCard card, {KanbanCard? base}) => _updateCard(
    CardModel.fromEntity(card),
    base: base == null ? null : CardModel.fromEntity(base),
  );

  Future<void> _updateCard(CardModel card, {CardModel? base}) =>
      AppDatabase.inAccount(() async {
        await mutationQueue.transaction(() async {
          final previous = await localDataSource.getCardById(card.id);
          if (base != null) {
            if (previous == null) {
              throw const ServerFailure(
                'Thẻ đã bị xóa hoặc bạn không còn quyền truy cập.',
              );
            }
            card = previous.applyEdits(card, base: base);
          }
          final before = previous?.toLocalMap() ?? <String, dynamic>{};
          final patch = card.toLocalMap()
            ..remove('checklists_json')
            ..removeWhere(
              (key, value) =>
                  key != 'id' &&
                  key != 'board_id' &&
                  before.containsKey(key) &&
                  before[key] == value,
            );
          await mutationQueue.mutate(
            entityId: card.id,
            type: MutationType.updateCard,
            payload: patch,
            write: () => localDataSource.saveCard(card),
          );
          if (previous != null) await _queueChildren(previous, card);
        });
      });

  Future<void> _queueChildren(CardModel before, CardModel after) async {
    final previousLists = {for (final list in before.checklists) list.id: list};
    for (final list in after.checklists) {
      final old = previousLists[list.id];
      if (old?.title == list.title) continue;
      await mutationQueue.enqueueMutation(
        entityId: list.id,
        type: old == null
            ? MutationType.createChecklist
            : MutationType.updateChecklist,
        payload: {'card_id': after.id, 'title': list.title},
      );
    }
    final oldTasks = {for (final task in before.subtasks) task.id: task};
    final newTasks = {for (final task in after.subtasks) task.id: task};
    for (final task in after.subtasks) {
      final old = oldTasks[task.id];
      final payload = task.toLocalMap()
        ..removeWhere(
          (key, value) =>
              key != 'card_id' && old != null && old.toLocalMap()[key] == value,
        );
      if (old == null ||
          payload.keys.any(
            (key) => [
              'title',
              'position',
              'is_completed',
              'checklist_id',
            ].contains(key),
          )) {
        await mutationQueue.enqueueMutation(
          entityId: task.id,
          type: old == null
              ? MutationType.createSubtask
              : MutationType.updateSubtask,
          payload: {
            ...payload,
            'card_id': after.id,
            'checklist_id': task.checklistId,
          },
        );
      }
    }
    for (final task in before.subtasks) {
      if (!newTasks.containsKey(task.id)) {
        await mutationQueue.enqueueMutation(
          entityId: task.id,
          type: MutationType.deleteSubtask,
          payload: {'card_id': after.id, 'checklist_id': task.checklistId},
        );
      }
    }
    final nextLists = after.checklists.map((list) => list.id).toSet();
    for (final id in previousLists.keys.where(
      (id) => !nextLists.contains(id),
    )) {
      await mutationQueue.enqueueMutation(
        entityId: id,
        type: MutationType.deleteChecklist,
        payload: {'card_id': after.id},
      );
    }
    final relations = [
      (
        oldIds: before.labels.map((l) => l.id).toSet(),
        newIds: after.labels.map((l) => l.id).toSet(),
        key: 'label_id',
        prefix: 'label',
        add: MutationType.addLabel,
        remove: MutationType.removeLabel,
      ),
      (
        oldIds: before.assignees.map((a) => a['id'] as String).toSet(),
        newIds: after.assignees.map((a) => a['id'] as String).toSet(),
        key: 'user_id',
        prefix: 'assignee',
        add: MutationType.assignUser,
        remove: MutationType.unassignUser,
      ),
    ];
    for (final relation in relations) {
      for (final id in relation.oldIds.union(relation.newIds)) {
        if (relation.oldIds.contains(id) == relation.newIds.contains(id)) {
          continue;
        }
        await mutationQueue.enqueueMutation(
          entityId: '${relation.prefix}:${after.id}:$id',
          type: relation.newIds.contains(id) ? relation.add : relation.remove,
          payload: {'card_id': after.id, relation.key: id},
        );
      }
    }
  }

  @override
  Future<void> deleteCard(String cardId) => AppDatabase.inAccount(() async {
    await mutationQueue.mutate(
      entityId: cardId,
      type: MutationType.deleteCard,
      payload: {'id': cardId},
      write: () => localDataSource.deleteCard(cardId),
    );
  });
}
