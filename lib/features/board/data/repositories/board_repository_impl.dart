import '../models/default_board_labels.dart';
import '../../domain/repositories/board_repository.dart';
import '../../domain/ordering/fractional_indexing.dart';
import 'local_order_writer.dart';
import 'board_invitation_request.dart';
import '../../domain/entities/board.dart';
import '../../domain/entities/board_invitation.dart';
import '../../domain/entities/board_column.dart';
import '../../domain/entities/board_member.dart';
import '../../../../core/database/delta_sync.dart';
import '../../../../core/database/app_database.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../sync/mutation_queue_local_data_source.dart';
import '../sync/mutation_types.dart';
import '../../../../core/database/sync_metadata_local_data_source.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/services/network_info_service.dart';
import '../../../../core/services/uuid_service.dart';
import '../datasources/board_local_data_source.dart';
import '../datasources/board_remote_data_source.dart';
import '../datasources/card_local_data_source.dart';
import '../models/board_member_model.dart';
import '../models/board_model.dart';
import '../models/column_model.dart';
import 'card_dependency_repository_impl.dart';
import 'card_repository_impl.dart';

class BoardRepositoryImpl implements BoardRepository {
  @override
  Future<List<PositionAssignment>> moveColumnAtIndex({
    required String boardId,
    required String columnId,
    required int index,
  }) => LocalOrderWriter(
    local: cardLocalDataSource,
    queue: mutationQueue,
  ).moveColumn(boardId: boardId, columnId: columnId, index: index);
  final BoardRemoteDataSource remoteDataSource;
  final BoardLocalDataSource localDataSource;
  final CardLocalDataSource cardLocalDataSource;
  final SyncMetadataLocalDataSource syncMetadata;
  final MutationQueueLocalDataSource mutationQueue;
  final NetworkInfoService networkInfo;
  final _pendingColumns = <(String?, String), Future<List<BoardColumn>>>{};

  BoardRepositoryImpl({
    required this.remoteDataSource,
    BoardLocalDataSource? localDataSource,
    CardLocalDataSource? cardLocalDataSource,
    SyncMetadataLocalDataSource? syncMetadata,
    MutationQueueLocalDataSource? mutationQueue,
    NetworkInfoService? networkInfo,
  }) : localDataSource = localDataSource ?? BoardLocalDataSource(),
       cardLocalDataSource = cardLocalDataSource ?? CardLocalDataSource(),
       syncMetadata = syncMetadata ?? SyncMetadataLocalDataSource(),
       mutationQueue = mutationQueue ?? MutationQueueLocalDataSource(),
       networkInfo = networkInfo ?? NetworkInfoService();

  @override
  Stream<List<Board>> watchBoards() =>
      cacheFirst(readCachedBoards, fetchBoards);

  @override
  Future<List<Board>> readCachedBoards() => AppDatabase.inAccount(
    () async => (await localDataSource.getBoards())
        .map((row) => row.toEntity())
        .toList(),
  );

  @override
  Future<List<Board>> fetchBoards() =>
      AppDatabase.inAccount<List<BoardModel>>(() async {
        final isCurrentRead = beginRemoteRead('boards');
        final account = AppDatabase.instance.accountId;
        final local = await localDataSource.getBoards();
        if (!await AppDatabase.guardAccount(account, networkInfo.isConnected)) {
          return local;
        }
        try {
          final remote = await remoteDataSource.getBoards();

          await mutationQueue.transaction(() async {
            if (!isCurrentRead()) return;
            await localDataSource.reconcileBoards(remote);
            await syncMetadata.advanceFromRemote(
              'boards',
              remote.map((row) => row.updatedAt ?? row.createdAt),
            );
          });

          return await AppDatabase.guardAccount(
            account,
            localDataSource.getBoards(),
          );
        } on StateError {
          rethrow;
        } on PostgrestException catch (e) {
          if (local.isNotEmpty) return local;
          throw ServerFailure(e.message);
        } on Failure {
          if (local.isNotEmpty) return local;
          rethrow;
        } catch (_) {
          if (local.isNotEmpty) return local;
          throw const ServerFailure('Không thể tải dữ liệu. Vui lòng thử lại.');
        }
      }).then((value) => value.map((row) => row.toEntity()).toList());

