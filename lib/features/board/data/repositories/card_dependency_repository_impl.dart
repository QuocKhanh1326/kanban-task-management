import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/sync_metadata_local_data_source.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/services/network_info_service.dart';
import '../../../../core/services/uuid_service.dart';
import '../../domain/entities/card_dependency.dart';
import '../../domain/repositories/card_dependency_repository.dart';
import '../../domain/timeline/dependency_cycle_detector.dart';
import '../datasources/card_dependency_local_data_source.dart';
import '../datasources/card_dependency_remote_data_source.dart';
import '../models/card_dependency_model.dart';
import '../sync/mutation_queue_local_data_source.dart';
import '../sync/mutation_types.dart';

class CardDependencyRepositoryImpl implements CardDependencyRepository {
  final CardDependencyRemoteDataSource remoteDataSource;
  final CardDependencyLocalDataSource localDataSource;
  final MutationQueueLocalDataSource mutationQueue;
  final SyncMetadataLocalDataSource syncMetadata;
  final NetworkInfoService networkInfo;

  CardDependencyRepositoryImpl({
    required this.remoteDataSource,
    CardDependencyLocalDataSource? localDataSource,
    MutationQueueLocalDataSource? mutationQueue,
    SyncMetadataLocalDataSource? syncMetadata,
    NetworkInfoService? networkInfo,
  }) : localDataSource = localDataSource ?? CardDependencyLocalDataSource(),
       mutationQueue = mutationQueue ?? MutationQueueLocalDataSource(),
       syncMetadata = syncMetadata ?? SyncMetadataLocalDataSource(),
       networkInfo = networkInfo ?? NetworkInfoService();

  static final _memoryCache = <(String, String), List<CardDependency>>{};

  static void clearMemoryCache() {
    _memoryCache.clear();
  }

  static String edgeEntityId(String predecessorCardId, String successorCardId) =>
      'dep:$predecessorCardId:$successorCardId';

  @override
  List<CardDependency>? getCachedDependencies(String boardId) {
    final account = AppDatabase.instance.accountId;
    return account == null ? null : _memoryCache[(account, boardId)];
  }

  @override
  Future<List<CardDependency>> getLocalDependencies(String boardId) =>
      AppDatabase.inAccount(() async {
        final account = AppDatabase.instance.accountId;
        final list = (await localDataSource.getByBoard(
          boardId,
        )).map((m) => m.toEntity()).toList();
        if (account != null) {
          _memoryCache[(account, boardId)] = List.unmodifiable(list);
        }
        return list;
      });

  @override
  Future<List<CardDependency>> fetchDependencies(String boardId) =>
      AppDatabase.inAccount(() async {
        final account = AppDatabase.instance.accountId;
        if (await syncMetadata.getLastSyncedAt('revoked_board:$boardId') !=
            null) {
          return const <CardDependency>[];
        }

        final local = await localDataSource.getByBoard(boardId);
        if (await mutationQueue.hasMutation(boardId, MutationType.createBoard)) {
          return local.map((m) => m.toEntity()).toList();
        }

        final isOnline = await AppDatabase.guardAccount(
          account,
          networkInfo.isConnected,
        );
        if (!isOnline) {
          final entities = local.map((m) => m.toEntity()).toList();
          if (account != null) {
            _memoryCache[(account, boardId)] = List.unmodifiable(entities);
          }
          return entities;
        }

        try {
          final remote = await remoteDataSource.getByBoard(boardId);
          await mutationQueue.transaction(() async {
            final protected = await mutationQueue.protectedEntityIds();
            final merged = <String, CardDependencyModel>{};
            for (final dep in remote) {
              final edgeKey = edgeEntityId(
                dep.predecessorCardId,
                dep.successorCardId,
              );
              if (!protected.contains(edgeKey) && !protected.contains(dep.id)) {
                merged[edgeKey] = dep;
              }
            }
            for (final dep in local) {
              final edgeKey = edgeEntityId(
                dep.predecessorCardId,
                dep.successorCardId,
              );
              if (protected.contains(edgeKey) || protected.contains(dep.id)) {
                merged[edgeKey] = dep;
              }
            }
            await localDataSource.replaceBoardDependencies(
              boardId,
              merged.values.toList(),
            );
          });
          return await getLocalDependencies(boardId);
        } on StateError {
          rethrow;
        } catch (_) {
          return local.map((m) => m.toEntity()).toList();
        }
      });

