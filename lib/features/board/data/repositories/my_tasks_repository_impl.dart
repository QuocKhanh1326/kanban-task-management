import 'package:sqflite/sqflite.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/delta_sync.dart';
import '../../../../core/database/sync_metadata_local_data_source.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/services/network_info_service.dart';
import '../../domain/entities/assigned_task.dart';
import '../../domain/repositories/my_tasks_repository.dart';
import '../datasources/board_local_data_source.dart';
import '../datasources/card_local_data_source.dart';
import '../datasources/my_tasks_remote_data_source.dart';
import '../models/board_model.dart';
import '../models/board_member_model.dart';
import '../models/card_model.dart';
import '../models/column_model.dart';
import '../sync/mutation_queue_local_data_source.dart';

class MyTasksRepositoryImpl implements MyTasksRepository {
  MyTasksRepositoryImpl({
    required this.accountId,
    required this.currentAccountId,
    required this.remoteDataSource,
    NetworkInfoService? network,
    this.database,
  }) : network = network ?? NetworkInfoService();

  static const snapshotKey = 'my_tasks_snapshot';
  final String accountId;
  final String? Function() currentAccountId;
  final MyTasksRemoteDataSource remoteDataSource;
  final NetworkInfoService network;
  final Database? database;

  void _checkAccount() {
    if (accountId != currentAccountId()) {
      throw const AuthFailure('Phiên đăng nhập đã thay đổi.');
    }
  }

  @override
  Future<MyTasksSnapshot> read() => AppDatabase.inAccount(() async {
    _checkAccount();
    final db = await AppDatabase.executor(database, AppDatabase.instance);
    final result = await AppDatabase.transaction(db, (_) async {
      final boards = BoardLocalDataSource(database: database);
      final cards = CardLocalDataSource(database: database);
      final visibleBoards = await boards.getBoards(isArchived: false);
      final boardById = {for (final board in visibleBoards) board.id: board};
      final rows = await cards.getAssignedCards(accountId);
      final tasks = <AssignedTask>[];
      for (final boardId in rows.map((row) => row.boardId).toSet()) {
        final board = boardById[boardId];
        if (board == null) continue;
        final columns = (await cards.getColumns(boardId))
            .map((row) => row.toEntity())
            .toList();
        final members = (await boards.getMembers(boardId))
            .map((row) => row.toEntity())
            .toList();
        for (final row in rows.where((row) => row.boardId == boardId)) {
          if (!columns.any((column) => column.id == row.columnId)) continue;
          tasks.add(
            AssignedTask(
              card: row.toEntity(),
              board: board.toEntity(),
              columns: columns,
              members: members,
            ),
          );
        }
      }
      final marker = await SyncMetadataLocalDataSource(database: database)
          .getLastSyncedAt(snapshotKey);
      return MyTasksSnapshot(
        tasks: tasks,
        boards: visibleBoards.map((board) => board.toEntity()).toList(),
        hasSnapshot: marker != null,
      );
    });
    _checkAccount();
    return result;
  });

  @override
  Future<MyTasksSnapshot> refresh() => AppDatabase.inAccount(() async {
    _checkAccount();
    if (!await network.isConnected) {
      final cached = await read();
      return MyTasksSnapshot(
        tasks: cached.tasks,
        boards: cached.boards,
        hasSnapshot: cached.hasSnapshot,
        isOffline: true,
      );
    }
    _checkAccount();
    final current = beginRemoteRead('my_tasks');
    final boardsCurrent = beginRemoteRead('boards');
    final first = await Future.wait<Object>([
      remoteDataSource.getBoards(),
      remoteDataSource.getAssignedCards(accountId),
    ]);
    _checkAccount();
    if (!current() || !boardsCurrent()) return read();
    final remoteBoards = first[0] as List<BoardModel>;
    final visible = remoteBoards
        .where((b) => !b.isArchived)
        .map((b) => b.id)
        .toSet();
    final remoteCards = (first[1] as List<CardModel>)
        .where((c) => visible.contains(c.boardId))
        .toList();
    final boardIds = remoteCards.map((c) => c.boardId).toSet().toList();
    final guards = [
      current,
      boardsCurrent,
      for (final id in boardIds) ...[
        beginRemoteRead('board_cards_$id'),
        beginRemoteRead('board_columns_$id'),
      ],
    ];
    final second = await Future.wait<Object>([
      remoteDataSource.getColumns(boardIds),
      remoteDataSource.getMembers(boardIds),
    ]);
    _checkAccount();
    final queue = MutationQueueLocalDataSource(database: database);
    await queue.transaction(() async {
      if (!guards.every((guard) => guard())) return;
      final db = await AppDatabase.executor(database, AppDatabase.instance);
      final boards = BoardLocalDataSource(database: database);
      final cards = CardLocalDataSource(database: database);
      final protected = await queue.protectedEntityIds();
      final assigned = await db.rawQuery(
        '''
        SELECT c.id, c.board_id, c.column_id FROM local_cards c
        JOIN local_card_assignees a ON a.card_id = c.id WHERE a.user_id = ?
      ''',
        [accountId],
      );
      final priorities = {
        for (final row in await db.query(
          AppDatabase.tableCards,
          columns: ['id', 'priority'],
        ))
          row['id']: row['priority'] as String?,
      };
      await boards.reconcileBoards(remoteBoards);
      final columns = second[0] as List<ColumnModel>;
      final members = second[1] as List<BoardMemberModel>;
      for (final id in boardIds) {
        await cards.saveColumns(
          id,
          columns
              .where(
                (c) =>
                    c.boardId == id &&
                    !protected.contains(c.id) &&
                    !protected.contains(id),
              )
              .toList(),
        );
      }
      final knownColumns = {
        for (final row in await db.query(
          AppDatabase.tableColumns,
          columns: ['id'],
        ))
          row['id'],
      };
      final updates = remoteCards
          .where(
            (c) =>
                !protected.contains(c.id) &&
                !protected.contains(c.boardId) &&
                !protected.contains(c.columnId),
          )
          .toList();
      if (updates.any((c) => !knownColumns.contains(c.columnId))) {
        throw const ServerFailure(
          'Dữ liệu công việc vừa thay đổi. Vui lòng thử lại.',
        );
      }
      for (final id in boardIds) {
        await cards.saveCards(
          id,
          updates
              .where((c) => c.boardId == id)
              .map((c) => c.copyWith(priority: priorities[c.id] ?? c.priority))
              .toList(),
        );
        await db.delete(
          AppDatabase.tableBoardMembers,
          where: 'board_id = ?',
          whereArgs: [id],
        );
        await boards.saveMembers(
          id,
          members.where((m) => m.boardId == id).toList(),
        );
      }
      final ids = remoteCards.map((c) => c.id).toSet();
      for (final row in assigned) {
        if (ids.contains(row['id']) ||
            protected.contains(row['id']) ||
            protected.contains(row['board_id']) ||
            protected.contains(row['column_id'])) {
          continue;
        }
        // Chỉ gỡ giao cho tài khoản này; thẻ và quan hệ người khác vẫn thuộc cache bảng.
        await db.delete(
          AppDatabase.tableCardAssignees,
          where: 'card_id = ? AND user_id = ?',
          whereArgs: [row['id'], accountId],
        );
      }
      _checkAccount();
      await SyncMetadataLocalDataSource(database: database)
          .setLastSyncedAt(snapshotKey, DateTime.now().toUtc());
    });
    return read();
  });
}