  @override
  Future<Board> getBoardById(
    String boardId,
  ) => AppDatabase.inAccount<BoardModel>(() async {
    final account = AppDatabase.instance.accountId;
    final local = await localDataSource.getBoardById(boardId);
    if (local != null &&
        await mutationQueue.hasMutation(boardId, MutationType.createBoard)) {
      return local;
    }
    final isOnline = await AppDatabase.guardAccount(
      account,
      networkInfo.isConnected,
    );

    if (isOnline) {
      try {
        final remote = await remoteDataSource.getBoardById(boardId);
        AppDatabase.ensureAccount(account);
        await mutationQueue.transaction(() async {
          await localDataSource.saveBoard(remote);
          await syncMetadata.clearMetadata('revoked_board:$boardId');
        });

        return remote;
      } on StateError {
        rethrow;
      } on PostgrestException catch (e) {
        if (e.code == 'PGRST116' || e.code == '42501') {
          AppDatabase.ensureAccount(account);
          invalidateRemoteReads();
          await syncMetadata.setLastSyncedAt(
            'revoked_board:$boardId',
            DateTime.now().toUtc(),
          );
          throw const PermissionFailure(
            'Bạn không còn quyền truy cập bảng hoặc bảng đã được xóa.',
          );
        }
        if (local != null) return local;
        throw ServerFailure(e.message);
      } on Failure {
        if (local != null) return local;
        rethrow;
      } catch (e) {
        if (local != null) return local;
        throw const ServerFailure('Không thể tải thông tin bảng.');
      }
    }

    if (local != null) return local;
    throw const ServerFailure('Không thể tải thông tin bảng khi ngoại tuyến.');
  }).then((value) => value.toEntity());

  @override
  Future<Board> createBoard({
    required String title,
    String? description,
    String backgroundColor = '#6366F1',
    bool isPrivate = false,
  }) => AppDatabase.inAccount<BoardModel>(() async {
    final owner = AppDatabase.instance.accountId;
    if (owner == null) {
      throw const AuthFailure('Bạn cần đăng nhập để tạo bảng.');
    }
    if (title.trim().isEmpty) {
      throw const ValidationFailure('Tên bảng không được để trống.');
    }
    final now = DateTime.now().toUtc();
    final board = BoardModel(
      id: UuidService.generate(),
      title: title.trim(),
      ownerId: owner,
      description: description,
      backgroundColor: backgroundColor,
      isPrivate: isPrivate,
      createdAt: now,
    );
    await mutationQueue.transaction(() async {
      await mutationQueue.mutate(
        entityId: board.id,
        type: MutationType.createBoard,
        payload: board.toLocalMap(),
        write: () => localDataSource.saveBoard(board),
      );
      await syncMetadata.setLastSyncedAt(
        'board_card_snapshot:${board.id}',
        now,
      );
      for (final label in defaultBoardLabels(
        board.id,
        createdAt: board.createdAt,
      )) {
        await mutationQueue.mutate(
          entityId: label.id,
          type: MutationType.createLabel,
          payload: label.toLocalMap(),
          write: () => localDataSource.saveLabels(board.id, [label]),
        );
      }
    });
    return board;
  }).then((value) => value.toEntity());

  @override
  Future<void> updateBoard(Board board) => AppDatabase.inAccount(() async {
    final account = AppDatabase.instance.accountId;
    try {
      await remoteDataSource.updateBoard(BoardModel.fromEntity(board));
      AppDatabase.ensureAccount(account);
      invalidateRemoteReads();
      await localDataSource.updateBoardInfo(board);
    } on StateError {
      rethrow;
    } on PostgrestException catch (e) {
      if (e.code == '42501') {
        throw const PermissionFailure('Bạn không có quyền chỉnh sửa bảng này.');
      }
      throw const ServerFailure('Không thể cập nhật thông tin bảng.');
    } catch (_) {
      throw const ServerFailure('Không thể cập nhật thông tin bảng.');
    }
  });