  @override
  Future<CardDependency> addDependency({
    required String boardId,
    required String predecessorCardId,
    required String successorCardId,
  }) => AppDatabase.inAccount(() async {
    final account = AppDatabase.instance.accountId;
    final current = await localDataSource.getByBoard(boardId);
    final existingIndex = current.indexWhere(
      (dep) =>
          dep.predecessorCardId == predecessorCardId &&
          dep.successorCardId == successorCardId,
    );
    if (existingIndex != -1) {
      return current[existingIndex].toEntity();
    }

    if (DependencyCycleDetector.wouldCreateCycle(
      existing: current.map((m) => m.toEntity()).toList(),
      predecessorCardId: predecessorCardId,
      successorCardId: successorCardId,
    )) {
      throw const ServerFailure(
        'Không thể thêm phụ thuộc vì tạo thành vòng lặp giữa các công việc.',
      );
    }

    final model = CardDependencyModel(
      id: UuidService.generate(),
      boardId: boardId,
      predecessorCardId: predecessorCardId,
      successorCardId: successorCardId,
      createdBy: account,
      createdAt: DateTime.now().toUtc(),
    );

    final edgeKey = edgeEntityId(predecessorCardId, successorCardId);
    final mutation = await mutationQueue.mutate(
      entityId: edgeKey,
      type: MutationType.addCardDependency,
      payload: model.toLocalMap(),
      write: () => localDataSource.upsertDependency(model),
    );

    await getLocalDependencies(boardId);

    final isOnline = await AppDatabase.guardAccount(
      account,
      networkInfo.isConnected,
    );
    if (mutation != null && isOnline) {
      try {
        final saved = await mutationQueue.dispatch<CardDependencyModel>(
          mutation,
          () => remoteDataSource.addDependency(
            id: model.id,
            boardId: boardId,
            predecessorCardId: predecessorCardId,
            successorCardId: successorCardId,
            createdBy: account,
          ),
          save: (remoteDep) async {
            await localDataSource.upsertDependency(remoteDep);
          },
        );
        if (saved != null) {
          await getLocalDependencies(boardId);
          return saved.toEntity();
        }
      } on PostgrestException catch (error) {
        if (error.code == 'P0001') {
          await localDataSource.deleteEdge(
            predecessorCardId: predecessorCardId,
            successorCardId: successorCardId,
          );
          await mutationQueue.markAsCompleted(mutation.id);
          await getLocalDependencies(boardId);
          throw ServerFailure(error.message);
        }
      } catch (_) {}
    }

    return model.toEntity();
  });

  @override
  Future<void> removeDependency({
    required String boardId,
    required String predecessorCardId,
    required String successorCardId,
  }) => AppDatabase.inAccount(() async {
    final account = AppDatabase.instance.accountId;
    final edgeKey = edgeEntityId(predecessorCardId, successorCardId);
    final mutation = await mutationQueue.mutate(
      entityId: edgeKey,
      type: MutationType.removeCardDependency,
      payload: {
        'board_id': boardId,
        'predecessor_card_id': predecessorCardId,
        'successor_card_id': successorCardId,
      },
      write: () => localDataSource.deleteEdge(
        predecessorCardId: predecessorCardId,
        successorCardId: successorCardId,
      ),
    );

    await getLocalDependencies(boardId);

    final isOnline = await AppDatabase.guardAccount(
      account,
      networkInfo.isConnected,
    );
    if (mutation != null && isOnline) {
      try {
        await mutationQueue.dispatch<void>(
          mutation,
          () => remoteDataSource.removeDependency(
            predecessorCardId: predecessorCardId,
            successorCardId: successorCardId,
          ),
        );
      } catch (_) {}
    }
  });
}