  @override
  Future<void> archiveBoard(
    String boardId,
    bool isArchived,
  ) => AppDatabase.inAccount(() async {
    final account = AppDatabase.instance.accountId;
    if (!await AppDatabase.guardAccount(account, networkInfo.isConnected)) {
      throw const ServerFailure('Cần kết nối mạng để đổi trạng thái lưu trữ.');
    }
    try {
      await remoteDataSource.archiveBoard(boardId, isArchived);
      AppDatabase.ensureAccount(account);
      invalidateRemoteReads();
      await localDataSource.setArchived(boardId, isArchived);
    } on StateError {
      rethrow;
    } catch (_) {
      throw const ServerFailure('Không thể thay đổi trạng thái lưu trữ bảng.');
    }
  });

  @override
  Future<void> setStarred(String boardId, bool starred) => AppDatabase.inAccount(() async {
    final account = AppDatabase.instance.accountId;
    await localDataSource.setStarred(boardId, starred);
    try {
      if (await AppDatabase.guardAccount(account, networkInfo.isConnected)) {
        await remoteDataSource.setStarred(boardId, starred);
      }
    } on StateError { rethrow; } catch (_) {}
  });

  @override
  Future<void> deleteBoard(String boardId) => AppDatabase.inAccount(() async {
    try {
      if (await mutationQueue.hasMutation(boardId, MutationType.createBoard)) {
        throw const ServerFailure(
          'Bảng mới đang chờ đồng bộ. Hãy kết nối mạng và thử xóa sau khi đồng bộ hoàn tất.',
        );
      }
      invalidateRemoteReads();
      await remoteDataSource.deleteBoard(boardId);

      await mutationQueue.transaction(() async {
        invalidateRemoteReads();
        await localDataSource.deleteBoard(boardId);
      });
    } on StateError {
      rethrow;
    } on PostgrestException catch (e) {
      if (e.code == '42501') {
        throw const PermissionFailure('Bạn không có quyền xóa bảng này.');
      }
      throw ServerFailure(e.message);
    } on Failure {
      rethrow;
    } catch (_) {
      throw const ServerFailure('Không thể xóa bảng. Vui lòng thử lại.');
    }
  });

  static final _memoryColumns = <(String, String), List<BoardColumn>>{};
  static final _memoryMembers = <(String, String), List<BoardMember>>{};
  static int _memoryGeneration = 0;

  static void clearMemoryCache() {
    _memoryGeneration++;
    _memoryColumns.clear();
    _memoryMembers.clear();
    CardRepositoryImpl.clearMemoryCache();
    CardDependencyRepositoryImpl.clearMemoryCache();
  }

  @override
  List<BoardMember>? getCachedMembers(String boardId) {
    final account = AppDatabase.instance.accountId;
    return account == null ? null : _memoryMembers[(account, boardId)];
  }

  @override
  Future<List<BoardMember>> getLocalMembers(String boardId) =>
      AppDatabase.inAccount<List<BoardMemberModel>>(() async {
        final account = AppDatabase.instance.accountId;
        final cached = account == null
            ? null
            : _memoryMembers[(account, boardId)];
        if (cached != null) {
          return cached
              .map(
                (e) => BoardMemberModel(
                  id: e.id,
                  boardId: e.boardId,
                  userId: e.userId,
                  role: e.role,
                  joinedAt: e.joinedAt,
                  email: e.email,
                  fullName: e.fullName,
                  avatarUrl: e.avatarUrl,
                ),
              )
              .toList();
        }
        final local = await localDataSource.getMembers(boardId);
        final entities = local.map((row) => row.toEntity()).toList();
        if (account != null) _memoryMembers[(account, boardId)] = entities;
        return local;
      }).then((value) {
        final entities = value.map((row) => row.toEntity()).toList();
        final account = AppDatabase.instance.accountId;
        if (account != null) _memoryMembers[(account, boardId)] = entities;
        return entities;
      });

  @override
  List<BoardColumn>? getCachedColumns(String boardId) {
    final account = AppDatabase.instance.accountId;
    return account == null ? null : _memoryColumns[(account, boardId)];
  }

  Future<List<ColumnModel>> _readColumns(String boardId) =>
      cardLocalDataSource.getColumns(boardId, includeArchived: true);

  @override
  Stream<List<BoardColumn>> watchColumns(String boardId) async* {
    final account = AppDatabase.instance.accountId;
    final generation = _memoryGeneration;
    await _checkBoardAccess(boardId);
    AppDatabase.ensureAccount(account);
    await for (final rows in cacheFirst(
      () async =>
          (await _readColumns(boardId)).map((row) => row.toEntity()).toList(),
      () => fetchColumns(boardId),
    )) {
      await _checkBoardAccess(boardId);
      AppDatabase.ensureAccount(account);
      if (generation != _memoryGeneration) return;
      if (account != null) _memoryColumns[(account, boardId)] = rows;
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
  Future<List<BoardColumn>> fetchColumns(String boardId) {
    final key = (AppDatabase.instance.accountId, boardId);
    return _pendingColumns.putIfAbsent(key, () async {
      try {
        return await _fetchColumns(boardId);
      } finally {
        _pendingColumns.remove(key);
      }
    });
  }

  Future<List<BoardColumn>> _fetchColumns(String boardId) =>
      AppDatabase.inAccount<List<ColumnModel>>(() async {
        final isCurrentRead = beginRemoteRead('board_columns_$boardId');
        final account = AppDatabase.instance.accountId;
        final local = await _readColumns(boardId);
        if (await mutationQueue.hasMutation(
              boardId,
              MutationType.createBoard,
            ) ||
            !await AppDatabase.guardAccount(account, networkInfo.isConnected)) {
          return local;
        }
        try {
          final since = await syncMetadata.getLastSyncedAt(
            'board_columns_$boardId',
          );

          final remote = since == null
              ? await remoteDataSource.getColumns(boardId)
              : await remoteDataSource.getColumns(boardId, lastSyncedAt: since);

          if (!isCurrentRead()) return await _readColumns(boardId);
          await mutationQueue.transaction(() async {
            if (!isCurrentRead()) return;
            final protected = await mutationQueue.protectedEntityIds();
            final changes = remote
                .where((row) => !protected.contains(row.id))
                .toList();
            await cardLocalDataSource.saveColumns(boardId, changes);
            if (!remote.any((row) => protected.contains(row.id))) {
              await syncMetadata.advanceFromRemote(
                'board_columns_$boardId',
                remote.map((row) => row.updatedAt ?? row.createdAt),
              );
            }
          });

          return await AppDatabase.guardAccount(account, _readColumns(boardId));
        } on StateError {
          rethrow;
        } on PostgrestException catch (e) {
          if (local.isNotEmpty) return local;
          throw ServerFailure(e.message);
        } on Failure {
          if (local.isNotEmpty) return local;
          rethrow;
        } catch (_) {
          if (local.isNotEmpty) return local;
          throw const ServerFailure('Không thể tải dữ liệu. Vui lòng thử lại.');
        }
      }).then((value) => value.map((row) => row.toEntity()).toList());

  @override
  Future<BoardColumn> createColumn({
    required String boardId,
    required String title,
    double? position,
  }) => AppDatabase.inAccount<ColumnModel>(() async {
    await _checkBoardAccess(boardId);
    final columnId = UuidService.generate();
    final now = DateTime.now().toUtc();
    final newColumn = ColumnModel(
      id: columnId,
      boardId: boardId,
      title: title.trim(),
      position: position ?? FractionalIndexing.calculateFirstPosition(),
      createdAt: now,
      updatedAt: now,
    );

    if (position == null) {
      return LocalOrderWriter(
        local: cardLocalDataSource,
        queue: mutationQueue,
      ).appendColumn(newColumn);
    }
    await mutationQueue.mutate(
      entityId: columnId,
      type: MutationType.createColumn,
      payload: newColumn.toLocalMap(),
      write: () => cardLocalDataSource.saveColumn(newColumn),
    );

    return newColumn;
  }).then((value) => value.toEntity());

  @override
  Future<void> updateColumnTitle(String columnId, String newTitle) =>
      _mutateColumn(
        columnId,
        MutationType.updateColumn,
        {'title': newTitle.trim()},
        () => cardLocalDataSource.updateColumnTitle(columnId, newTitle.trim()),
      );

  @override
  Future<void> setColumnArchived(String columnId, bool isArchived) =>
      _mutateColumn(columnId, MutationType.updateColumn, {
        'is_archived': isArchived,
      }, () => cardLocalDataSource.setColumnArchived(columnId, isArchived));

  Future<void> _mutateColumn(
    String id,
    MutationType type,
    Map<String, dynamic> payload,
    Future<void> Function() write,
  ) => AppDatabase.inAccount(
    () => mutationQueue.mutate(
      entityId: id,
      type: type,
      payload: payload,
      write: write,
    ),
  );

  @override
  Future<void> updateColumnPosition({
    required String columnId,
    required double newPosition,
  }) => _mutateColumn(columnId, MutationType.moveColumn, {
    'position': newPosition,
  }, () => cardLocalDataSource.updateColumnPosition(columnId, newPosition));

  @override
  Future<void> deleteColumn(String columnId) => _mutateColumn(
    columnId,
    MutationType.deleteColumn,
    {'id': columnId},
    () => cardLocalDataSource.deleteColumn(columnId),
  );

  @override
  Future<List<BoardMember>> fetchBoardMembers(String boardId) =>
      AppDatabase.inAccount<List<BoardMemberModel>>(() async {
        final account = AppDatabase.instance.accountId;
        final local = await localDataSource.getMembers(boardId);
        if (await mutationQueue.hasMutation(
          boardId,
          MutationType.createBoard,
        )) {
          return local;
        }
        final isOnline = await AppDatabase.guardAccount(
          account,
          networkInfo.isConnected,
        );

        if (isOnline) {
          try {
            final remote = await remoteDataSource.getBoardMembers(boardId);

            await localDataSource.saveMembers(boardId, remote);

            return remote;
          } on StateError {
            rethrow;
          } on PostgrestException catch (e) {
            if (local.isNotEmpty) return local;
            throw ServerFailure(e.message);
          } on Failure {
            if (local.isNotEmpty) return local;
            rethrow;
          } catch (_) {
            if (local.isNotEmpty) return local;
            throw const ServerFailure('Không thể tải danh sách thành viên.');
          }
        }

        return local;
      }).then((value) {
        final entities = value.map((row) => row.toEntity()).toList();
        final account = AppDatabase.instance.accountId;
        if (account != null) _memoryMembers[(account, boardId)] = entities;
        return entities;
      });

  @override
  Future<void> inviteMemberByEmail({
    required String boardId,
    required String email,
    String role = 'MEMBER',
  }) => _invitationRequest(
    () => remoteDataSource.inviteMemberByEmail(
      boardId: boardId,
      email: email,
      role: role,
    ),
  );
  Future<T> _invitationRequest<T>(Future<T> Function() request) =>
      runInvitationRequest(networkInfo, request);
  @override
  Future<BoardInvitation?> getBoardInvitation(String id) =>
      _invitationRequest(() => remoteDataSource.getBoardInvitation(id));
  @override
  Future<List<BoardInvitation>> getPendingBoardInvitations(String boardId) =>
      _invitationRequest(() => remoteDataSource.getPendingBoardInvitations(boardId));
  @override
  Future<void> respondToBoardInvitation(String id, {required bool accept}) =>
      _invitationRequest(() => remoteDataSource.respondToBoardInvitation(id, accept: accept));
  @override
  Future<void> updateBoardMemberRole({required String memberId, required String role}) =>
      updateBoardMemberRoleRequest(networkInfo, remoteDataSource, memberId: memberId, role: role);
  @override
  Future<void> removeBoardMember(String memberId) =>
      removeBoardMemberRequest(remoteDataSource, memberId);
}
